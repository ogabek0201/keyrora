#!/bin/bash
# Собирает Keyrora.app. Нужны только Command Line Tools.
#   ./build.sh            собрать в build/
#   ./build.sh install    собрать, поставить в /Applications и запустить
#   ./build.sh release    собрать и упаковать zip
# Для подписи Apple: SIGN_ID="Developer ID Application: …" ./build.sh release
set -euo pipefail
cd "$(dirname "$0")"
VERSION=1.5.2
KEYS="$PWD/.signing/keyrora.keychain-db"   # постоянный локальный ключ, см. Tools/make-signing-key.sh
APP=build/Keyrora.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macosx15.0 \
  -import-objc-header Sources/Private.h Sources/*.swift -o "$APP/Contents/MacOS/Keyrora"
ICONS=build/AppIcon.iconset
rm -rf "$ICONS" && mkdir -p "$ICONS"
for s in 16 32 128 256 512; do
  for k in 1 2; do
    px=$((s * k)); src=icon; [ "$px" -le 32 ] && src=icon-small
    name="icon_${s}x${s}"; [ "$k" = 2 ] && name="$name@2x"
    sips -s format png -z "$px" "$px" "Resources/Icon/$src.png" --out "$ICONS/$name.png" >/dev/null
  done
done
iconutil -c icns "$ICONS" -o build/AppIcon.icns
cp build/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/Sounds "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.ogabek0201.keyrora</string>
  <key>CFBundleName</key><string>Keyrora</string>
  <key>CFBundleExecutable</key><string>Keyrora</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>ru</string></array>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAudioCaptureUsageDescription</key><string>Keyrora reads the sound playing on your Mac to move lights to the beat. Nothing is recorded.</string>
  <key>CFBundleURLTypes</key><array><dict>
    <key>CFBundleURLName</key><string>Keyrora signals</string>
    <key>CFBundleURLSchemes</key><array><string>keyrora</string></array>
  </dict></array>
</dict></plist>
P
mkdir -p "$APP/Contents/Resources/ru.lproj" "$APP/Contents/Resources/en.lproj"
echo '"NSAudioCaptureUsageDescription" = "Keyrora слушает звук, который играет на маке, чтобы светиться в такт. Ничего не записывается.";' \
  > "$APP/Contents/Resources/ru.lproj/InfoPlist.strings"
echo '"CFBundleName" = "Keyrora";' > "$APP/Contents/Resources/en.lproj/InfoPlist.strings"
if [ -n "${SIGN_ID:-}" ]; then codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
elif [ -f "$KEYS" ]; then
  security unlock-keychain -p "$(cat .signing/password)" "$KEYS"
  codesign --force --keychain "$KEYS" --sign "$(cat .signing/sha1)" "$APP"
else codesign --force --sign - "$APP"; fi
echo "Готово: $PWD/$APP"

case "${1:-}" in
  install)
    pkill -TERM -x Keyrora || true
    sleep 1
    rm -rf /Applications/Keyrora.app
    # Перемещаем, а не копируем: две копии с одним ID путают keyrora:// ссылки.
    mv "$APP" /Applications/Keyrora.app
    # Без ключа подпись меняется с каждой сборкой, и старое разрешение уже не действует.
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Keyrora.app
    [ -n "${SIGN_ID:-}" ] || [ -f "$KEYS" ] || tccutil reset ListenEvent io.github.ogabek0201.keyrora >/dev/null || true
    open /Applications/Keyrora.app
    echo "Установлено: /Applications/Keyrora.app" ;;
  release)
    ditto -c -k --keepParent "$APP" "build/Keyrora-$VERSION.zip"
    rm -rf "$APP"   # вторая копия с тем же ID путает keyrora:// ссылки
    (cd build && shasum -a 256 "Keyrora-$VERSION.zip" | tee "Keyrora-$VERSION.zip.sha256") ;;
esac
