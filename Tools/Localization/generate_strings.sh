#!/bin/zsh
# Extrai as cadeias da app (xcodebuild -exportLocalizations) e gera os Localizable.strings
# pt-PT (a partir de pt_PT_app.py) e en. Falha se faltar alguma tradução.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
TMP=$(mktemp -d)
xcodebuild -exportLocalizations -project MacThermalMonitor.xcodeproj -scheme MacThermalMonitor \
  -localizationPath "$TMP" -exportLanguage pt-PT -derivedDataPath build/DerivedData >/dev/null
python3 - "$TMP" <<'PY'
import sys, glob, re, xml.etree.ElementTree as ET
sys.path.insert(0, "Tools/Localization")
from pt_PT_app import T
ns = {'x': 'urn:oasis:names:tc:xliff:document:1.2'}
keys = set()
for f in glob.glob(f"{sys.argv[1]}/**/*.xliff", recursive=True):
    for file in ET.parse(f).getroot().findall('x:file', ns):
        if 'Localizable' in file.get('original'):
            keys |= {u.get('id') for u in file.findall('.//x:trans-unit', ns)}
keys = sorted(keys)
missing = [k for k in keys if k not in T]
if missing:
    print("Traduções em falta:", *missing, sep="\n  "); sys.exit(1)
spec = lambda s: sorted(re.findall(r'%(?:\d+\$)?(@|lld|d|f)', s))
bad = [k for k in keys if spec(k) != spec(T[k])]
if bad:
    print("Formatos incompatíveis:", bad); sys.exit(1)
esc = lambda s: s.replace('\\', '\\\\').replace('"', '\\"')
with open("App/Localization/pt-PT.lproj/Localizable.strings", "w") as f:
    f.write("/* MacThermal Monitor — Português (Portugal). Gerado por Tools/Localization/generate_strings.sh */\n")
    for k in keys: f.write(f'"{esc(k)}" = "{esc(T[k])}";\n')
with open("App/Localization/en.lproj/Localizable.strings", "w") as f:
    f.write("/* MacThermal Monitor — English (as chaves são o texto inglês) */\n")
    for k in keys: f.write(f'"{esc(k)}" = "{esc(k)}";\n')
print(f"{len(keys)} cadeias geradas")
PY
rm -rf "$TMP"
