# Catálogo de sensores — MacThermal Monitor 1.0.0

Fonte de verdade no código: `Packages/MacThermalKit/Sources/MTMonitoring/Catalog/SensorCatalog.swift`.

## Princípios

1. **Nunca inventar valores.** Só são apresentadas leituras reais; sensores sem leitura aparecem como «Inativo», «Não disponível» ou ficam ocultos.
2. **Identificação fundamentada.** Cada sensor tem um nível de confiança:

| Confiança | Significado | Entra em médias? |
|---|---|---|
| `validated` | Chave do catálogo com resposta térmica validada fisicamente neste hardware (testes de carga) | Sim |
| `catalog` | Chave do catálogo de referência, sem validação física própria neste modelo | Sim |
| `systemNamed` | Nome descritivo atribuído pela Apple (serviços IOHID, ex.: «NAND CH0 temp») | Conforme a regra |
| `inferred` | Categoria inferida apenas pelo prefixo da chave (Apple Silicon: `Tp`/`Te`→CPU, `Tg`→GPU, `Tm`→memória) | **Não** |
| `unidentified` | Sem identificação; apenas o código técnico | **Não** |

Os sensores `inferred`/`unidentified` só aparecem com **Preferências › Sensores › Incluir sensores não identificados**.

3. **As chaves SMC mudam de significado entre gerações** (ex.: `Tp09` é núcleo E no M1 e núcleo P no M4). A seleção é sempre feita pela geração detetada em `machdep.cpu.brand_string`.

## Formatos de dados SMC

| Tipo | Codificação | Exemplo |
|---|---|---|
| `flt ` | Float32 na ordem do anfitrião | Apple Silicon (temperaturas e ventoinhas) |
| `spXY` | Ponto fixo com sinal, big-endian, Y bits fracionários (hex) | `sp78` → Int16/256 (Intel) |
| `fpXY` | Ponto fixo sem sinal | `fpe2` → UInt16/4 (ventoinhas Intel) |
| `ui8 `/`ui16`/`ui32`, `si8 `/`si16`/`si32` | Inteiros big-endian | `FNum`, `#KEY` |
| `ioft` | 48.16 sem sinal, little-endian | (não usado em temperaturas) |

## Validação de leituras

| Regra | Aplicação |
|---|---|
| Intervalo físico −40…150 °C | Todos; fora → «Leitura inválida» (e rejeição na descoberta) |
| `0` exato | Inativo (núcleo/sensor desligado) |
| `< 10 °C` | Inativo — apenas sensores de die (CPU, GPU, SoC, Neural Engine) |
| Valor-sentinela `40,0 °C` exato | Inativo — chaves `Tp…` dos núcleos P na geração M4 (ver abaixo) |
| Valores idênticos persistentes | Duplicado (≥ 10 leituras iguais com ≥ 2 variações) → excluído das médias |
| Falha de leitura | «Desatualizado» até max(10 s, 3 × intervalo), depois «Falha de comunicação» |
| Agregado sem leituras válidas (ex.: GPU em repouso) | Mantém a última leitura **real** da média/máximo como «Desatualizado» (com a hora da medição) durante 60 s; depois «Em repouso — sensores inativos». Nos gráficos, interrupções ≤ 60 s não cortam a linha; o histórico e o CSV só contêm medições reais. |
| Ventoinhas 0…20 000 RPM | 0 = parada (válido) |

## Apple Silicon

### Comuns (todas as gerações)

| Chave | Categoria | Nome |
|---|---|---|
| `TH0x` | SSD | SSD (NAND) |
| `TB1T`, `TB2T` | Bateria | Bateria — sensor n |
| `TW0P` | Sem fios | Módulo Wi‑Fi / Bluetooth |
| `TaLP`, `TaRF` | Fluxo de ar | Fluxo de ar esquerdo / direito |

