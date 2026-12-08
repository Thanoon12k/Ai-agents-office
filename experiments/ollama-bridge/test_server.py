from io import BytesIO
from secrets import token_hex
import json
import unittest
from server import create_app, MAX_BODY

class BridgeTest(unittest.TestCase):
    def setUp(self):
        self.token = token_hex(32)
        self.calls = []
        def infer(role, source):
            self.calls.append((role, source))
            if source == "fail":
                raise OSError("sensitive implementation detail")
            return "نتيجة نموذج تجريبي"
        self.app = create_app(self.token, infer)

    def request(self, body, *, authorized=True, path="/v1/tasks"):
        raw = body if isinstance(body, bytes) else json.dumps(body).encode()
        env = {"REQUEST_METHOD":"POST", "PATH_INFO":path,
               "HTTP_AUTHORIZATION":f"Bearer {self.token}" if authorized else "",
               "CONTENT_TYPE":"application/json", "CONTENT_LENGTH":str(len(raw)),
               "wsgi.input": BytesIO(raw)}
        capture = []
        chunks = self.app(env, lambda status, headers: capture.append((status, dict(headers))))
        self.assertEqual(capture[0][1]["Cache-Control"], "no-store")
        return int(capture[0][0].split()[0]), json.loads(b"".join(chunks))

    def test_valid(self):
        self.assertEqual(self.request({"agent":"organize","text":" أنجز الفاتورة "}),
                         (200, {"result":"نتيجة نموذج تجريبي"}))
        self.assertEqual(self.calls, [("organize", "أنجز الفاتورة")])

    def test_denials(self):
        for body, kw, code in [
            ({"agent":"analyze","text":"hi"}, {"authorized":False}, 401),
            ({"agent":"browse","text":"hi"}, {}, 400),
            ({"agent":[],"text":"hi"}, {}, 400),
            ({"agent":"analyze","text":"   "}, {}, 400),
            (b"x" * (MAX_BODY+1), {}, 413),
            (b"not JSON", {}, 400),
            (b"{}", {"path":"/other"}, 404),
        ]:
            self.assertEqual(self.request(body, **kw)[0], code)
        self.assertEqual(self.calls, [])

    def test_upstream_error_does_not_leak(self):
        self.assertEqual(self.request({"agent":"summarize","text":"fail"}),
                         (502, {"error":"model_unavailable"}))

if __name__ == "__main__":
    unittest.main()
