#!/bin/bash
# Builds an unsigned (fake-signed) Manfath IPA on macOS.
# The IPA carries the packet-tunnel entitlements via ldid so the user's
# signing tool can re-sign app + extension with a VPN-capable certificate.
# Invoke via: bash scripts/build_ipa.sh
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "error: xcodegen is not installed (brew install xcodegen)" >&2
  exit 1
fi

if ! command -v ldid >/dev/null 2>&1; then
  echo "error: ldid is not installed (brew install ldid)" >&2
  echo "ldid is required to fake-sign the app and tunnel extension with entitlements." >&2
  exit 1
fi

# Icon is stored as base64 text in the repo; decode it before generating.
if [ -f Assets/icon-1024.b64 ]; then
  mkdir -p Assets.xcassets/AppIcon.appiconset
  openssl base64 -d -in Assets/icon-1024.b64 \
    -out Assets.xcassets/AppIcon.appiconset/icon-1024.png
fi

xcodegen generate

rm -rf build
mkdir -p build

if ! xcodebuild \
  -project Manfath.xcodeproj \
  -scheme Manfath \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build > build/xcodebuild.log 2>&1; then
  echo "xcodebuild failed. Errors:" >&2
  grep -E "error:" build/xcodebuild.log >&2 || tail -n 100 build/xcodebuild.log >&2
  exit 1
fi

APP_PATH="build/DerivedData/Build/Products/Release-iphoneos/Manfath.app"
APPEX_PATH="$APP_PATH/PlugIns/ManfathTunnel.appex"

if [ ! -d "$APP_PATH" ]; then
  echo "error: built app not found at $APP_PATH" >&2
  find build/DerivedData -name "*.app" -maxdepth 6 >&2 || true
  exit 1
fi

if [ ! -d "$APPEX_PATH" ]; then
  echo "error: tunnel extension not embedded at $APPEX_PATH" >&2
  find "$APP_PATH" -maxdepth 3 >&2 || true
  exit 1
fi

# Fake-sign with entitlements: extension first, then the app.
ldid "-STunnel/ManfathTunnel.entitlements" "$APPEX_PATH/ManfathTunnel"
ldid "-SApp/Manfath.entitlements" "$APP_PATH/Manfath"

rm -rf build/Payload build/Manfath.ipa
mkdir -p build/Payload
cp -R "$APP_PATH" build/Payload/
(cd build && zip -qry Manfath.ipa Payload)

# Verify the IPA really contains the app and its tunnel extension.
echo "IPA contents (key entries):"
unzip -l build/Manfath.ipa | grep -E "Payload/Manfath\.app/(Manfath|Info\.plist)$|PlugIns/ManfathTunnel\.appex/(ManfathTunnel|Info\.plist)$" || {
  echo "error: IPA is missing the app or tunnel extension" >&2
  unzip -l build/Manfath.ipa >&2
  exit 1
}

echo "Built build/Manfath.ipa"
ls -lh build/Manfath.ipa
