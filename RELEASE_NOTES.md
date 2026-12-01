# Notas de versão — MacThermal Monitor 1.0.1 (versão candidata)

**Data:** 1 de dezembro de 2026
**Ficheiro:** `MacThermal_Monitor_v1.0.1_Universal.dmg` (SHA-256 no ficheiro `.sha256` da Release)

## Correções
- **Temperatura da GPU a aparecer e desaparecer.** Quando a GPU do M4 Pro está parada, o macOS desliga-a e o SMC devolve valores fixos que não são temperaturas (0,0 / −4,0 / 2,4 °C). A app rejeitava-os corretamente, mas mostrava «—» e cortava o gráfico a cada poucos segundos. Agora:
  - a média e o máximo mostram a **última leitura real** durante até 60 s, com a nota «Última leitura às HH:MM:SS»;
  - se o componente continuar parado, aparece **«Em repouso — sensores inativos»**;
  - interrupções até 60 s já não cortam os gráficos (o histórico e o CSV continuam a conter apenas medições reais).
  - O mesmo tratamento aplica-se aos núcleos de desempenho (P) em repouso.

## Novidades para diagnóstico
- Registo de diagnóstico no sistema (subsistema `pt.macthermalmonitor`): falhas de leitura, recuperações, atrasos, repouso/despertar.
- Ferramenta `mtsensors --watch SEGUNDOS --category gpu`.

## Qualidade
- 99 testes automáticos a passar (7 novos que reproduzem o problema).

## Porquê «versão candidata»
- Não notarizada (sem certificado Developer ID).
- Testada fisicamente apenas no Mac mini M4 Pro com macOS 27.

## Instalação
Ver INSTALLATION.md. Noutros Mac: Definições do Sistema › Privacidade e segurança › «Abrir mesmo assim».

## Versão anterior
1.0.0 (30/11/2026) — primeira versão. Ver CHANGELOG.md.
