#!/usr/bin/env bash
# サポート用のトンネル。学生がターミナルで `sos` と打つと（run.py が置く ~/.knowvel/src/support.sh を呼ぶだけのコマンド）、確認コードが出る。
# スタッフがサポート用の GitHub アカウントでコードを承認すると、スタッフの VS Code から、この Codespace に入れる。
# Ctrl+C で止めると、トンネルを止めて登録を消し、合鍵を GitHub で取り消してから、ファイルを消す。
# スタッフは、学生の画面に出たコードだけを承認する（チャットなどで送られたコードは承認しない。承認した人の合鍵が、コードを出した機械に渡るため）。
# 合鍵の権限は read:user・read:org だけ（2026年12月2日に確かめた）。取り消すと、アカウントの持ち主に GitHub からメールが届く。
set -u

DIR=/tmp/knowvel-support
DATA="$DIR/data"
# 合鍵を取り消すために、保存のときの暗号化を切る（暗号化の鍵はホスト名だけなので、切っても守りは変わらない）
export VSCODE_CLI_DISABLE_KEYCHAIN_ENCRYPT=1

# トンネルの名前：英小文字・数字・- だけ、20文字まで
raw="${GITHUB_USER:-${CODESPACE_NAME:-$(hostname)}}"
NAME="ks-$(printf '%s' "$raw" | tr 'A-Z' 'a-z' | tr -c 'a-z0-9-' '-' | cut -c1-17)"

case "$(uname -m)" in
  x86_64) OS=cli-alpine-x64 ;;
  aarch64 | arm64) OS=cli-alpine-arm64 ;;
  *) echo "この環境では使えません（$(uname -m)）"; exit 1 ;;
esac

cleanup() {
  trap - EXIT INT TERM
  echo
  echo "片付けています…"
  if [ -x "$DIR/code" ]; then
    "$DIR/code" tunnel kill --cli-data-dir "$DATA" >/dev/null 2>&1
    "$DIR/code" tunnel unregister --cli-data-dir "$DATA" >/dev/null 2>&1
  fi
  # 合鍵を GitHub に送って取り消す（ログインなしで呼ぶ API。合鍵はコマンドの引数に出さない）
  python3 - "$DATA/token.json" <<'PY'
import json, sys, urllib.request
try:
    raw = json.load(open(sys.argv[1]))
    tok = json.loads(raw)["a"] if isinstance(raw, str) else None
except Exception:
    tok = None
if not tok:
    print("取り消す合鍵: なし")
    sys.exit()
req = urllib.request.Request(
    "https://api.github.com/credentials/revoke",
    data=json.dumps({"credentials": [tok]}).encode(),
    headers={"Accept": "application/vnd.github+json", "Content-Type": "application/json", "User-Agent": "knowvel-support"},
    method="POST",
)
try:
    with urllib.request.urlopen(req, timeout=20) as r:
        print("合鍵の取り消し:", r.status)
except Exception as e:
    print("合鍵の取り消しに失敗:", e)
PY
  [ -x "$DIR/code" ] && "$DIR/code" tunnel user logout --cli-data-dir "$DATA" >/dev/null 2>&1
  rm -rf "$DIR"
  echo "終わりました。スタッフはもう入れません。"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

mkdir -p "$DIR"
echo "準備しています（1分ほどかかることがあります）…"
if ! curl -fsSL --max-time 120 "https://code.visualstudio.com/sha/download?build=stable&os=$OS" -o "$DIR/cli.tgz" ||
  ! tar xzf "$DIR/cli.tgz" -C "$DIR"; then
  echo "道具を取ってこられませんでした。近くのスタッフに声をかけてください。"
  exit 1
fi

echo
echo "=============================================================="
echo " 下に出る「code XXXX-XXXX」の8文字を、スタッフに画面で見せてください。"
echo " 終わるときは Ctrl+C を押してください。"
echo "=============================================================="
"$DIR/code" tunnel user login --provider github --cli-data-dir "$DATA" || exit 1

echo
echo "スタッフが入れるようになりました（名前：$NAME）。終わるときは Ctrl+C を押してください。"
"$DIR/code" tunnel --accept-server-license-terms --name "$NAME" --cli-data-dir "$DATA"
