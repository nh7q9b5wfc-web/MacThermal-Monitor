# Estado atual — MacThermal Monitor

**Última atualização:** 01/12/2026 — versão 1.0.1 publicada
**Versão:** 1.0.1 — **versão candidata** (release candidate)

## Fases

| Fase | Estado | Commit |
|---|---|---|
| 0 — Auditoria do ambiente | ✅ Xcode 27.0, Swift 6.4, macOS 27.2.1, M4 Pro; só certificado «Apple Development» | `898a0be` |
| 1 — Prova de viabilidade | ✅ SMC (1728 chaves) e IOHID (70 serviços) lidos sem privilégios; CPU/GPU validadas com carga | `898a0be` |
| 2 — Fundação técnica | ✅ pacote MacThermalKit, motor, histórico, alertas, testes | `35f3a0b` |
| 3 — Interface | ✅ barra de menus, painel, janela, preferências, ícone | `cc5e5d7` |
| 4 — Funcionalidades complementares | ✅ histórico, gráficos, alertas, CSV, diagnóstico, arranque automático | `cc5e5d7` |
| 5 — Otimização | ✅ 0,34 % CPU / 34 MB na barra de menus; 0 fugas | `bc4f688` + `Fase 7` |
| 6 — Testes finais | ✅ 92 testes automáticos; funcionais, robustez e desempenho (TEST_REPORT) | Fase 7 |
| 7 — Distribuição | ✅ Universal Binary, assinatura ad hoc, DMG, SHA-256, instalação verificada · ⬜ notarização | Fase 7 |

## Entregáveis
- Projeto: `MacThermalMonitor.xcodeproj` (+ `project.yml`)
- App: `dist/MacThermal Monitor.app` (também instalada em `/Applications` durante os testes)
- DMG: `dist/MacThermal_Monitor_v1.0.1_Universal.dmg` + `.sha256`
- GitHub: https://github.com/nh7q9b5wfc-web/MacThermal-Monitor (Releases v1.0.0 e v1.0.1, pré-lançamento)

## 1.0.1 (01/12/2026)
Corrigida a temperatura da GPU a aparecer e desaparecer (GPU do M4 Pro desligada em repouso → valores-sentinela do SMC). Ver CHANGELOG.md e KNOWN_ISSUES.md (#15). Registo de diagnóstico: CLAUDE.md › Diagnóstico.

## Porque é «versão candidata»
1. Não notarizada (falta certificado Developer ID).
2. Testes físicos apenas no Mac mini M4 Pro / macOS 27.

## Próximos passos
Ver ROADMAP.md (1.0.x): notarização, testes noutros Mac, validação dos catálogos M1–M3/M5, menor custo da janela principal.

## Como retomar
Ler CLAUDE.md. Compilar com `Tools/build_release.sh`; testar com `xcodebuild test …` (BUILD_INSTRUCTIONS.md); traduções com `Tools/Localization/generate_strings.sh`.
