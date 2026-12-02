# ai-handson-1203-1217-delivery

授業の Codespace（テンプレート `knowvel-co-jp/ai-handson-1203-1217`）に、Knowvel から設定・教材・サーバーを届けるリポジトリです。テンプレートの `.devcontainer/knowvel.sh` が、起動・接続のたびにこのリポジトリを `~/.knowvel/src` に git で取ってきて、`run.sh` を実行します。`run.sh` は足りない道具を apt で入れ始めてから、`run.py` を呼びます。

| ファイル | 届け先・扱い |
| --- | --- |
| `run.sh` | 入口から呼ばれる（入口はこのファイル名で固定。中身は後から変えられる）。足す道具（`APT_PACKAGES`）を、足りなければ後ろで apt で入れてから、`run.py` を呼ぶ |
| `run.py` | 起動・接続のたびに実行する処理（`python3 run.py`。起動・接続のどちらも同じことをする）。標準ライブラリだけを使う |
| `server.mjs` | 作る場所の `.knowvel/server.mjs`（プレビューのサーバー）。毎回上書きしてコミット |
| `claude/CLAUDE.md`・`claude/settings.json` | `~/.claude/` に毎回上書き |
| `vscode-settings.json` | `.vscode/settings.json` に毎回上書き |
| `git-exclude.txt` | `.git/info/exclude` の Knowvel の区画に毎回上書き（コミットしないもの） |
| `run.py` の `FOLDERS` | 作る場所に、資料を入れる先のフォルダー（`美術館の資料/`）を空で作る。無いときだけ作り、中身には触らない |
| `starter/` | 作る場所の初期ファイル。Knowvel の版のままなら替える。`starter.json` の `resetId` で1回だけ強制的に初期化 |
| `starter.json` | `resetId`（初期化の合図）と、過去に配った初期ファイルの sha256（`history`） |
| `support.sh` | サポート用のトンネル。学生がターミナルで `sos` と打つと動く（`run.py` が `~/.local/bin/sos` を置く）。出た確認コードをスタッフがサポート用の GitHub アカウントで承認すると、スタッフの VS Code から入れる。Ctrl+C で止めると、トンネルの登録と合鍵を消して取り消す |
| `VERSION` | 版の表示 |

## 変えるときの決まり

- `main` に入れたものは、学生が次に Codespace を起動・接続したときに届く。先に `next` ブランチに push し、Codespaces Secret の `KNOWVEL_BRANCH=next` を付けた Knowvel の試験用のリポジトリで確かめてから、`main` に入れる。
- `run.py`・`run.sh` は、前の版に戻さない（直すときは、前に進める形で直す）。前の版には、済んだ初期化の記録の読み方などの不具合が残っている。教材を戻したいときは、`starter/` と `starter.json` だけを戻す。
- 初期ファイルを直すときは、それまでの版の sha256 を `starter.json` の `history` に足す（足さないと、古い版のままの学生の分も「学生が変えた」とみなされ、替わらない）。
- `resetId` は、使ったことのない値にする。済んだ値は学生ごとに記録されているので、同じ値に戻しても初期化は繰り返さない。
