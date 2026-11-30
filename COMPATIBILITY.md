# Compatibilidade — MacThermal Monitor 1.0.0

## Versões do macOS

| Versão | Estado | Notas |
|---|---|---|
| macOS 13 Ventura | **Compilação** (alvo mínimo `minos 13.0` em ambas as arquiteturas) | Não testada fisicamente. APIs usadas disponíveis no 13: MenuBarExtra não usado; Swift Charts, SMAppService, NavigationSplitView, `Task.sleep(for:tolerance:)`. APIs mais recentes protegidas por `#available` (`onChange` de 2 parâmetros, `glassEffect`). |
| macOS 14 Sonoma | Compilação | Não testada fisicamente. |
| macOS 15 Sequoia | Compilação | Não testada fisicamente. |
| macOS 26 Tahoe | Compilação | Liquid Glass (`glassEffect`) ativo a partir desta versão. Não testada fisicamente. |
| macOS 27 | **Testada fisicamente** | macOS 27.2.1 (26B131) no Mac mini M4 Pro. |

A versão mínima de macOS 13 foi mantida: é tecnicamente viável com o SDK do macOS 27 e o Xcode 27 sem sacrificar estabilidade.

## Matriz de hardware

Legenda: **F** = testado fisicamente · **R** = executado sob Rosetta 2 neste Mac · **C** = validado apenas por compilação · **S** = validado por testes simulados (dados de teste) · **N** = não testado

| Hardware | Compilação | Testes simulados | Físico | Notas |
|---|---|---|---|---|
| Mac mini M4 Pro (Mac16,11) | C | S | **F** | CPU, GPU, SoC, memória, SSD, ventoinha validados; carga de CPU e GPU. |
| Outros M4 / M4 Max | C | S (catálogo M4) | N | Chaves GPU diferentes no M4 base (`Tg0G/Tg0H`), cobertas por teste simulado. |
| M1 / M1 Pro / Max / Ultra | C | S (catálogo M1) | N | |
| M2 família | C | S | N | |
| M3 família | C | S | N | |
| M5 | C | S | N | Catálogo de referência não validado. |
| Gerações futuras | C | S (só chaves comuns) | N | Sensores IOHID com nome Apple + opção «não identificados». |
| Intel Core i3/i5/i7/i9, Xeon | C (x86_64) + **R** | S (`sp78`/`fpe2`, catálogo Intel) | **N** | A fatia x86_64 foi executada sob Rosetta 2 neste Mac (`Docs/Measurements/rosetta_x86_64_mtsensors.txt`): lê o SMC e a ventoinha corretamente. **Isto não prova o funcionamento num Mac Intel real.** |
| MacBook Air sem ventoinha | C | S (`FNum = 0` → «Sem ventoinhas») | N | |
| Mac com várias ventoinhas (Mac Pro, MacBook Pro) | C | S (2 ventoinhas, parada/ativa) | N | |
| Portáteis com bateria | C | S (fornecedor da bateria) | N | Sem bateria no hardware de teste. |
| Mac Studio, iMac, iMac Pro, Mac Pro | C | — | N | Família identificada por `hw.model`/IODeviceTree. |

## Funcionalidades por plataforma

| Funcionalidade | Apple Silicon | Intel |
|---|---|---|
| Temperaturas SMC | ✅ (catálogo por geração) | ✅ (catálogo Intel, não validado) |
| Temperaturas IOHID (PMU, NAND, bateria, MTR) | ✅ | ❌ (não existe) |
| Núcleos P/E separados | ✅ | — |
| Package da CPU | — (não existe chave equivalente documentada) | ✅ `TCAD` |
| Ventoinhas | ✅ `flt` | ✅ `fpe2` |
| Estado térmico do macOS | ✅ | ✅ |
| Hotspot da GPU | ❌ não exposto de forma identificável | ❌ |
| Neural Engine | Só se existir `ANE MTR` (não existe no M4 Pro) | — |
| Fonte de alimentação / VRM | Não identificados no M4 Pro | Parcial (`Tp0P`) |

## Arquiteturas do executável

```
lipo -archs  → x86_64 arm64
minos (ambas) → 13.0
```
Todas as bibliotecas do pacote estão ligadas estaticamente no executável (não há frameworks ou dylibs incluídos).
