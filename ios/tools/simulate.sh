#!/bin/bash
# Runs the debug build in an iPhone simulator, checks storage across a relaunch and takes screenshots.
set -euo pipefail
cd "$(dirname "$0")/.."
ID=com.tabowsy.mx5nd-dash; O=build/sim; mkdir -p $O
xcodebuild -project MX5Dash.xcodeproj -scheme MX5Dash -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO -quiet build
DEV=$(xcrun simctl list devices available -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print([x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if 'iPhone' in x['name'] and 'Pro' in x['name']][-1])")
xcrun simctl bootstatus "$DEV" -b >/dev/null
xcrun simctl install "$DEV" build/dd/Build/Products/Debug-iphonesimulator/MX5Dash.app
go() { xcrun simctl terminate "$DEV" $ID 2>/dev/null || true; SIMCTL_CHILD_MX5_TEST=$1 xcrun simctl launch "$DEV" $ID >/dev/null; sleep "$2"; }
DOC="$(xcrun simctl get_app_container "$DEV" $ID data)/Library/Caches"
xcrun simctl privacy "$DEV" grant all $ID || true
for n in 1 2; do rm -f "$DOC/selftest.json"; go check 25; xcrun simctl io "$DEV" screenshot $O/start$n.png; cat "$DOC/selftest.json" | tee $O/check$n.json; echo; done
rm -f "$DOC/selftest.json"; go live 8; cat "$DOC/selftest.json" | tee $O/live.txt; echo
grep -q '"count": 1' $O/live.txt || { echo "Live Activity did not start"; exit 1; }
xcrun simctl launch "$DEV" com.apple.Preferences >/dev/null; sleep 3; xcrun simctl io "$DEV" screenshot $O/island.png
# Widget screens in several states, drawn by the DashPreview tool.
xcodebuild -project MX5Dash.xcodeproj -target DashPreview -configuration Debug -sdk iphonesimulator CODE_SIGNING_ALLOWED=NO SYMROOT=build/pv -quiet build
xcrun simctl install "$DEV" build/pv/Debug-iphonesimulator/DashPreview.app
xcrun simctl launch "$DEV" com.tabowsy.mx5nd-dash.preview >/dev/null
PV="$(xcrun simctl get_app_container "$DEV" com.tabowsy.mx5nd-dash.preview data)/Documents/preview.png"
for i in $(seq 1 30); do [ -s "$PV" ] && break; sleep 2; done
cp "$PV" $O/widgets.png || echo "widget screenshot missing"
for l in race modern classic minimal; do go $l 8; xcrun simctl io "$DEV" screenshot $O/$l.png; done
python3 - <<'P'
import json
r=json.load(open('build/sim/check2.json'))
assert r['secure'] and r['bluetooth'] and r['connectShown'] and r['inflate']=='function', r
assert r['localBefore']=='kept' and r['idbBefore']=='kept', 'storage lost after relaunch'
assert r['copied']=='yes' and r['fonts']>0, r
P
# Small copies in the build log, for a quick look without downloading the artifact.
for f in $O/*.png; do sips -Z 900 -s format jpeg -s formatOptions 45 "$f" --out /tmp/s.jpg >/dev/null; echo "SHOT $(basename "$f" .png) $(base64 -i /tmp/s.jpg | tr -d '\n')"; done
[ -s $O/widgets.png ] && sips -Z 2400 -s format jpeg -s formatOptions 70 $O/widgets.png --out /tmp/w.jpg >/dev/null && echo "WIDE $(base64 -i /tmp/w.jpg | tr -d '\n')"  || true
