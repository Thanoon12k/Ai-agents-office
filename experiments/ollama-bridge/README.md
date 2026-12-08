# Optional local model adapter (not connected to the Android app)

A small experiment for later private integration. It calls a locally installed model through [Ollama chat](https://docs.ollama.com/api/chat). The Android app works offline and does **not** use it.

- Configure `OFFICE_OLLAMA_MODEL` to the name of a local model already installed in Ollama.
- Set `OFFICE_ACCESS_TOKEN` to a random ASCII alphanumeric token of at least 32 characters. Do not commit it or put it in an APK.
- Run `python3 server.py`. The bridge binds to loopback only, port 8787; it is not a public deployment.
- `POST /v1/tasks` requires `Authorization: Bearer …` and JSON `{"agent":"summarize","text":"..."}`. It returns `{"result":"..."}` on success. Allowed modes are `organize`, `summarize`, and `analyze`. It only returns text; no external tools or actions are enabled.
- Run `python3 -m unittest -v` for the contract checks. These use a stub in place of the model; they do not verify inference quality or deployment.

Before any client integration, agree on the endpoint, disclosures, access and retention. This sample does not store task payloads, but reverse-proxy/model logging would be an operator setting. Do not expose the built-in development server publicly.
