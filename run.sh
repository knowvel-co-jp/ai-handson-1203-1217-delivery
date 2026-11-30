#!/usr/bin/env bash
# テンプレートの入口（.devcontainer/knowvel.sh）から、起動のたび・接続のたびに呼ばれる。
# 入口は start / attach を引数で渡してくるが、どちらも同じことをするので使わない。

HERE="$(cd "$(dirname "$0")" && pwd)"
WORKSPACE="${KNOWVEL_WORKSPACE:-$PWD}"
KNOWVEL_HOME="${KNOWVEL_HOME:-$HOME/.knowvel}"

# ---- 足す道具（apt） -------------------------------------------------------
# 入っていないものだけを、後ろで入れる（入れ終わるのを待たない。1分ほどかかることがある）。
# flock -n：ほかで入れている途中なら何もしない。結果は ~/.knowvel/apt.log に残る。
# Claude Code などが apt を使っている途中なら、終わるのを待つ（すぐに失敗しない）。
#   update：ロック（lists/lock）を待つ設定がないため、10秒おきに2分までやり直す
#   install：DPkg::Lock::Timeout で2分まで待つ
APT_PACKAGES=""

missing=""
for p in $APT_PACKAGES; do
  [ "$(dpkg-query -W -f='${Status}' "$p" 2>/dev/null)" = "install ok installed" ] || missing="$missing $p"
done
if [ -n "$missing" ]; then
  mkdir -p "$KNOWVEL_HOME"
  # shellcheck disable=SC2016,SC2086  # 中の $ は bash -c の側で展開する・$missing は分けて渡す
  setsid -f flock -n "$KNOWVEL_HOME/apt.lock" bash -c '
    updated=""
    for _ in {1..12}; do
      sudo apt-get update -qq && { updated=1; break; }
      sleep 10
    done
    [ -n "$updated" ] &&
      sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=120 install -y -qq --no-install-recommends "$@" &&
      echo "[knowvel] apt 完了: $*"' _ $missing \
    </dev/null >>"$KNOWVEL_HOME/apt.log" 2>&1
  echo "[knowvel] 道具: 後ろで入れ始めた（${missing# }）"
fi

# ---- 設定・サーバー・初期ファイル（run.py） -----------------------------------
# run.py は、初期化の状態を reset-status.txt に書く（前の回の状態が残らないよう、先に消す）
status_file="$KNOWVEL_HOME/reset-status.txt"
rm -f "$status_file"
# -I：学生の環境の Python の設定（PYTHONPATH やユーザーのパッケージ）に左右されないようにする
python3 -I "$HERE/run.py"

# ---- START.md の先頭に、配信の版（コミットの日時）と初期化の状態を出す ---------------
# 学生は、授業の冒頭にスクリーンに映した版と見比べる。古いままなら、タブを開き直す（接続のたびに取り込むため）。
# 版はコミットの日時（日本時間）。push するだけで変わるので、上げ忘れがない。
# キーの確認の次の空行の後に、目印の行・状態の行・空行を入れる。目印から3行を、毎回書き直す。
# START.md は、テンプレートの start-page.mjs が起動のたびに作り直す（接続のときは作り直さない）。
start_md="$WORKSPACE/START.md"
if [ -f "$start_md" ]; then
  when="$(TZ=Asia/Tokyo git -C "$HERE" log -1 --date=format-local:'%-m/%-d %H:%M' --format=%cd 2>/dev/null)"
  if [ -f "$status_file" ]; then
    reset="$(head -n 1 "$status_file")"
  else
    reset="初期化の状態：確認できませんでした（近くのスタッフに声をかけてください）"
  fi
  line="**配信：${when:-不明} の版${reset:+・$reset}**"
  mark='<!-- knowvel:版（この下の行は Knowvel が毎回書き直す） -->'
  mkdir -p "$KNOWVEL_HOME"
  awk -v mark="$mark" -v line="$line" '
    $0 == mark { skip = 2; next }       # 前に書いた目印・状態・空行を消す
    skip > 0 { skip--; next }
    { print }
    key && !done && $0 == "" { print mark; print line; print ""; done = 1 }
    /^\*\*キーの確認/ { key = 1 }
    END { if (!done) { print mark; print line; print "" } }
  ' "$start_md" >"$KNOWVEL_HOME/START.md.tmp" && mv "$KNOWVEL_HOME/START.md.tmp" "$start_md"
  echo "[knowvel] START.md: ${line//\*/}"
fi
