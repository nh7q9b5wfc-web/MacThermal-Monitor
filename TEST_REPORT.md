# Relatório de testes — MacThermal Monitor 1.0.0

**Data:** 30/11/2026 · **Hardware:** Mac mini M4 Pro (Mac16,11), 24 GB · **macOS:** 27.2.1 (26B131) · **Xcode:** 27.0 · **Swift:** 6.4

## 1. Testes automatizados — 92 testes, 0 falhas

| Alvo | Ferramenta | Testes | Resultado |
|---|---|---|---|
| MTCoreTests | Swift Testing | 11 (+ casos parametrizados) | ✅ |
| MTHardwareTests | Swift Testing | 13 | ✅ |
| MTMonitoringTests | Swift Testing | 29 (inclui integração com hardware real e frequência real) | ✅ |
| MTHistoryTests | Swift Testing + XCTest | 15 + 2 | ✅ |
| MTAlertsTests | Swift Testing | 7 | ✅ |
| MacThermalMonitorTests (app) | XCTest | 15 | ✅ |
| **Total** | | **92** | **✅ TEST SUCCEEDED** |

Registo: `Docs/Measurements/xcodebuild-test-final-summary.txt`. Nenhum teste foi desativado ou ignorado.

## 2. Testes funcionais

| Teste | Resultado | Evidência |
|---|---|---|
| Deteção do computador | ✅ «Mac mini (2024)», Mac16,11 | Informação do sistema; teste automático |
| Deteção do processador | ✅ Apple M4 Pro, 8 P + 4 E, 24 GB | idem |
| Deteção de sensores | ✅ 21 SMC + 64 IOHID + 1 ventoinha; 3 rejeitados/excluídos | `m4pro_sensors_arm64.txt` |
| Leitura das temperaturas | ✅ valores reais, validados com carga de CPU/GPU | Fase 1 |
| Leitura das ventoinhas | ✅ ≈1000 RPM (mín. 1000, máx. 4900, modo automático) | Ventoinhas |
| Atualização em tempo real | ✅ 2,003 s medidos para 2 s | teste automático |
| Personalização da barra de menus | ✅ indicadores, ordem, estilos, cores, decimais, ícones; pré-visualização | capturas |
| Painel de acesso rápido | ✅ | captura |
| Gráficos / histórico | ✅ comparação de sensores, mín/méd/máx, legenda, lacunas, histórico restaurado | capturas; testes |
| Alertas | ✅ limite 30 °C → aviso na janela, valor a vermelho após a duração mínima | captura |
| Notificações do macOS | 🟡 código e pedido de autorização implementados; **entrega da notificação não verificada visualmente** | — |
| Exportação CSV | ✅ formato verificado por teste (escape, UTC/local, °F, RPM) | teste |
| Preferências e persistência | ✅ preservadas após encerrar e reabrir | `install_test.txt` |
| Arranque automático (SMAppService) | ✅ ativar → «Ativado»; desativar → «Não registado» (estado original reposto) | captura |
| Encerramento e reinício | ✅ histórico gravado ao terminar e restaurado | `install_test.txt` |
| Instalação via DMG | ✅ 17/17 verificações | `install_test.txt` |
| Idioma inglês / pt-PT | ✅ ambos verificados visualmente; 274 cadeias, 0 em falta | capturas; testes |
| Modo escuro (aparência da app) | ✅ | captura |

## 3. Testes de robustez

| Cenário | Resultado | Como |
|---|---|---|
| Sensores inexistentes | ✅ | catálogo com chaves ausentes (M4 Pro não tem `Tp0V`, `Te09`, `Te0H`, `Tm2p`) |
| Leituras inválidas | ✅ | −9201 °C rejeitado; 0–2,3 °C e 40,0 °C sentinela → «Inativo»; teste automático |
| Sensores que deixam de responder | ✅ (simulado) | desatualizado → falha de comunicação |
| Falha de acesso ao hardware | ✅ (simulado) | SMC inacessível; recuperação após perda de ligação |
| Computadores sem ventoinhas | ✅ (simulado) | `FNum = 0` |
| Múltiplas ventoinhas | ✅ (simulado) | 2 ventoinhas, uma parada |
| Falhas de armazenamento | ✅ | ficheiro corrompido, local sem permissão de escrita |
| Alteração da frequência | ✅ | 1 s e 2 s medidos; 5 s via preferências |
| Execução prolongada | ✅ | 30 min, memória estável, 0 fugas |
| Repouso e despertar | ⬜ **não executado fisicamente** (exigiria suspender o Mac do utilizador). Código: pausa em `willSleep`, recolha imediata e retoma em `didWake`, lacuna no histórico (testada) |
| Alteração do modo claro/escuro do sistema | 🟡 aparência da app testada; a alteração do tema do sistema não foi feita (alteraria uma definição do utilizador). Redesenho por `AppleInterfaceThemeChangedNotification` |
| Mudança de configuração dos monitores | ⬜ não executado (sem segundo monitor a ligar/desligar); redesenho em `didChangeScreenParameters` |
| Reinício do macOS | ⬜ não autorizado / não executado |
| Fatia x86_64 | 🟡 executada sob Rosetta 2: lê SMC e ventoinha (`rosetta_x86_64_mtsensors.txt`) — **não equivale a um Mac Intel** |

## 4. Validação das leituras

| Comparação | Resultado |
|---|---|
| CPU sob carga (12 × `yes`) | chaves P +6 a +19 °C; E +5 °C |
| GPU sob carga (kernel Metal) | 8 chaves GPU +18 a +21 °C |
| SSD: SMC `TH0x` vs. IOHID `NAND CH0 temp` | diferença ≈ 0,3–0,6 °C (fontes independentes coerentes) |
| SoC: IOHID PMU die vs. CPU/GPU SMC | coerentes (≈35–42 °C em repouso/carga ligeira) |
| Estado térmico do macOS | «Normal» em todos os testes, coerente com temperaturas < 70 °C |
| Aplicações de terceiros | **Não comparado**: nenhuma aplicação de monitorização (Stats, iStat Menus, etc.) está instalada e não foi instalada nenhuma (regra: sem dependências desnecessárias). `powermetrics` requer sudo. |

## 5. Interface — problemas encontrados e corrigidos durante os testes
Ver KNOWN_ISSUES.md («Problemas corrigidos»).

## 6. Conclusão
Todos os critérios funcionais cumpridos no Mac mini M4 Pro. Pendentes: notarização, testes físicos noutros Mac/versões do macOS, repouso/despertar físico e verificação visual da entrega de notificações.