### M1
- E: `Tp09`, `Tp0T` · P: `Tp01 Tp05 Tp0D Tp0H Tp0L Tp0P Tp0X Tp0b` · GPU: `Tg05 Tg0D Tg0L Tg0T` · Memória: `Tm02 Tm06 Tm08 Tm09`

### M2
- E: `Tp1h Tp1t Tp1p Tp1l` · P: `Tp01 Tp05 Tp09 Tp0D Tp0X Tp0b Tp0f Tp0j` · GPU: `Tg0f Tg0j`

### M3
- E: `Te05 Te0L Te0P Te0S` · P: `Tf04 Tf09 Tf0A Tf0B Tf0D Tf0E Tf44 Tf49 Tf4A Tf4B Tf4D Tf4E` · GPU: `Tf14 Tf18 Tf19 Tf1A Tf24 Tf28 Tf29 Tf2A`

### M4 (base, Pro, Max)
- E: `Te05 Te0S Te09 Te0H` · P: `Tp01 Tp05 Tp09 Tp0D Tp0V Tp0Y Tp0b Tp0e` (sentinela 40,0 °C)
- GPU: M4 base `Tg0G Tg0H`; M4 Pro/Max `Tg1U Tg1k`; todos `Tg0K Tg0L Tg0d Tg0e Tg0j Tg0k`
- Memória: `Tm0p Tm1p Tm2p`

### M5 (catálogo de referência, **não validado**)
- P: `Tp00 Tp04 Tp08 Tp0C Tp0G Tp0K Tp0O Tp0R Tp0U Tp0X Tp0a Tp0d Tp0g Tp0j Tp0m Tp0p Tp0u Tp0y` · GPU: `Tg0U Tg0X Tg0d Tg0g Tg0j Tg1Y Tg1c Tg1g`

### Gerações futuras (M6+)
Apenas as chaves comuns e os serviços IOHID com nome Apple são identificados. As restantes chaves `T…` ficam disponíveis como «não identificadas» (opcional).

### Serviços IOHID (UsagePage 0xff00, Usage 5)

| Nome publicado pela Apple | Categoria | Média |
|---|---|---|
| `pACC MTR Temp Sensor n` | CPU desempenho | Sim |
| `eACC MTR Temp Sensor n` | CPU eficiência | Sim |
| `GPU MTR Temp Sensor n` | GPU | Sim |
| `SOC MTR Temp Sensor n` | SoC | Sim |
| `ANE MTR Temp Sensor n` | Neural Engine | Sim |
| `ISP MTR Temp Sensor n` | SoC (processador de imagem) | Não |
| `PMGR SOC Die Temp Sensor n` | SoC | Sim |
| `PMU tdie n` | SoC (die, medido pelo PMU) | Sim |
| `PMU tdev n` | Placa lógica (componentes) | Não |
| `NAND CH n temp` | SSD | Sim |
| `gas gauge battery` | Bateria | Sim |
| `PMU tcal` | **Excluído** (referência de calibração, valor constante) | — |

Serviços com o mesmo nome (ex.: 3 PMU no M4 Pro) são distinguidos por `#1…#3`, ordenados pelo RegistryID.

## Mac mini M4 Pro (Mac16,11) — validação física

Teste: 10 amostras em repouso e 20 sob carga (12 processos `yes` para CPU; kernel Metal para GPU). Dados brutos: `Docs/Research/phase1_*_M4Pro.txt`.

