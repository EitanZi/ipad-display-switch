#!/bin/zsh
# Build, bundle, sign with the local Apple Development identity, install to ~/Applications.
set -euo pipefail
cd "${0:A:h}/.."

NAME="iPad Display Switch"
EXE=IPadDisplaySwitch
APP="build/$NAME.app"
DEST="$HOME/Applications/$NAME.app"
IDENTITY="${SIGN_IDENTITY:-Apple Development}"

swift build -c release
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"  # regenerate: swift scripts/make-icon.swift X.iconset && iconutil -c icns X.iconset -o Resources/AppIcon.icns
cp ".build/release/$EXE" "$APP/Contents/MacOS/$EXE"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.eitanzi.ipad-display-switch</string>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleExecutable</key><string>$EXE</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleIconFile</key><string>AppIcon</string>
</dict></plist>
PLIST
# A stable signing identity keeps the login item valid across rebuilds.
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"

pkill -x "$EXE" 2>/dev/null && sleep 1 || true
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$APP" "$DEST"
echo "Installed: $DEST"
[[ "${1:-}" == "--no-launch" ]] || open "$DEST"
