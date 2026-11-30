# Plano de testes — MacThermal Monitor 1.0.0

## 1. Testes automatizados

| Suite | Ferramenta | Âmbito |
|---|---|---|
| `MTCoreTests` | Swift Testing | Conversão °C/°F, formatação (decimais, unidades, «−0»), identificação de chips M1–M12, percentagem das ventoinhas, convenções de IDs, cobertura e coerência das traduções do pacote |
| `MTHardwareTests` | Swift Testing | FourCC; descodificação `sp78` (incl. negativos), `fpe2`, `flt` (incl. NaN), inteiros, outros ponto fixo, tipos não suportados; tamanho da estrutura SMC (80 B); deteção de hardware real; enumeração real do SMC |
| `MTMonitoringTests` | Swift Testing | Catálogo por geração; M4 base vs. Pro; sensores não identificados opcionais; agregados; zero = inativo; valores inválidos; rejeição na descoberta; desatualizado → falha de comunicação; recuperação após perda de ligação; SMC inacessível; sem ventoinhas; várias ventoinhas/parada; falha de leitura da ventoinha; Intel `sp78`/`fpe2`; classificação HID e nomes repetidos; duplicados; sentinela M4 e limite < 10 °C; **integração com hardware real**; custo por recolha; recolhedor assíncrono |
| `MTHistoryTests` | Swift Testing + XCTest | Buffer circular sem crescimento; agregação 10 s (mín/máx/média); lacunas; valores em falta; ordem temporal; redução de pontos preservando extremos; reinício de estatísticas; persistência (ida e volta, dados antigos, ficheiro corrompido, local sem escrita); CSV (escape, °F, RPM); desempenho e limite de memória |
| `MTAlertsTests` | Swift Testing | Duração mínima; picos breves; histerese; reaviso; oscilação vs. intervalo mínimo; valores ausentes; regra desativada |
| `MacThermalMonitorTests` | XCTest (hospedado na app) | Preferências (valores por omissão, JSON parcial, intervalo inválido, ida e volta, persistência); resolução de indicadores; níveis térmicos; regras de alerta; renderizador da barra de menus (largura estável, *template*, compacto, só ícone); cobertura das traduções da app |

## 2. Testes funcionais (manuais / semiautomáticos)
Deteção do computador e processador · deteção de sensores · leitura de temperaturas e ventoinhas · atualização em tempo real · personalização da barra de menus · gráficos · histórico · alertas · CSV · preferências · arranque automático · encerramento e reinício · instalação via DMG.

## 3. Testes de robustez
Sensores inexistentes · leituras inválidas · sensores que deixam de responder · sem ventoinhas · várias ventoinhas · repouso/despertar · modo claro/escuro · alteração de idioma · execução prolongada · falhas de acesso ao hardware · falhas de armazenamento · alteração da frequência · alterações de monitores · reinício do macOS (só com autorização).

## 4. Testes de desempenho
CPU média (barra de menus e janela aberta) · memória física · fugas (`leaks`) · custo por recolha · frequência real · consumo de armazenamento · execução prolongada (30 min).

## 5. Validação das leituras
- Carga de CPU (12 × `yes`) e de GPU (kernel Metal) para confirmar a resposta térmica de cada chave.
- Comparação entre fontes independentes do mesmo componente (SMC `TH0x` vs. IOHID `NAND CH0 temp`; SMC CPU/GPU vs. IOHID PMU die).
- Coerência com o estado térmico do macOS.

## 6. Matriz de compatibilidade
Ver COMPATIBILITY.md.
