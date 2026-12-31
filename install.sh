#!/bin/bash
# Installs tt Auth, retires the old "琉璃" copy to the Trash, and puts a shortcut on the Desktop.
# Accounts live in the keychain and are not touched.
set -euo pipefail
cd "$(dirname "$0")"
NEW="/Applications/tt Auth.app"; OLD="/Applications/琉璃.app"; LINK="$HOME/Desktop/tt Auth"
codesign --verify --strict "tt Auth.app"
if [ -e "$LINK" ] && [ ! -L "$LINK" ]; then echo "桌面上已有同名文件“tt Auth”，请先改名或移走"; exit 1; fi
pkill -x Liuli || true; pkill -x ttAuth || true; sleep 1
ditto "tt Auth.app" "$NEW"
codesign --verify --strict "$NEW"
if [ -e "$OLD" ]; then /usr/bin/trash "$OLD"; echo "旧版“琉璃”已移到废纸篓"; fi
ln -sfn "$NEW" "$LINK"
touch "$NEW"
echo "已安装：$NEW"; echo "桌面快捷方式：$LINK"
open "$NEW"
