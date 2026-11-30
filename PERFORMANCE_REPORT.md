# Relatório de desempenho — MacThermal Monitor 1.0.0

**Hardware:** Mac mini M4 Pro (Mac16,11), 24 GB · **macOS:** 27.2.1 · **Build:** Release Universal, instalada em /Applications · **Intervalo:** 2 s (predefinição)

Método: CPU = Δ(tempo de CPU do processo, `ps -o cputime`) ÷ Δ(tempo real); memória = `footprint` (*phys_footprint*); fugas = `leaks <pid>`. Dados brutos em `Docs/Measurements/`.

## Objetivos e resultados

| Objetivo (§18) | Meta | Medido | Estado |
|---|---|---|---|
| CPU média, só barra de menus | < 1 % | **0,343 %** (3 min, build final) · **0,478 %** (30 min, build anterior) | ✅ |
| Memória, só barra de menus | < 100 MB | **34 MB** (arranque sem janela) · 74–80 MB após ter aberto a janela | ✅ |
| Fugas de memória | 0 | **0 leaks** (após 30 min e na build final) | ✅ |
| Crescimento indefinido | nenhum | Memória estável 74→75 MB em 30 min; histórico em buffers fixos (teste automático) | ✅ |
| Bloqueio da interface | nenhum | Recolha fora da thread principal (actor); escrita do histórico fora da thread principal | ✅ |
| Processos redundantes | nenhum | Um único processo e um único recolhedor | ✅ |
| Frequência real | = configurada | 1 s → 1,005–1,023 s · 2 s → 2,003–2,030 s | ✅ |
| Janela principal aberta | (sem meta) | 2,3 % CPU · 82 MB | Informativo |

## Execução prolongada (30 min, barra de menus)

| Minuto | Tempo de CPU acumulado (s) | Memória (MB) |
|---|---|---|
| 0 | 4,03 | 79 |
| 1 | 4,31 | 80 |
| 28 | 12,00 | 74 |
| 30 | 12,63 | 75 |

CPU média: **0,478 %**. Memória mín./máx.: 74/80 MB. Fugas: 0. (Série completa: `longrun_30min_release_menubar.csv`.)

## Custo por recolha (Release, isolado)

| Fonte | Sensores | Duração | CPU da thread |
|---|---|---|---|
| SMC | 21 | ≈4,2 ms | ≈0,34 ms |
| IOHID | 64 | ≈89 ms (espera pelo firmware) | ≈5 ms |
| Ventoinhas (SMC) | 1 | ≈1,3 ms | — |
| **Recolha média** (IOHID a cada 10 s, intervalo 2 s) | 85 + 1 ventoinha | ≈22 ms | **≈1,55 ms** |

## Otimizações aplicadas (com medição antes/depois)

| Problema | Antes | Depois | Alteração |
|---|---|---|---|
| Ciclo de redesenho da barra de menus (KVO de `effectiveAppearance`) | **95 %** CPU | 0,6 % (debug) | Remoção da observação KVO; redesenho por notificação de tema e só quando o conteúdo muda |
| Leitura IOHID em cada ciclo | 104 ms/recolha (~5 % CPU a 2 s) | 1,55 ms CPU/recolha | IOHID lido no máximo a cada 10 s |
| Período real maior do que o pedido | 2,158 s | 2,003 s | Agendamento por prazo absoluto (`ContinuousClock`) |
| Memória com a janela aberta | 183 MB | 82 MB | Mini-gráficos recalculados no máximo a cada 10 s (vistas `Equatable`) |
| Vistas ocultas | — | — | O SwiftUI do painel e das janelas é libertado ao fechar |
| Temporizadores | — | — | Tolerância de 10 % (coalescência) no recolhedor; 60 s no temporizador de gravação |

## Eficiência energética
- Recolha suspensa durante o repouso do Mac e retomada ao despertar.
- Redução opcional da frequência com bateria (predefinição: ativada, 5 s).
- Sem atividade de rede, de disco periódica (exceto a gravação opcional do histórico a cada 5 min) ou de GPU com as janelas fechadas.
- **Não medido:** «Impacto energético» do Monitor de Atividade / `powermetrics` (requer privilégios de administrador). Com 0,34 % de CPU e sem GPU ativa, espera-se um impacto muito baixo, mas não foi medido diretamente.

## Armazenamento
- Preferências: < 2 KB.
- Histórico persistente (opcional): ≈8 KB após 30 s; limite teórico ≈ 9 MB para 100 sensores em 24 h (buffers fixos).
- App: 7,9 MB; DMG: ≈3 MB.

## Limitações das medições
- Instruments não foi usado (sessão sem interface para o Instruments); usaram-se `ps`, `footprint`, `leaks`, `sample` e medições internas.
- Medições num único computador (M4 Pro). Em Mac Intel o custo do SMC pode ser diferente.
