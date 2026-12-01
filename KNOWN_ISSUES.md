# Problemas e limitações conhecidos — MacThermal Monitor 1.0.0

## Limitações de hardware e de software

| # | Limitação | Impacto | Estado |
|---|---|---|---|
| 1 | **Núcleos P no M4/M4 Pro em repouso:** as chaves `Tp…` devolvem exatamente 40,0 °C ou 0–2,3 °C quando os núcleos estão desligados. | Apresentados como «Inativo» e excluídos das médias. Em repouso, a «Temperatura da CPU» reflete apenas os núcleos E ativos. | Tratado; documentado. A regra do valor-sentinela aplica-se a toda a geração M4, mas só foi observada no M4 Pro. |
| 2 | **Sem package/die global da CPU em Apple Silicon:** não existe uma chave documentada equivalente ao `TCAD` dos Intel. | «Temperatura da CPU» é uma **média calculada** dos núcleos (assinalada como «Média»). | Por desenho. |
| 3 | **Hotspot da GPU** não é exposto de forma identificável. | Mostrados média e máximo dos sensores de GPU. | Não disponível. |
| 4 | **Neural Engine, VRM, fonte de alimentação, Thunderbolt** não têm sensores identificáveis no M4 Pro. | Não apresentados (as chaves desconhecidas podem ser vistas como «não identificadas»). | Limitação do hardware/firmware. |
| 5 | **Sensores IOHID atualizados a cada 10 s** (SoC/PMU, NAND, bateria em Apple Silicon). | O valor do SoC pode ter até 10 s de atraso. | Decisão de eficiência energética (ver PERFORMANCE_REPORT). |
| 6 | **Interfaces não documentadas** (SMC e IOHID). | Uma atualização do macOS pode tornar sensores indisponíveis. | Mitigado: `dlsym`, verificação em tempo de execução, sem encerramento. |
| 7 | **Sem App Sandbox** (incompatível com o acesso ao SMC). | Não pode ser distribuída na Mac App Store. | Por desenho. |
| 8 | **Não notarizada** (sem certificado Developer ID). | Noutros Mac é necessário «Abrir mesmo assim». | Requer certificado. |
| 9 | **Intel e outros modelos Apple Silicon não testados fisicamente.** | Identificação de sensores baseada em catálogo de referência. | Ver COMPATIBILITY.md. |
| 10 | **macOS 13–26 não testados fisicamente** (apenas compilação com `minos 13.0`). | Possíveis diferenças visuais. | Ver COMPATIBILITY.md. |
| 11 | **Duas fontes para o SSD** (`TH0x` e `NAND CH0 temp`). | Pequenas diferenças (≈0,5 °C); o indicador «SSD» usa o máximo. | Por desenho. |
| 12 | Idioma alterado nas preferências só é aplicado **após reiniciar** a app. | — | Botão «Reiniciar agora». |
| 13 | Com a janela principal aberta, o consumo sobe para ≈2,3 % de CPU e ≈82 MB (SwiftUI a atualizar os cartões a cada 2 s). Ao fechar, volta a ≈0,4 %. | Apenas com a janela visível. | Aceitável; otimização proposta no ROADMAP. |
| 14 | Os valores podem diferir de outras aplicações de monitorização. | Diferentes sensores e metodologias de média. | O identificador técnico de cada valor é visível em Preferências › Avançadas. |

| 15 | **GPU do M4 Pro em repouso:** quando a GPU se desliga, o SMC devolve valores fixos impossíveis (0 / −4 / 2,4 °C) em todas as chaves da GPU. | A média e o máximo da GPU mostram a última leitura real (até 60 s), marcada com a hora; depois «Em repouso». | Tratado (01/12/2026). |

## Erros críticos conhecidos

Nenhum.

## Problemas corrigidos durante o desenvolvimento

- Ciclo de redesenho da barra de menus por observação KVO de `effectiveAppearance` (95 % de CPU) — corrigido.
- Nomes quase invisíveis na barra de menus com aparência *vibrant* — corrigido (cores resolvidas para sRGB).
- Painel rápido a abrir parcialmente fora do ecrã — corrigido (tamanho calculado antes de mostrar).
- Separadores das preferências escondidos no menu de excesso da barra de ferramentas — substituídos por controlo segmentado.
- Leituras fisicamente impossíveis (−3 °C, 2 °C) na CPU/GPU do M4 Pro — filtradas (ver SENSOR_DATABASE).
- Ícone do volume do DMG removido pela disposição do Finder — aplicado depois.
- Interruptor «Iniciar automaticamente» mostrava o estado antigo (o SMAppService atualiza de forma assíncrona) — corrigido, com indicação do estado real.
- Gráficos de períodos curtos ignoravam o histórico restaurado após reinício — corrigido.
- Agrupamento de milhares em algumas regiões («1 000 RPM») — removido.
- **Temperatura da GPU a aparecer e desaparecer («—» e gráfico cortado)** — causa confirmada com registo de diagnóstico e leituras brutas: GPU desligada em repouso → valores-sentinela do SMC → agregado indisponível a cada poucos segundos. Corrigido com retenção da última leitura real (60 s, marcada como desatualizada) e gráficos contínuos em interrupções curtas.
