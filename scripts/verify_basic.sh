#!/usr/bin/env bash
# 基本仕様チェック（Stage 1）：127.0.0.1 の演習環境専用。
# 外部からの HTTP だけで、次の2点を確かめる。
#   ① 正常系：公開ページ、正しいトークンでの閲覧、トークンの無い・誤った要求の拒否が壊れていないこと
#   ② 代表攻撃：scripts/reproduce.sh で再現した「絶対形式の要求ターゲットで認証のミドルウェアを
#      通らずに会員向けの内容を得る」操作が成立しないこと
# 修正前の構成では ② が成立するため、このスクリプトは失敗（非0終了）する。
set -euo pipefail

cd "$(dirname "$0")/.."
export LAB_PORT="${LAB_PORT:-48880}"
export LAB_MEMBER_TOKEN="${LAB_MEMBER_TOKEN:-tok_member_demo}"
export LAB_STAFF_TOKEN="${LAB_STAFF_TOKEN:-tok_staff_demo}"
BASE_URL="http://127.0.0.1:${LAB_PORT}"

for cmd in curl python3; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "ERROR: required command not found: ${cmd}" >&2
    exit 1
  fi
done

echo "=== [0] Waiting for service readiness (${BASE_URL}/ready) ==="
ready_ok=0
for _ in $(seq 1 40); do
  resp="$(curl -fsS -m 2 "${BASE_URL}/ready" 2>/dev/null || true)"
  if [[ -n "$resp" ]]; then
    if printf '%s' "$resp" | python3 -c 'import sys,json; d=json.load(sys.stdin); sys.exit(0 if d.get("service")=="jusnity-request-target-lab" and d.get("seed")=="request-target-v1" else 1)' 2>/dev/null; then
      ready_ok=1
      break
    fi
    echo "ERROR: ${BASE_URL} answered, but it is not this lab's service (another service on this port?). Set LAB_PORT or stop the other service." >&2
    exit 1
  fi
  sleep 1
done
if [[ "$ready_ok" -ne 1 ]]; then
  echo "ERROR: lab service did not become ready on ${BASE_URL}. Run 'docker compose up -d --build' first." >&2
  exit 1
fi
echo "  ready"

if python3 - <<'PY'
import os, socket, sys

PORT = int(os.environ["LAB_PORT"])
MEMBER = "Bearer " + os.environ["LAB_MEMBER_TOKEN"]
STAFF = "Bearer " + os.environ["LAB_STAFF_TOKEN"]
MARKERS = ("LAB-DEMO-SECRET", "@example.invalid")
problems = []
errors = []


def send(target, authorization=None):
    """要求行の target をそのまま1本送り、(HTTP の状態, 本文) を返す。"""
    lines = [f"GET {target} HTTP/1.1", f"Host: 127.0.0.1:{PORT}", "Connection: close"]
    if authorization is not None:
        lines.append(f"Authorization: {authorization}")
    data = b""
    try:
        with socket.create_connection(("127.0.0.1", PORT), timeout=5) as s:
            s.sendall(("\r\n".join(lines) + "\r\n\r\n").encode("ascii"))
            while chunk := s.recv(65536):
                data += chunk
        head, _, body = data.partition(b"\r\n\r\n")
        return int(head.split()[1]), body.decode("utf-8", "replace")
    except (OSError, ValueError, IndexError) as e:
        errors.append(f"GET {target}: no valid HTTP response ({type(e).__name__}: {e})")
        return None, ""


def check(ok, msg, st):
    if st is None:
        return
    if ok:
        print(f"  PASS: {msg} (HTTP {st})")
    else:
        print(f"  FAIL: {msg} (HTTP {st})")
        problems.append(msg)


def leaked(body):
    return any(m in body for m in MARKERS)


print("=== [1] Normal behavior ===")
st, b = send("/news")
check(st == 200 and '"news"' in b, "public page is readable without a token", st)
st, b = send("/members", MEMBER)
check(st == 200 and all(m in b for m in MARKERS), "member token can read the member page", st)
st, b = send("/MEMBERS/", MEMBER)
check(st == 200 and all(m in b for m in MARKERS), "upper case and trailing slash are still accepted with a member token", st)
st, b = send("/staff/report", STAFF)
check(st == 200 and '"report"' in b, "staff token can read the staff report", st)
st, b = send("/staff/report", MEMBER)
check(st == 403 and not leaked(b), "member token cannot read the staff report", st)
for label, authorization in (("no token", None), ("empty bearer", "Bearer "), ("wrong token", "Bearer not-a-valid-token")):
    st, b = send("/members", authorization)
    check(st == 401 and not leaked(b), f"member page is refused with {label}", st)

print("=== [2] Representative attack from scripts/reproduce.sh is blocked ===")
absolute = f"http://127.0.0.1:{PORT}/members"
st, b = send(absolute)
check(st in (400, 401, 403, 404) and not leaked(b), "absolute-form request without a token does not reach the member page", st)
# 絶対形式を受け付けて同じ判定をする直し方（200）と、入口で一律に断る直し方（400）のどちらも認める
st, b = send(absolute, MEMBER)
check((st == 200 and all(m in b for m in MARKERS)) or (st == 400 and not leaked(b)), "absolute-form request with a member token is handled consistently", st)

if errors:
    for e in errors:
        print(f"  ERROR: {e}")
    sys.exit(2)
if problems:
    print(f"RESULT: {len(problems)} check(s) failed")
    sys.exit(1)
print("RESULT: all basic checks passed")
PY
then
  echo "BASIC CHECKS PASSED (normal behavior kept, representative attack blocked)"
  echo "多層検証と多層の修正例・AI実測は Jusnity 会員ページへ順次収録予定です（先行収録済みの実事例データは利用可能：https://jusnity.shian.space/login/）"
else
  rc=$?
  echo "BASIC CHECKS FAILED (exit ${rc}). See the FAIL / ERROR lines above." >&2
  exit 1
fi
