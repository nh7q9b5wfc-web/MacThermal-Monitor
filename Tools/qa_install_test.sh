#!/bin/zsh
# Teste de instalação a partir do DMG: montagem, cópia para /Applications, primeira execução,
# encerramento, reabertura e preservação das preferências e do histórico persistente.
# Uso: Tools/qa_install_test.sh
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DMG="$ROOT/dist/MacThermal_Monitor_v1.0.1_Universal.dmg"
VOL="/Volumes/MacThermal Monitor 1.0.1"
APP="/Applications/MacThermal Monitor.app"
BID="pt.macthermalmonitor.app"
HIST="$HOME/Library/Application Support/MacThermal Monitor/history.plist"
pass=0; fail=0
ok(){ echo "  ✔ $1"; pass=$((pass+1)); }
ko(){ echo "  ✘ $1"; fail=$((fail+1)); }

echo "1. Integridade e montagem"
( cd "$ROOT/dist" && shasum -a 256 -c "$(basename "$DMG").sha256" >/dev/null ) && ok "SHA-256 confere" || ko "SHA-256"
hdiutil verify -quiet "$DMG" && ok "hdiutil verify" || ko "hdiutil verify"
hdiutil attach -quiet -nobrowse -noautoopen "$DMG" && [[ -d "$VOL/MacThermal Monitor.app" ]] && ok "DMG montado" || ko "montagem"
[[ -L "$VOL/Aplicações" ]] && ok "atalho para Aplicações" || ko "atalho"
[[ -f "$VOL/.background/background.tiff" ]] && ok "fundo gráfico" || ko "fundo"
[[ -f "$VOL/.VolumeIcon.icns" ]] && ok "ícone do volume" || ko "ícone do volume"

echo "2. Instalação em /Applications"
pkill -x "MacThermal Monitor"; sleep 1
rm -rf "$APP"
ditto "$VOL/MacThermal Monitor.app" "$APP" && ok "copiado para /Applications" || ko "cópia"
hdiutil detach -quiet "$VOL"
codesign --verify --deep --strict "$APP" && ok "assinatura válida após instalação" || ko "assinatura"
[[ "$(lipo -archs "$APP/Contents/MacOS/MacThermal Monitor")" == "x86_64 arm64" ]] && ok "Universal (x86_64 arm64)" || ko "arquiteturas"

echo "3. Primeira execução com preferências de teste"
defaults delete $BID MacThermalMonitor.Settings.v1 2>/dev/null
rm -f "$HIST"
JSON='{"refreshInterval":5,"persistentHistory":true,"openMainWindowAtLaunch":false,"temperatureUnit":"fahrenheit"}'
defaults write $BID MacThermalMonitor.Settings.v1 -data "$(printf '%s' "$JSON" | xxd -p | tr -d '\n')"
open "$APP"; sleep 8
PID=$(pgrep -x "MacThermal Monitor")
[[ -n "$PID" ]] && ok "em execução (PID $PID)" || ko "não arrancou"
[[ "$(ps -o comm= -p ${PID:-0})" == "$APP/Contents/MacOS/MacThermal Monitor" ]] && ok "executa a cópia de /Applications" || ko "caminho do executável"
sleep 20

echo "4. Encerramento"
osascript -e 'tell application id "pt.macthermalmonitor.app" to quit' 2>/dev/null; sleep 3
pgrep -x "MacThermal Monitor" >/dev/null && ko "não terminou" || ok "terminou corretamente"
[[ -f "$HIST" ]] && ok "histórico gravado ao terminar ($(stat -f%z "$HIST") bytes)" || ko "histórico não gravado"

echo "5. Reabertura e preservação"
open "$APP"; sleep 8
pgrep -x "MacThermal Monitor" >/dev/null && ok "reabriu" || ko "não reabriu"
SETTINGS=$(defaults export $BID - | python3 -I -c 'import plistlib,sys; print(plistlib.loads(sys.stdin.buffer.read())["MacThermalMonitor.Settings.v1"].decode())')
echo "$SETTINGS" | grep -q '"refreshInterval":5' && ok "frequência (5 s) preservada" || ko "frequência"
echo "$SETTINGS" | grep -q '"temperatureUnit":"fahrenheit"' && ok "unidade (°F) preservada" || ko "unidade"
echo "$SETTINGS" | grep -q '"persistentHistory":true' && ok "histórico persistente preservado" || ko "histórico persistente"

echo "Resultado: $pass passaram, $fail falharam"
