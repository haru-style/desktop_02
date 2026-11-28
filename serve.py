"""하늘병원 예약 화면 로컬 서버.

실행: python serve.py  →  브라우저에서 http://127.0.0.1:8000

- 폴더의 파일은 그대로 보여준다.
- /env.js 요청이 오면 .env 파일에서 브라우저에 보내도 되는 값(PUBLIC_KEYS)만 골라 만들어 준다.
  .env를 고친 뒤 브라우저를 새로고침하면 바로 반영된다.
- .env, .git처럼 점(.)으로 시작하는 파일·폴더는 내보내지 않는다.
"""
import io
import json
import urllib.parse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent
# 브라우저에 그대로 보이는 값만 적는다. secret·service_role 키 이름은 절대 추가하지 말 것
PUBLIC_KEYS = ("SUPABASE_URL", "SUPABASE_ANON_KEY")


def read_env(path):
    """KEY=value 형식의 .env를 dict로 읽는다. 빈 줄과 #으로 시작하는 줄은 건너뛴다."""
    values = {}
    if path.exists():
        for line in path.read_text(encoding="utf-8-sig").splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                key, value = line.split("=", 1)
                values[key.strip()] = value.strip().strip("\"'")
    return values


class Handler(SimpleHTTPRequestHandler):
    def send_head(self):  # GET·HEAD 둘 다 여기를 거친다
        path = urllib.parse.unquote(urllib.parse.urlsplit(self.path).path)
        if any(part.startswith(".") for part in path.split("/")):
            self.send_error(404)
            return None
        if path == "/env.js":
            env = read_env(ROOT / ".env")
            public = {key: env.get(key, "") for key in PUBLIC_KEYS}
            data = f"window.ENV = {json.dumps(public)};\n".encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/javascript; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            return io.BytesIO(data)
        return super().send_head()


if __name__ == "__main__":
    server = ThreadingHTTPServer(("127.0.0.1", 8000), partial(Handler, directory=str(ROOT)))
    print("http://127.0.0.1:8000 에서 실행 중입니다. 끄려면 Ctrl+C")
    server.serve_forever()
