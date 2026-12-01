#!/bin/bash
# Build SnowComet and assemble a runnable SnowComet.app in ./build/
set -euo pipefail
cd "$(dirname "$0")/.."

echo "❄️  Building SnowComet (release, arm64)…"
swift build -c release --arch arm64

APP_DIR="build/SnowComet.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp ".build/release/SnowComet" "$APP_DIR/Contents/MacOS/SnowComet"
chmod +x "$APP_DIR/Contents/MacOS/SnowComet"

cat > "$APP_DIR/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>SnowComet</string>
    <key>CFBundleIdentifier</key>
    <string>com.silvermist.snowcomet</string>
    <key>CFBundleName</key>
    <string>SnowComet</string>
    <key>CFBundleDisplayName</key>
    <string>SnowComet</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo ""
echo "✅ Built: $APP_DIR"
echo ""
echo "   Run it now:      open \"$APP_DIR\""
echo "   Install it:      cp -R \"$APP_DIR\" /Applications/"
echo "   (Then toggle 'Launch at Login' from the ❄️ menu bar icon)"
