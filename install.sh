#!/bin/sh
# 별고래를 Herdr에 설치한다. 다시 실행하면 새로 고친다. 바뀌는 파일은 먼저 백업한다.
set -e
cd "$(dirname "$0")"
PATH="$HOME/.local/bin:$PATH"; HOME_APP="${HERDR_APP_HOME:-$HOME/.config/herdr-app}"; SHARE="$HOME/.local/share"
for c in herdr-app hc swiftc clang python3; do command -v $c >/dev/null || { echo "$c 이(가) 필요합니다. README의 준비물을 확인해 주세요."; exit 1; }; done
[ -d "$HOME_APP" ] || { echo "Herdr 설정 폴더가 없습니다: $HOME_APP"; exit 1; }

BACKUP="$HOME_APP/star-whale-backup/$(date +%Y%m%d-%H%M%S)"
put() { # put <원본> <놓을 곳>
  if [ -e "$2" ]; then mkdir -p "$BACKUP"; cp -R "$2" "$BACKUP/$(basename "$(dirname "$2")")-$(basename "$2")"; fi
  mkdir -p "$(dirname "$2")"
  if [ -d "$1" ]; then mkdir -p "$2"; cp -R "$1/." "$2/"; else cp "$1" "$2"; fi
}

echo "1/4 별고래 만들기"
put star-whale "$SHARE/star-whale"
[ -f "$SHARE/star-whale/whale.dat" ] || sh "$SHARE/star-whale/art/make.sh"
sh "$SHARE/star-whale/build.sh"

echo "2/4 브라우저 만들기"
put pane-browser "$SHARE/pane-browser"
sh "$SHARE/pane-browser/build.sh"
mkdir -p "$HOME/.local/bin"; chmod +x "$SHARE/pane-browser/pane-browser.py"; ln -sf "$SHARE/pane-browser/pane-browser.py" "$HOME/.local/bin/pane-browser"

echo "3/4 모드와 테마 놓기"
put star-desk "$HOME_APP/mods/star-desk"
put themes/star-whale.json "$HOME_APP/themes/star-whale.json"
put claude/star-whale.json "$HOME/.claude/themes/star-whale.json"

echo "4/4 별고래 띄우고 화면 배치에 넣기"
T=$(hc ls --json | python3 -c 'import json,sys; print(next((t["address"] for t in json.load(sys.stdin)["terminals"] if t.get("name")=="star-whale" and t["state"]=="live"), ""))')
[ -n "$T" ] || T=$(hc run --bg --no-parent --keep --name star-whale --cwd "$SHARE/star-whale" --json "$SHARE/star-whale/bin/star-whale" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("address") or d.get("terminal"))')
sed "s/@whale@/$T/" layouts/star-whale.json > "${TMPDIR:-/tmp}/star-whale.layout.json"
put "${TMPDIR:-/tmp}/star-whale.layout.json" "$HOME_APP/layouts/star-whale.json"; rm -f "${TMPDIR:-/tmp}/star-whale.layout.json"
cp layouts/star-whale.png "$HOME_APP/layouts/star-whale.png"

echo; echo "설치했습니다."
[ -d "$BACKUP" ] && echo "원래 파일: $BACKUP"
echo "화면 켜기:   herdr-app do layout.switch '{\"name\":\"star-whale\"}'"
echo "Claude Code: /theme 에서 '별고래' 선택"
