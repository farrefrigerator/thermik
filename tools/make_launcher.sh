#!/bin/zsh
# Erzeugt build/Thermik.app: ein schlankes Mac-Programm, das das Projekt mit dem
# installierten Godot startet (ohne Export-Templates). Doppelklick genügt.
set -e
cd "$(dirname "$0")/.."
PROJ="$(pwd)"
GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
APP="build/Thermik.app"

if [[ ! -x "$GODOT" ]]; then
  echo "Godot nicht gefunden unter $GODOT (brew install --cask godot)"; exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cat > "$APP/Contents/MacOS/thermik" <<EOS
#!/bin/zsh
exec "$GODOT" --path "$PROJ"
EOS
chmod +x "$APP/Contents/MacOS/thermik"

cat > "$APP/Contents/Info.plist" <<EOS
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Thermik</string>
  <key>CFBundleDisplayName</key><string>Thermik</string>
  <key>CFBundleIdentifier</key><string>de.privat.thermik.launcher</string>
  <key>CFBundleExecutable</key><string>thermik</string>
  <key>CFBundleIconFile</key><string>thermik</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOS

# Symbol aus icon.svg (ImageMagick + iconutil), falls vorhanden
if command -v magick >/dev/null; then
  ICONSET="$(mktemp -d)/thermik.iconset"
  mkdir -p "$ICONSET"
  for s in 16 32 64 128 256 512; do
    magick -background none -density 600 icon.svg -resize ${s}x${s} "$ICONSET/icon_${s}x${s}.png"
    magick -background none -density 600 icon.svg -resize $((s*2))x$((s*2)) "$ICONSET/icon_${s}x${s}@2x.png"
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/thermik.icns" || true
fi

echo "Fertig: $PROJ/$APP"
