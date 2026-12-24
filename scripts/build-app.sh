#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "scripts/build-app.sh assembles a macOS .app bundle and must run on macOS."
  exit 1
fi

swift build -c release --product AITokenBar

bin_dir="$(swift build -c release --show-bin-path)"
app_dir="$root/dist/AITokenBar.app"
contents="$app_dir/Contents"
macos_dir="$contents/MacOS"

rm -rf "$app_dir"
mkdir -p "$macos_dir"

cp "$bin_dir/AITokenBar" "$macos_dir/AITokenBar"
chmod +x "$macos_dir/AITokenBar"

cat > "$contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>AITokenBar</string>
  <key>CFBundleIdentifier</key>
  <string>app.aitokenbar.AITokenBar</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>AITokenBar</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

echo "Built $app_dir"
