#!/bin/bash
# Builds Specto for a real iPhone or iPad, with the Apple Watch app it carries, and installs it.
# The device must have been paired with this Mac once; after that it is reached over the cable
# or over the local network, whichever is there.
#
#   Scripts/install-device.sh                 # the first paired iPhone or iPad
#   Scripts/install-device.sh "My iPhone"     # by name or by identifier
#
# Signing needs your Apple developer team in Config/Local.xcconfig (docs/mobile.md). With a free
# team the app runs for seven days; running this again renews it and keeps the app's data.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if ! grep -q "^DEVELOPMENT_TEAM" Config/Local.xcconfig 2>/dev/null; then
  echo "Put your Apple developer team in Config/Local.xcconfig first: DEVELOPMENT_TEAM = ABCDE12345" >&2
  exit 1
fi

WANTED="${1:-}"
LIST="$(mktemp)"
trap 'rm -f "$LIST"' EXIT
xcrun devicectl list devices --json-output "$LIST" >/dev/null

DEVICE="$(python3 - "$LIST" "$WANTED" <<'PY'
import json
import sys

devices = json.load(open(sys.argv[1]))["result"]["devices"]
wanted = sys.argv[2].lower()
for device in devices:
    hardware = device.get("hardwareProperties", {})
    if hardware.get("platform") != "iOS" or hardware.get("reality") != "physical":
        continue
    if device.get("connectionProperties", {}).get("pairingState") != "paired":
        continue
    name = device.get("deviceProperties", {}).get("name", "")
    udid = hardware.get("udid", "")
    if wanted and wanted not in (name.lower(), udid.lower(), device.get("identifier", "").lower()):
        continue
    print(udid)
    break
PY
)"

if [ -z "$DEVICE" ]; then
  echo "No paired iPhone or iPad found${WANTED:+ named \"$WANTED\"}. Connect it by cable once and trust this Mac." >&2
  exit 1
fi

python3 Scripts/generate-mobile-project.py --check

xcodebuild \
  -project SpectoMobile.xcodeproj \
  -scheme SpectoMobile \
  -configuration "${CONFIGURATION:-Debug}" \
  -destination "platform=iOS,id=$DEVICE" \
  -derivedDataPath .build/xcode-mobile-device \
  -allowProvisioningUpdates \
  -allowProvisioningDeviceRegistration \
  -quiet \
  build

APP=".build/xcode-mobile-device/Build/Products/${CONFIGURATION:-Debug}-iphoneos/Specto.app"
xcrun devicectl device install app --device "$DEVICE" "$APP"

echo "Installed Specto. The first time, trust the developer on the device:"
echo "Settings > General > VPN & Device Management."
