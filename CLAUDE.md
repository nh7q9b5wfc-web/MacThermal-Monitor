# CLAUDE.md — contexto para sessões futuras

## Projeto
MacThermal Monitor 1.0.0 — app nativa macOS (AppKit + SwiftUI) de monitorização térmica **só de leitura**. Idioma principal pt-PT (também em toda a documentação e comentários), secundário inglês. Estado atual: ver `CURRENT_STATE.md`.

## Regras invioláveis
- **Nunca escrever no SMC** nem alterar ventoinhas, limites térmicos, energia ou definições de hardware. `SMCConnection` só usa os seletores 5, 8 e 9.
- **Nunca apresentar valores simulados como reais.** Dados simulados só nos testes (`MockSMC`, `MockHID`).
- Não identificar um sensor sem fundamento: chaves novas entram como `inferred`/`unidentified` até serem validadas (ver `SENSOR_DATABASE.md`).
- Não desativar SIP/Gatekeeper; não pedir privilégios de administrador; não usar rede.
- Não declarar testes em hardware que não foi efetivamente testado (`COMPATIBILITY.md`).
- Não publicar nem enviar código para repositórios externos sem autorização. Commits locais por fase.

## Ambiente verificado
Xcode 27.0 (27A266a), Swift 6.4, macOS 27.2.1, Mac mini M4 Pro (Mac16,11), XcodeGen 2.46.0 (opcional). Certificado disponível: apenas «Apple Development» (sem Developer ID → sem notarização).

## Comandos
```bash
xcodegen generate                                   # após alterar project.yml/ficheiros
cd Packages/MacThermalKit && swift test             # testes do pacote
xcodebuild test -project MacThermalMonitor.xcodeproj -scheme MacThermalMonitor -destination 'platform=macOS' -derivedDataPath build/DerivedData
Tools/build_release.sh                              # Release Universal + DMG + SHA-256 em dist/
swift run -c release --package-path Packages/MacThermalKit mtsensors [--all]
```
QA visual: lançar a app com `--qa-show-popover` ou `--qa-show-settings <general|sensors|menuBar|alerts|history|advanced>`.

## Mapa do código
- `Packages/MacThermalKit/Sources/MTHardware/PrivateAPI/` — SMC e IOHID (interfaces não documentadas, isoladas).
- `.../MTMonitoring/Catalog/SensorCatalog.swift` — catálogo por geração (M1–M5, Intel).
- `.../MTMonitoring/Engine/` — `MonitoringEngine` (validação, agregados, duplicados, recuperação) e `SensorSampler` (actor, agendamento por prazo).
- `.../MTHistory/` — buffers circulares, persistência, CSV.
- `App/MenuBar/` — `StatusItemController`, `MenuBarRenderer` (imagem própria; NÃO observar `effectiveAppearance` por KVO → ciclo de 95 % CPU), `PopoverView`.
- `App/Localization/` — `.strings` gerados a partir de `Tools/Localization/pt_PT_app.py`; após alterar textos, exportar com `xcodebuild -exportLocalizations` e completar o dicionário.

## Descobertas importantes (M4 Pro)
- Núcleos P (`Tp…`) em repouso devolvem 40,0 °C exato ou 0–2,3 °C → tratados como «Inativo».
- IOHID custa ~1,5 ms por serviço (64 serviços ≈ 90 ms) → lido no máximo a cada 10 s.
- `PMU tdev2` devolve −9201 → rejeitado; `PMU tcal` é calibração → excluído.
- Sem serviços `MTR` (pACC/GPU/SOC/ANE) no M4 Pro.
- GPU em repouso (power-gating): todas as chaves `Tg…` devolvem ao mesmo tempo 0,0 / −4,0 / 2,4 °C → «Inativo»; os agregados mantêm a última leitura real 60 s (`aggregateHoldWindow`) e os gráficos ligam interrupções ≤ 60 s (`HistorySeriesProcessing.bridgeableGap`).

## Diagnóstico
```bash
/usr/bin/log show --last 1h --style compact --info --predicate 'subsystem == "pt.macthermalmonitor"'   # usar /usr/bin/log: `log` é builtin do zsh
swift run -c release --package-path Packages/MacThermalKit mtsensors --watch 90 --category gpu
```

## Documentação a manter
README, MASTER_SPEC, ARCHITECTURE, ROADMAP, CURRENT_STATE (atualizar no fim de cada fase), SENSOR_DATABASE, COMPATIBILITY, SECURITY, BUILD_INSTRUCTIONS, INSTALLATION, USER_GUIDE (incluído na app), TEST_PLAN, TEST_REPORT, PERFORMANCE_REPORT, CHANGELOG, THIRD_PARTY_NOTICES, KNOWN_ISSUES, RELEASE_NOTES.
