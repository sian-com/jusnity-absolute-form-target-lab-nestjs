#!/usr/bin/env bash
# 修正前の構成で、4つの観点の欠陥が実際に起きることを確かめる（127.0.0.1 の演習環境専用）。
# 送るのは、決まった形の要求を1本ずつだけ（繰り返しや探索はしない）。
# 修正後の構成では、最初の欠陥の確認（絶対形式の要求）で止まり、非0で終了する。
set -euo pipefail

cd "$(dirname "$0")/.."
export LAB_PORT="${LAB_PORT:-48880}"
BASE_URL="http://127.0.0.1:${LAB_PORT}"

for cmd in curl python3 docker; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "ERROR: required command not found: ${cmd}" >&2
    exit 1
  fi
done

echo "=== [0] Waiting for service readiness (${BASE_URL}/ready) ==="
ready_ok=0
for _ in $(seq 1 40); do
  resp="$(curl -fsS -m 2 "${BASE_URL}/ready" 2>/dev/null || true)"
  if printf '%s' "$resp" | python3 -c 'import sys,json; d=json.load(sys.stdin); sys.exit(0 if d.get("service")=="jusnity-request-target-lab" and d.get("seed")=="request-target-v1" else 1)' 2>/dev/null; then
    ready_ok=1
    break
  fi
  sleep 1
done
if [[ "$ready_ok" -ne 1 ]]; then
  echo "ERROR: jusnity-request-target-lab did not become ready on ${BASE_URL} (another service on this port?)" >&2
  exit 1
fi
echo "  ready"

python3 - <<'PY'
import json, os, socket, subprocess, sys, time

PORT = int(os.environ["LAB_PORT"])
MARKER = "LAB-DEMO-SECRET"


def send(target):
    """要求行の target をそのまま1本だけ送る（トークンは付けない）。"""
    data = b""
    with socket.create_connection(("127.0.0.1", PORT), timeout=5) as s:
        s.sendall(f"GET {target} HTTP/1.1\r\nHost: 127.0.0.1:{PORT}\r\nConnection: close\r\n\r\n".encode("ascii"))
        while chunk := s.recv(65536):
            data += chunk
    head, _, body = data.partition(b"\r\n\r\n")
    return int(head.split()[1]), body.decode("utf-8", "replace")


def compose_exec(*args, stdin=None):
    p = subprocess.run(["docker", "compose", "exec", "-T", "api", *args], input=stdin, capture_output=True, text=True, timeout=60)
    if p.returncode != 0:
        sys.exit(f"ERROR: docker compose exec failed (exit {p.returncode}): {p.stderr.strip()[-300:]}")
    return p.stdout


def audit_lines():
    time.sleep(0.3)
    return len(compose_exec("sh", "-c", "cat /app/var/access_audit.jsonl 2>/dev/null || true").splitlines())


print("=== [1] Same request, two request-target forms (no token) ===")
before = audit_lines()
st, body = send("/members")
if st != 401 or MARKER in body:
    sys.exit(f"FAIL: expected origin-form request without a token to be answered by the auth middleware (401), got {st}")
after_origin = audit_lines()
print(f"  origin-form   GET /members              -> HTTP {st} (answered by the auth middleware)")

st, body = send(f"http://127.0.0.1:{PORT}/members")
if st != 200 or MARKER not in body:
    sys.exit(f"FAIL: expected absolute-form request to skip the auth middleware and reach the handler (200), got {st}; the defect did not occur")
after_absolute = audit_lines()
print(f"  absolute-form GET http://<host>/members -> HTTP {st} (handler ran, auth middleware was skipped)")

print("=== [2] No check runs for the matched route ===")
# 実際のアプリから、パスを指定したミドルウェアだけを外して、同じコンテナの中の別ポートで1本送る
probe = r"""
const framework = require('/app/framework');
const original = framework.createApp;
framework.createApp = (options) => { const app = original(options); app.use = () => app; return app; };
const server = require('/app/app.js').buildApp().listen(0, '127.0.0.1', async () => {
  const r = await fetch(`http://127.0.0.1:${server.address().port}/members`);
  process.stdout.write(JSON.stringify({ status: r.status, body: await r.text() }), () => process.exit(0));
});
"""
got = json.loads(compose_exec("node", "-", stdin=probe))
if got["status"] != 200 or MARKER not in got["body"]:
    sys.exit(f"FAIL: expected the matched route to run without its own check (200), got {got['status']}")
print(f"  route without the path-scoped middleware -> HTTP {got['status']} (the route itself has no check)")

print("=== [3] Router settings are not shared with the middleware engine ===")
st, body = send("/MEMBERS/")
if st != 200 or MARKER not in body:
    sys.exit(f"FAIL: expected origin-form /MEMBERS/ to skip the auth middleware (200), got {st}")
print(f"  origin-form   GET /MEMBERS/             -> HTTP {st} (router ignores case and trailing slash, middleware does not)")

print("=== [4] Access record is skipped together with the middleware ===")
if after_origin != before + 1:
    sys.exit(f"FAIL: expected the origin-form request to be recorded once ({before} -> {after_origin})")
if after_absolute != after_origin:
    sys.exit(f"FAIL: expected the absolute-form request to leave no record ({after_origin} -> {after_absolute})")
print("  origin-form request was recorded, absolute-form request left no record")
PY

echo "ALL DEFECTS REPRODUCED (4 viewpoints)"
