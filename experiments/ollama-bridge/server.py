"""Optional, local-only inference bridge for a future opt-in office client."""
import hmac
import json
import os
from threading import Lock
from urllib.error import URLError
from urllib.request import build_opener, HTTPRedirectHandler, ProxyHandler, Request
from wsgiref.simple_server import make_server

ROLES = {
    "organize": "حوّل المحتوى إلى قائمة خطوات واضحة للتنفيذ. لا تضف تفاصيل غير موجودة.",
    "summarize": "لخّص النقاط الأساسية باختصار ومن دون اختراع معلومات.",
    "analyze": "حدّد النقاط الرئيسية والأسئلة المفتوحة. ميّز الحقائق عن الاستنتاجات.",
}
MAX_BODY = 18000
MAX_CHARS = 4000
MAX_REPLY = 96 * 1024


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *_args, **_kw):
        return None


def make_ollama(model):
    if not model.strip() or model.endswith("-cloud") or model.endswith(":cloud"):
        raise ValueError("Configure a locally installed model, not a cloud model")
    http = build_opener(ProxyHandler({}), NoRedirect())
    def infer(role, source):
        payload = {
            "model": model, "stream": False,
            "messages": [
                {"role": "system", "content": ROLES[role] + " أجب بالعربية إذا كان النص بالعربية. أنت تعالج نصاً فقط ولا تنفّذ أي إجراء خارجي."},
                {"role": "user", "content": source},
            ],
            "options": {"num_predict": 400},
        }
        request = Request("http://127.0.0.1:11434/api/chat",
                          data=json.dumps(payload, ensure_ascii=False).encode(),
                          headers={"Content-Type": "application/json"})
        with http.open(request, timeout=55) as response:
            data = response.read(MAX_REPLY + 1)
        if len(data) > MAX_REPLY:
            raise ValueError("Model response too large")
        return json.loads(data)["message"]["content"]
    return infer


def create_app(token, infer):
    if len(token) < 32 or any(not c.isascii() or not c.isalnum() for c in token):
        raise ValueError("OFFICE_ACCESS_TOKEN must be >=32 ASCII letters/digits; generate randomly")
    expected = ("Bearer " + token).encode()
    active = Lock()

    def app(env, start):
        def out(status, body):
            payload = json.dumps(body, ensure_ascii=False).encode()
            start(status, [("Content-Type", "application/json; charset=utf-8"),
                           ("Cache-Control", "no-store"), ("Content-Length", str(len(payload)))])
            return [payload]

        if env.get("PATH_INFO") != "/v1/tasks":
            return out("404 Not Found", {"error": "not_found"})
        if env.get("REQUEST_METHOD") != "POST":
            return out("405 Method Not Allowed", {"error": "post_required"})
        auth = env.get("HTTP_AUTHORIZATION", "").encode("utf-8")
        if len(auth) != len(expected) or not hmac.compare_digest(auth, expected):
            return out("401 Unauthorized", {"error": "not_authenticated"})
        if env.get("CONTENT_TYPE", "").split(";")[0].strip().lower() != "application/json":
            return out("415 Unsupported Media Type", {"error": "json_required"})
        try:
            size = int(env.get("CONTENT_LENGTH", ""))
        except ValueError:
            return out("411 Length Required", {"error": "length_required"})
        if size <= 0 or size > MAX_BODY:
            return out("413 Payload Too Large", {"error": "body_size"})
        try:
            body = json.loads(env["wsgi.input"].read(size).decode())
        except (UnicodeError, ValueError, RecursionError):
            return out("400 Bad Request", {"error": "invalid_json"})
        if not isinstance(body, dict) or set(body) != {"agent", "text"}:
            return out("400 Bad Request", {"error": "invalid_task"})
        role, source = body["agent"], body["text"]
        if not isinstance(role, str) or role not in ROLES or not isinstance(source, str) or not source.strip() or len(source) > MAX_CHARS:
            return out("400 Bad Request", {"error": "invalid_task"})
        if not active.acquire(blocking=False):
            return out("429 Too Many Requests", {"error": "busy"})
        try:
            result = infer(role, source.strip())
            if not isinstance(result, str) or not result.strip() or len(result) > 8000:
                raise ValueError("Invalid model output")
        except (URLError, OSError, ValueError, KeyError, TypeError):
            return out("502 Bad Gateway", {"error": "model_unavailable"})
        finally:
            active.release()
        return out("200 OK", {"result": result.strip()})

    return app


if __name__ == "__main__":
    from wsgiref.simple_server import WSGIRequestHandler
    class NoAccessLog(WSGIRequestHandler):
        def log_message(self, *_args):
            pass
    app = create_app(os.environ.get("OFFICE_ACCESS_TOKEN", ""), make_ollama(os.environ.get("OFFICE_OLLAMA_MODEL", "")))
    with make_server("127.0.0.1", 8787, app, handler_class=NoAccessLog) as server:
        print("Office model bridge: http://127.0.0.1:8787 (local only)", flush=True)
        server.serve_forever()
