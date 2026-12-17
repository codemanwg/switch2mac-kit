#!/bin/bash
# Resign an unsigned nxnative IPA with a distribution certificate + provisioning
# profile, entirely on this Mac, then optionally install it over USB.
#
# The profile's App ID is explicit (not a wildcard), but iOS validates only the
# application-identifier entitlement against it; the app keeps its own bundle id,
# so several games signed with one certificate coexist (verified against AllSign).
#
# usage: ./resign.sh <in.ipa> <out.ipa|-> <cert.p12> <p12-password> <profile.mobileprovision> [device-udid]
#        out.ipa "-": skip repacking, sign and install only
#        device-udid: install straight to the phone when given
set -euo pipefail

SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

IPA="$1"; OUT="$2"; P12="$3"; PW="$4"; PROFILE="$5"; UDID="${6:-}"; APPNAME="${7:-}"

[ -f "$IPA" ]     || { echo "no such IPA: $IPA"; exit 1; }
[ -f "$P12" ]     || { echo "no such certificate: $P12"; exit 1; }
[ -f "$PROFILE" ] || { echo "no such profile: $PROFILE"; exit 1; }

# Large IPAs need as much free space as the IPA itself: honour TMPDIR so the work
# directory can live on another volume (mktemp would ignore TMPDIR with this template).
WORK=$(mktemp -d "${TMPDIR:-/tmp}/resign.XXXXXX")

need_kb=$(du -k "$IPA" | cut -f1)
avail_kb=$(df -k "$WORK" | awk 'NR==2 {print $4}')
if [ -n "$avail_kb" ] && [ "$avail_kb" -lt $((need_kb * 12 / 10)) ]; then
  echo "not enough free space to unpack $(basename "$IPA") there:" >&2
  echo "  need ~$((need_kb / 1024 / 1024)) GB, have $((avail_kb / 1024 / 1024)) GB in $WORK" >&2
  echo "  set TMPDIR to a roomier volume, e.g. TMPDIR=/Volumes/SSD/tmp $0 …" >&2
  exit 1
fi
KC="$WORK/sign.keychain-db"
trap 'security delete-keychain "$KC" 2>/dev/null || true; rm -rf "$WORK"' EXIT

# macOS's Security framework rejects PKCS12 files encrypted with AES-256/SHA256
# ("MAC verification failed"), so re-encode to the classic 3DES/SHA1 form first.
openssl pkcs12 -in "$P12" -passin "pass:$PW" -legacy -nodes -out "$WORK/bundle.pem" 2>/dev/null ||
  { echo "cannot open $P12 with that password"; exit 1; }
openssl pkcs12 -export -in "$WORK/bundle.pem" -passout "pass:tmp" -out "$WORK/fixed.p12" \
  -legacy -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg SHA1 2>/dev/null

# A throwaway keychain, so codesign never asks for the login password.
security create-keychain -p tmp "$KC"
security set-keychain-settings -lut 21600 "$KC"
security unlock-keychain -p tmp "$KC"
security import "$WORK/fixed.p12" -k "$KC" -P tmp -T /usr/bin/codesign -A >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k tmp "$KC" >/dev/null

TEAM=$(security cms -D -i "$PROFILE" | plutil -extract TeamIdentifier.0 raw -o - -)
APPID=$(security cms -D -i "$PROFILE" | plutil -extract Entitlements.application-identifier raw -o - -)
# 重装系统后可能只有旧的 WWDR 证书，缺 G3 中间证书 → 证书链不完整，codesign 会
# 报 errSecInternalComponent。缺身份时把随仓库带来的 G3 装进登录钥匙串。
if ! security find-identity -v -p codesigning "$KC" 2>/dev/null | grep -qE 'Apple Development|iPhone Distribution'; then
  if [ -f "$SELF/apple-wwdr-g3.cer" ]; then
    security import "$SELF/apple-wwdr-g3.cer" -k "$HOME/Library/Keychains/login.keychain-db" -T /usr/bin/codesign >/dev/null 2>&1 || true
  fi
fi
IDENTITY=$(security find-identity -v -p codesigning "$KC" | awk -F'"' '/Apple Development|iPhone Distribution/{print $2; exit}')
[ -n "$IDENTITY" ] || { echo "no signing identity in $P12"; exit 1; }
echo "team=$TEAM  profile app id=$APPID"
echo "identity=$IDENTITY"

security cms -D -i "$PROFILE" | plutil -extract Entitlements xml1 -o "$WORK/ent.plist" -

echo "unpacking $(du -h "$IPA" | cut -f1) …"
unzip -q "$IPA" -d "$WORK/app"
APP="$WORK/app/Payload/$(ls "$WORK/app/Payload" | head -1)"
[ -d "$APP" ] || { echo "no Payload/*.app in $IPA"; exit 1; }

rm -rf "$APP/_CodeSignature"
# Optional home-screen name (7th argument). The game's own name comes from its
# NACP and is usually English; this only changes what iOS shows under the icon.
if [ -n "$APPNAME" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $APPNAME" "$APP/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleName $APPNAME" "$APP/Info.plist" 2>/dev/null || true
  echo "app name -> $APPNAME"
fi
# The bundle identifier is left as built. iOS checks the application-identifier
# entitlement against the profile, not the bundle id: on-device signers do the
# same, and keeping each game's own id lets them coexist with one certificate.
cp "$PROFILE" "$APP/embedded.mobileprovision"

# nested code first (frameworks, dylibs, app extensions), then the bundle itself
find "$APP" -mindepth 1 -maxdepth 4 \( -name '*.framework' -o -name '*.dylib' -o -name '*.appex' \) 2>/dev/null |
  while read -r item; do
    codesign --force --sign "$IDENTITY" --keychain "$KC" --timestamp=none \
      --entitlements "$WORK/ent.plist" "$item" || exit 1
  done
codesign --force --sign "$IDENTITY" --keychain "$KC" --timestamp=none \
  --entitlements "$WORK/ent.plist" "$APP"

echo "verifying …"
codesign --verify --deep --strict "$APP" && echo "✅ signature valid"
echo "entitlements:"
codesign -d --entitlements - "$APP" 2>/dev/null | grep -E "increased-memory-limit|application-identifier" -A1 | head -6

if [ -n "$UDID" ]; then
  echo "installing to $UDID …"
  xcrun devicectl device install app --device "$UDID" "$APP"
fi

if [ "$OUT" != "-" ]; then
  echo "repacking -> $OUT"
  rm -f "$OUT"
  (cd "$WORK/app" && zip -qry "$OUT" Payload)
  echo "signed ipa: $OUT  ($(du -h "$OUT" | cut -f1))"
fi
echo done
