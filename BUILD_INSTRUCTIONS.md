# Instruções de compilação — MacThermal Monitor 1.0.0

## Requisitos

| Ferramenta | Versão usada | Mínimo |
|---|---|---|
| macOS | 27.2.1 (26B131) | 14 (para o Xcode atual) |
| Xcode | 27.0 (27A266a) | 16 (Swift 6) |
| Swift | 6.4 | 6.0 |
| XcodeGen | 2.46.0 | opcional (só para regenerar o projeto) |

Nenhuma dependência externa é descarregada durante a compilação.

## Compilação completa (Release Universal + DMG)

```bash
Tools/build_release.sh
```

O script: regenera o projeto (se o XcodeGen existir) → compila em Release para `arm64 x86_64` → reassina *ad hoc* com hardened runtime → verifica a assinatura e as arquiteturas (`lipo`) → cria o DMG (fundo, atalho para Aplicações, disposição pelo Finder, ícone do volume) → comprime (UDZO) → verifica (`hdiutil verify`) → calcula o SHA-256.

Resultado em `dist/`:
- `MacThermal Monitor.app`
- `MacThermal_Monitor_v1.0.0_Universal.dmg`
- `MacThermal_Monitor_v1.0.0_Universal.dmg.sha256`

> O passo de disposição usa AppleScript com o Finder; na primeira execução o macOS pode pedir autorização de automação. Se for recusada, o DMG continua funcional, apenas sem a disposição dos ícones.

## Desenvolvimento

```bash
open MacThermalMonitor.xcodeproj           # Xcode; esquema "MacThermalMonitor"
xcodegen generate                          # após alterar project.yml ou acrescentar ficheiros
```

Compilação de depuração pela linha de comandos:

```bash
xcodebuild -project MacThermalMonitor.xcodeproj -scheme MacThermalMonitor -configuration Debug -derivedDataPath build/DerivedData build
```

## Testes

```bash
cd Packages/MacThermalKit && swift test                       # 72 testes Swift Testing + 2 XCTest
xcodebuild test -project MacThermalMonitor.xcodeproj -scheme MacThermalMonitor -destination 'platform=macOS' -derivedDataPath build/DerivedData   # inclui os 15 testes da app
```

Os testes de integração com o hardware real (`LiveIntegrationTests`) adaptam-se ao Mac onde correm; as expectativas específicas do M4 Pro só se aplicam a esse chip.

## Ferramenta de diagnóstico

```bash
cd Packages/MacThermalKit
swift run -c release mtsensors            # sensores e leituras atuais
swift run -c release mtsensors --all      # inclui chaves não identificadas
```

## Traduções

As cadeias da app estão em `App/Localization/<língua>.lproj/Localizable.strings`. Para verificar a cobertura após alterar a interface:

```bash
xcodebuild -exportLocalizations -project MacThermalMonitor.xcodeproj -scheme MacThermalMonitor -localizationPath /tmp/loc -exportLanguage pt-PT -derivedDataPath build/DerivedData
```

O dicionário de traduções pt-PT está em `Tools/Localization/pt_PT_app.py`.

## Ícones

```bash
swift Tools/IconGenerator/make_icons.swift <pasta>   # icon_1024.png, menubar_18.png, menubar_36.png
```

## Assinatura com Developer ID e notarização (quando houver certificado)

Não executado nesta versão (sem certificado Developer ID). Procedimento oficial:

```bash
codesign --force --options runtime --timestamp --sign "Developer ID Application: <Nome> (<TEAMID>)" "dist/MacThermal Monitor.app"
ditto -c -k --keepParent "dist/MacThermal Monitor.app" app.zip
xcrun notarytool submit app.zip --keychain-profile <perfil> --wait
xcrun stapler staple "dist/MacThermal Monitor.app"
# recriar o DMG, assiná-lo, notarizá-lo e agrafar o DMG da mesma forma
```