| Grupo | Chaves | Observação |
|---|---|---|
| CPU P | `Tp01 Tp05 Tp09 Tp0D Tp0Y Tp0b Tp0e` | +6 a +19 °C sob carga de CPU; em repouso devolvem exatamente 40,00 °C ou 0–2,3 °C (inativo). `Tp0V` não existe neste modelo. |
| CPU E | `Te05 Te0S` | +5 °C sob carga. `Te09`, `Te0H` não existem. |
| GPU | `Tg1U Tg1k Tg0K Tg0L Tg0d Tg0e Tg0j Tg0k` | +18 a +21 °C sob carga de GPU. Pares `Tg0K=Tg0L`, `Tg0d=Tg0e` frequentemente idênticos (detetor de duplicados). **Com a GPU desligada em repouso (power-gating)**, todas as chaves devolvem ao mesmo tempo valores fixos impossíveis — `Tg0K`/`Tg0L`/`Tg0d`/`Tg0e` = 0,0 °C, `Tg0j`/`Tg1U`/`Tg1k` = −4,0 °C, `Tg0k` = 2,4 °C — durante segundos de cada vez (19 % das amostras numa observação de 10 min, 01/12/2026). Tratados como «Inativo» (regra < 10 °C). |
| Memória | `Tm0p Tm1p` | `Tm2p` não existe. |
| SSD | `TH0x`, IOHID `NAND CH0 temp` | Duas fontes do mesmo componente; o indicador «SSD» usa o máximo. |
| SoC | IOHID `PMU tdie1…14` × 3 PMU (42 sensores) | Sem serviços `MTR` neste modelo. |
| Placa | IOHID `PMU tdev1,3…8` × 3 | `PMU tdev2` devolve −9201 °C → rejeitado. |
| Ventoinha | `FNum=1`, `F0Ac/F0Mn/F0Mx/F0Tg` (`flt`), `F0Md` (`ui8`) | Mín. 1000, máx. 4900 RPM; ~1000 RPM em repouso. |

Chaves **excluídas por não serem temperaturas plausíveis**: `Tp1i…Tp2X` (pares com ~8 °C em repouso, provavelmente outra grandeza), `Ta0x` (8,2 / 0), `Tz1x` (0). Ficam acessíveis como «não identificadas» se o utilizador o pedir.

Lista completa observada: `Docs/Measurements/m4pro_sensors_arm64.txt` e `…_all.txt`.

## Intel

| Chave | Categoria | Nome | Média |
|---|---|---|---|
| `TCAD` | CPU | Package | Não |
| `TC0D`/`TC0E`/`TC0F` | CPU | Die (díodo / virtual / filtrado) | Não |
| `TC0P` | CPU | Proximidade | Não |
| `TC0H` | Dissipador | Dissipador da CPU | Não |
| `TCxC`, `TCxc` (x = 0…F) | CPU | Núcleo x | Sim |
| `TCAC`, `TCBC` | CPU | CPU A/B die (Mac Pro) | Sim |
| `TCGC` | GPU | GPU integrada (Intel) | Sim |
| `TG0D`, `TGDD` | GPU | GPU die / GPU dedicada | Sim |
| `TG0P`, `TG0H` | GPU / Dissipador | Proximidade / dissipador da GPU | Não |
| `TA0P`, `TA1P` | Fluxo de ar | Ambiente | Não |
| `Th0H…Th3H` | Dissipador | Tubo de calor | Não |
| `Tm0P`, `TPCD`, `TN0D`, `TN0P` | Placa lógica | Placa principal, PCH, Northbridge | Não |
| `Tp0P` | Fonte de alimentação | Proximidade | Não |
| `TB0T…TB2T` | Bateria | Bateria | Sim |
| `TW0P`, `TL0P` | Sem fios / Ecrã | | Não |
| `TI0P…TI3P`, `TTLD`, `TTRD` | Thunderbolt | | Não |
| `TM0P`, `TM0S`, `TMA1…4`, `TMB1…4` | Memória | | Sim |
| `TH0P`, `TH0A/B/C` | Armazenamento | | Sim |

Ventoinhas Intel: `F%dAc`, `F%dMn`, `F%dMx`, `F%dTg` em `fpe2`; modo `F%dMd`.

**Não validado fisicamente em hardware Intel.**

## Fontes e atribuição

- Projeto **Stats** (exelban/stats, licença MIT) — listas factuais de chaves e nomes; nenhum código copiado. Ver THIRD_PARTY_NOTICES.md.
- Documentação **VirtualSMC** (acidanthera) — nomenclatura de chaves Intel.
- Validação própria no Mac mini M4 Pro (Fase 1).
