#!/bin/sh
# 소스를 고친 뒤 실행하면 앱을 다시 만든다.
set -e
cd "$(dirname "$0")"; A=PaneBrowser.app/Contents; mkdir -p $A/MacOS; cp src/Info.plist $A/Info.plist
swiftc -O -swift-version 5 src/*.swift -o $A/MacOS/pane-browser.new
mv $A/MacOS/pane-browser.new $A/MacOS/pane-browser
codesign -f -s - PaneBrowser.app 2>/dev/null
echo built
