# Changelog

Formato baseado em *Keep a Changelog*; versões segundo *Semantic Versioning*.

## [1.0.1] — 2026-12-01 (versão candidata)

### Corrigido
- Temperatura da GPU (e outros valores calculados) alternava entre um valor e «—», com o gráfico cortado: no M4 Pro, a GPU desliga-se em repouso e o SMC devolve então valores fixos impossíveis. A média/máximo passam a mostrar a última leitura real durante 60 s (marcada com a hora) e depois «Em repouso»; interrupções ≤ 60 s já não cortam os gráficos.

### Adicionado
- Registo de diagnóstico (unified logging, subsistema `pt.macthermalmonitor`): falhas de leitura, recuperações, atrasos da recolha, repouso/despertar e agregados sem leituras válidas.
- `mtsensors --watch SEGUNDOS [--category gpu]` para observar uma categoria ao longo do tempo.

## [1.0.0] — 2026-11-30 (versão candidata)

### Adicionado
- Leitura só de leitura do SMC (Intel e Apple Silicon) e dos serviços de temperatura IOHID (Apple Silicon).
- Catálogo de sensores M1, M2, M3, M4 (validado no M4 Pro), M5 (referência) e Intel.
- Agregados calculados (média/máximo) por categoria; núcleos P/E separados.
- Deteção de duplicados, leituras inválidas, sensores inativos, dados desatualizados; recuperação automática.
- Ventoinhas: atual, mínimo, máximo, alvo, modo, % do máximo, estatísticas e histórico; deteção de Mac sem ventoinhas.
- Barra de menus personalizável (NSStatusItem): indicadores, ordem por arrastar, estilos detalhado/compacto, cores, unidades, casas decimais, limite de indicadores, só ícone.
- Painel de acesso rápido com mini-gráficos.
- Janela principal: visão geral, temperaturas, ventoinhas, histórico, informação do sistema, preferências.
- Histórico em buffers circulares (nativo, 10 s, 60 s), persistência opcional, exportação CSV.
- Alertas com histerese, duração mínima, intervalo entre notificações; notificações, som e avisos; alerta do estado térmico do macOS.
- Preferências: geral (arranque com SMAppService, Dock, aparência, idioma), sensores, barra de menus, alertas, histórico, avançadas (diagnóstico, relatório técnico, reposição).
- Português de Portugal e inglês.
- Ícone original, glifo monocromático da barra de menus, DMG com instruções visuais.
- Ferramenta de linha de comandos `mtsensors`.
- 92 testes automáticos (Swift Testing + XCTest), incluindo integração com hardware real e frequência real de atualização.
- Universal Binary (arm64 + x86_64), macOS 13+.
