#!/usr/bin/env bash
# Build EchoMinutes on macOS (Xcode 16+).
#
# Usage:
#   bash scripts/build_ipa.sh unsigned
#       Build an unsigned IPA (no Apple account needed) for Sideloadly / AltStore.
#       Output: build/ipa/EchoMinutes-unsigned.ipa
#
#   bash scripts/build_ipa.sh export <development|ad-hoc|app-store-connect> <TEAM_ID>
#       Archive + export a signed IPA using Automatic signing.
#       Requires a paid Apple Developer team and an Xcode account signed in on this Mac.
#       For a free Personal Team, use Xcode's Run button on a connected iPhone instead.
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

MODE="${1:-unsigned}"
BUILD_DIR="$ROOT/build"
DERIVED="$BUILD_DIR/DerivedData"
OUT_DIR="$BUILD_DIR/ipa"
SCHEME="EchoMinutes"
PROJECT="EchoMinutes.xcodeproj"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "xcodebuild not found. Please run this script on macOS with Xcode 16 or newer." >&2
  exit 1
fi

mkdir -p "$OUT_DIR"

if [[ ! -f "Config/Secrets.xcconfig" ]]; then
  cp "Config/Secrets.example.xcconfig" "Config/Secrets.xcconfig"
  echo "Created Config/Secrets.xcconfig from example (Spark API Key can be filled in the app settings)."
fi

if [[ "$MODE" == "unsigned" ]]; then
  echo "==> Building unsigned Release app for iphoneos..."
  xcodebuild \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -sdk iphoneos \
    -derivedDataPath "$DERIVED" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    build

  APP_PATH="$DERIVED/Build/Products/Release-iphoneos/EchoMinutes.app"
  if [[ ! -d "$APP_PATH" ]]; then
    echo "Build finished but app bundle was not found at: $APP_PATH" >&2
    exit 1
  fi

  STAGING="$BUILD_DIR/unsigned-payload"
  rm -rf "$STAGING"
  mkdir -p "$STAGING/Payload"
  cp -R "$APP_PATH" "$STAGING/Payload/"

  IPA_PATH="$OUT_DIR/EchoMinutes-unsigned.ipa"
  rm -f "$IPA_PATH"
  (cd "$STAGING" && zip -qry "$IPA_PATH" Payload)

  echo "==> Unsigned IPA created: $IPA_PATH"
  if [[ -d "$APP_PATH/PlugIns/EchoMinutesWidgets.appex" ]]; then
    echo "==> Widget extension (Live Activities / Dynamic Island) embedded: yes"
  else
    echo "==> Widget extension embedded: no"
  fi
  exit 0
fi

if [[ "$MODE" == "export" ]]; then
  METHOD="${2:-development}"
  TEAM_ID="${3:-${DEVELOPMENT_TEAM:-}}"
  if [[ -z "$TEAM_ID" ]]; then
    echo "Usage: bash scripts/build_ipa.sh export <development|ad-hoc|app-store-connect> <TEAM_ID>" >&2
    exit 1
  fi
  case "$METHOD" in
    development|ad-hoc|app-store-connect) ;;
    *)
      echo "Unsupported export method: $METHOD" >&2
      echo "Use one of: development, ad-hoc, app-store-connect" >&2
      exit 1
      ;;
  esac

  echo "==> Archiving signed Release build (team: $TEAM_ID)..."
  ARCHIVE="$BUILD_DIR/EchoMinutes.xcarchive"
  rm -rf "$ARCHIVE"
  xcodebuild \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -sdk iphoneos \
    -derivedDataPath "$DERIVED" \
    DEVELOPMENT_TEAM="$TEAM_ID" \
    CODE_SIGN_STYLE=Automatic \
    -allowProvisioningUpdates \
    archive \
    -archivePath "$ARCHIVE"

  EXPORT_PLIST="$BUILD_DIR/ExportOptions.plist"
  cat > "$EXPORT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>${METHOD}</string>
	<key>teamID</key>
	<string>${TEAM_ID}</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>stripSwiftSymbols</key>
	<true/>
	<key>compileBitcode</key>
	<false/>
	<key>destination</key>
	<string>export</string>
</dict>
</plist>
PLIST

  echo "==> Exporting IPA (method: $METHOD)..."
  xcodebuild \
    -exportArchive \
    -archivePath "$ARCHIVE" \
    -exportPath "$OUT_DIR" \
    -exportOptionsPlist "$EXPORT_PLIST" \
    -allowProvisioningUpdates

  echo "==> Exported IPA(s):"
  ls -lh "$OUT_DIR"
  echo "For TestFlight / App Store, upload the app-store-connect IPA with Transporter or Xcode Organizer."
  exit 0
fi

echo "Usage:" >&2
echo "  bash scripts/build_ipa.sh unsigned" >&2
echo "  bash scripts/build_ipa.sh export <development|ad-hoc|app-store-connect> <TEAM_ID>" >&2
exit 1
