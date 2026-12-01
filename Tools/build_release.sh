#!/bin/zsh
# MacThermal Monitor — compilação Release Universal, verificação e criação do DMG.
# Uso: Tools/build_release.sh
# Requisitos: Xcode 16+ (testado com Xcode 27.0). XcodeGen é opcional (só para regenerar o projeto).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VERSION="1.0.1"
APP_NAME="MacThermal Monitor"
DMG_NAME="MacThermal_Monitor_v${VERSION}_Universal.dmg"
DERIVED="$ROOT/build/DerivedData"
DIST="$ROOT/dist"
STAGE="$ROOT/build/dmg-stage"
RW_DMG="$ROOT/build/rw.dmg"

echo "==> 1. Projeto"
if command -v xcodegen >/dev/null; then xcodegen generate --quiet; fi

echo "==> 2. Compilação Release (arm64 + x86_64)"
xcodebuild -project MacThermalMonitor.xcodeproj -scheme MacThermalMonitor -configuration Release \
  -derivedDataPath "$DERIVED" -destination 'generic/platform=macOS' build | tail -1
APP="$DERIVED/Build/Products/Release/$APP_NAME.app"

echo "==> 3. Assinatura ad hoc com hardened runtime (sem certificado Developer ID)"
codesign --force --options runtime --timestamp=none --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

echo "==> 4. Verificação das arquiteturas"
ARCHS=$(lipo -archs "$APP/Contents/MacOS/$APP_NAME")
echo "   executável: $ARCHS"
[[ "$ARCHS" == *arm64* && "$ARCHS" == *x86_64* ]] || { echo "ERRO: não é Universal"; exit 1; }
find "$APP" -type f \( -perm +111 -o -name "*.dylib" \) | while read -r f; do
  a=$(lipo -archs "$f" 2>/dev/null || true)
  [[ -n "$a" ]] && echo "   $(basename "$f"): $a"
done

echo "==> 5. Preparação do DMG"
rm -rf "$STAGE" "$RW_DMG"; mkdir -p "$STAGE/.background" "$DIST"
ditto "$APP" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Aplicações"
swift "$ROOT/Tools/DMG/make_background.swift" "$STAGE/.background" "$VERSION" >/dev/null
# Fundo multi-resolução (TIFF com @1x e @2x)
tiffutil -cathidpicheck "$STAGE/.background/background.png" "$STAGE/.background/background@2x.png" \
  -out "$STAGE/.background/background.tiff" >/dev/null 2>&1
rm "$STAGE/.background/background.png" "$STAGE/.background/background@2x.png"

hdiutil create -quiet -srcfolder "$STAGE" -volname "$APP_NAME $VERSION" -fs HFS+ -format UDRW -ov "$RW_DMG"
MOUNT_DIR="/Volumes/$APP_NAME $VERSION"
[[ -d "$MOUNT_DIR" ]] && hdiutil detach -quiet "$MOUNT_DIR" || true
hdiutil attach -quiet -readwrite -noverify -noautoopen "$RW_DMG"
sleep 2

echo "==> 6. Disposição da janela do DMG (Finder)"
# Ícone do volume (copiado após montar: ficheiros ocultos na raiz podem ser ignorados por -srcfolder)
echo "   montado em: $MOUNT_DIR"
if osascript <<EOF
tell application "Finder"
  tell disk "$APP_NAME $VERSION"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 840, 548}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:background.tiff"
    set position of item "$APP_NAME.app" of container window to {170, 210}
    set position of item "Aplicações" of container window to {470, 210}
    update without registering applications
    delay 1
    close
  end tell
end tell
EOF
then echo "   disposição aplicada"; else echo "   AVISO: o Finder não aplicou a disposição (permissão de automação?). O DMG continua funcional."; fi
# Ícone do volume — aplicado DEPOIS do Finder (a disposição pelo Finder reescreve a raiz do volume).
cp "$ROOT/Resources/Icons/AppIcon.icns" "$MOUNT_DIR/.VolumeIcon.icns"
if xcrun -f SetFile >/dev/null 2>&1; then xcrun SetFile -c icnC "$MOUNT_DIR/.VolumeIcon.icns"; xcrun SetFile -a C "$MOUNT_DIR"; fi
sync
[[ -f "$MOUNT_DIR/.VolumeIcon.icns" ]] && echo "   ícone do volume: presente" || echo "   AVISO: ícone do volume em falta"
hdiutil detach -quiet "$MOUNT_DIR"

echo "==> 7. DMG comprimido, verificação e SHA-256"
rm -f "$DIST/$DMG_NAME"
hdiutil convert -quiet "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$DIST/$DMG_NAME"
rm -f "$RW_DMG"
hdiutil verify "$DIST/$DMG_NAME" 2>&1 | tail -1
ditto "$APP" "$DIST/$APP_NAME.app"
( cd "$DIST" && shasum -a 256 "$DMG_NAME" > "$DMG_NAME.sha256" && cat "$DMG_NAME.sha256" )
ls -lh "$DIST"
echo "==> Concluído. Distribuição local (assinatura ad hoc, NÃO notarizado)."
