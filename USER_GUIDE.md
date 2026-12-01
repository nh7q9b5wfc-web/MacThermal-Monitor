# Manual de utilização — MacThermal Monitor 1.0.0

O MacThermal Monitor mostra, em tempo real, as temperaturas dos componentes internos do seu Mac e a velocidade das ventoinhas. Funciona discretamente na barra de menus e tem uma janela com informação detalhada.

> **O MacThermal Monitor apenas lê sensores.** Nunca altera a velocidade das ventoinhas, os limites térmicos, as definições de energia ou qualquer configuração de hardware. O controlo térmico fica sempre a cargo do macOS.

---

## 1. Instalação

1. Abra o ficheiro `MacThermal_Monitor_v1.0.0_Universal.dmg`.
2. Arraste o ícone **MacThermal Monitor** para a pasta **Aplicações**.
3. Ejete o disco «MacThermal Monitor 1.0.0».
4. Abra a aplicação a partir da pasta Aplicações ou do Launchpad.

### Primeira abertura num Mac diferente

Esta versão tem assinatura *ad hoc* e **não está notarizada pela Apple**. Num Mac diferente daquele onde foi compilada, o macOS pode bloquear a primeira abertura com a mensagem de que não é possível verificar o programador. Nesse caso:

1. Tente abrir a aplicação uma vez (será bloqueada).
2. Abra **Definições do Sistema › Privacidade e segurança**.
3. Na secção **Segurança**, clique em **Abrir mesmo assim** junto ao nome MacThermal Monitor e confirme.

Não é necessário, nem recomendado, desativar o Gatekeeper ou o SIP.

---

## 2. Barra de menus

Depois de aberta, a aplicação mostra um ícone e, por omissão, as temperaturas da **CPU** e da **GPU** na barra de menus, por exemplo:

`[ícone] CPU 48°C | GPU 42°C`

- **Clique** no indicador para abrir o **painel de acesso rápido**.
- **Clique com o botão direito** para um menu curto (abrir a janela, preferências, terminar).

### Painel de acesso rápido

O painel mostra:
- o modelo do computador e o processador;
- o **estado térmico do macOS** (Normal, Moderado, Elevado, Crítico);
- a temperatura da CPU, GPU, SoC, SSD, memória (e bateria, nos portáteis), cada uma com um pequeno gráfico dos últimos 5 minutos;
- a velocidade de cada ventoinha e a percentagem da velocidade máxima;
- a hora da última atualização;
- botões para abrir a janela principal, abrir as preferências e terminar a aplicação.

---

## 3. Janela principal

Abra-a a partir do painel (ícone de janela), do menu **Janela › Janela do MacThermal Monitor** (⌘0) ou clicando no ícone do Dock.

| Secção | O que mostra |
|---|---|
| **Visão geral** | Cartões com CPU, GPU, SoC, memória, SSD, bateria, ventoinhas e estado térmico. Cada cartão tem o valor atual, mínimo, médio e máximo, e um gráfico dos últimos 10 minutos. |
| **Temperaturas** | Todos os sensores, agrupados por categoria, com valor atual, mínimo, médio, máximo, estado e mini-gráfico. A estrela marca um sensor como favorito. |
| **Ventoinhas** | Cada ventoinha: RPM atual, percentagem do máximo, mínimo e máximo definidos pelo SMC, alvo, modo, mínimo/máximo/média registados e gráfico histórico. |
| **Histórico** | Gráficos de 1 minuto a 24 horas. Selecione vários sensores para os comparar; passe o rato sobre o gráfico para ver os valores num instante. |
| **Informação do sistema** | Modelo, identificador, processador, núcleos, memória, versão do macOS e capacidades de monitorização. |
| **Preferências** | As mesmas opções da janela de preferências. |

### Como ler os valores

- **Média** e **Máximo** (distintivos azuis) são valores **calculados** pela aplicação a partir dos sensores individuais. Por exemplo, «Temperatura da CPU» é a média dos sensores dos núcleos.
- Os restantes valores são **medidos** diretamente por um sensor.
- O **estado térmico** é uma avaliação do macOS e **não é uma temperatura**.
- **Inativo** significa que o sensor existe mas não está a medir nesse momento (por exemplo, núcleos desligados em repouso).
- **«Última leitura às …»** sob um valor indica que os sensores desse componente pararam de medir por instantes (por exemplo, a GPU desliga-se quando está parada) e que é mostrada a última leitura real. Se o componente continuar parado mais de um minuto, aparece **«Em repouso — sensores inativos»**.
- **Dados desatualizados** indica que a última leitura falhou e está a ser mostrado o último valor válido.
- Um traço «—» indica que não há leitura disponível.

> **Nota sobre o M4/M4 Pro:** em repouso, os sensores dos núcleos de desempenho (P) reportam um valor fixo (40,0 °C) ou valores impossíveis. A aplicação mostra-os como **Inativo** e exclui-os das médias. Quando os núcleos trabalham, as leituras reais voltam a aparecer.

---

## 4. Personalizar a barra de menus

**Preferências › Barra de menus**

- **Indicadores:** ative ou desative cada valor (CPU, máximo da CPU, GPU, SoC, SSD, memória, bateria, cada ventoinha, estado térmico). **Arraste** os itens para mudar a ordem.
- **Adicionar sensor:** acrescente qualquer sensor individual.
- **Estilo:** *Detalhado* (uma linha) ou *Compacto* (nome pequeno por cima do valor, mais estreito — recomendado em MacBook com notch).
- **Mostrar apenas o ícone da aplicação**, mostrar nomes, ícones, unidades e separadores.
- **Cores indicativas:** os valores ficam laranja a 10 °C do limite de alerta e vermelhos ao atingi-lo.
- **Casas decimais** (0, 1 ou 2) e **máximo de indicadores visíveis**.

A pré-visualização no topo mostra o resultado em tempo real.

---

## 5. Alertas

**Preferências › Alertas** (desativados por omissão)

1. Ative as **Notificações do macOS** (o sistema pedirá autorização) e/ou **Reproduzir um som**.
2. Em **Limites por componente**, marque os componentes a vigiar e ajuste o limite.
3. Em **Sensores individuais**, pode criar alertas para qualquer sensor.
4. Em **Controlo de repetição**, defina:
   - **Histerese** — o alerta só termina quando a temperatura desce abaixo do limite menos este valor;
   - **Duração mínima** — o valor tem de estar acima do limite durante este tempo;
   - **Intervalo mínimo entre notificações**.

Os **limites sugeridos** são apenas pontos de partida. **Não são especificações oficiais da Apple** nem servem para todos os Mac. Ajuste-os ao seu modelo e à sua utilização.

Os alertas ativos aparecem também na janela principal e no painel da barra de menus.

---

## 6. Histórico e exportação

- O histórico é guardado em memória com dimensão fixa: resolução nativa (até 3600 recolhas), médias de 10 segundos (6 horas) e de 1 minuto (24 horas). **Nunca cresce indefinidamente.**
- **Preferências › Histórico › Manter o histórico entre sessões** guarda os dados em `~/Library/Application Support/MacThermal Monitor/history.plist` (opcional, desativado por omissão).
- **Exportar CSV:** em **Histórico**, no menu **Ficheiro › Exportar dados (CSV)…** (⌘E) ou nas preferências. O ficheiro inclui data/hora (UTC e local), identificador e nome do sensor, categoria, tipo de valor, unidade, valor, mínimo e máximo.
- **Reiniciar estatísticas** repõe os valores mínimo, máximo e médio.
- **Limpar histórico** apaga o histórico em memória e o ficheiro guardado.

---

## 7. Preferências (resumo)

| Categoria | Opções |
|---|---|
| **Geral** | Iniciar automaticamente com o macOS; mostrar ícone no Dock; abrir a janela ao iniciar; aparência (automática, clara, escura); idioma (sistema, português, inglês — requer reinício). |
| **Sensores** | Frequência de atualização (1, 2, 5, 10, 30, 60 s; predefinição 2 s); reduzir a frequência com bateria; unidade (°C/°F); mostrar sensores indisponíveis; mostrar identificadores técnicos; incluir sensores não identificados; favoritos. |
| **Barra de menus** | Ver secção 4. |
| **Alertas** | Ver secção 5. |
| **Histórico** | Duração, armazenamento persistente, exportação, limpeza. |
| **Avançadas** | Informação técnica de todos os sensores, sensores rejeitados, nova procura de sensores, relatório de diagnóstico, reposição das preferências, informação de compatibilidade. |

Todas as preferências são guardadas automaticamente e mantêm-se após reiniciar a aplicação ou o Mac.

---

## 8. Funcionamento em segundo plano

- Ao fechar a janela, a aplicação continua na barra de menus. Para terminar por completo, use o botão **Terminar** (⏻) no painel ou ⌘Q.
- Durante o repouso do Mac, a recolha é suspensa e retomada automaticamente ao despertar.
- Com bateria, pode reduzir automaticamente a frequência de atualização.

---

## 9. Perguntas frequentes

**Porque é que a minha aplicação de monitorização favorita mostra valores diferentes?**
Cada aplicação escolhe sensores diferentes e calcula médias de forma diferente. Em **Preferências › Avançadas** pode ver exatamente que sensor (chave SMC ou serviço IOHID) origina cada valor.

**O meu Mac não tem ventoinhas.**
Alguns modelos (por exemplo, MacBook Air com Apple Silicon) têm refrigeração passiva. A aplicação indica «Este Mac não tem ventoinhas» e continua a monitorizar as temperaturas.

**Preciso de privilégios de administrador?**
Não. A aplicação não pede palavra-passe nem instala componentes privilegiados.

**A aplicação envia dados para a Internet?**
Não. Funciona apenas localmente, sem telemetria, contas ou publicidade.

---

## 10. Desinstalação

1. Termine a aplicação (painel › ⏻).
2. Se ativou o arranque automático, desative-o primeiro em **Preferências › Geral**.
3. Arraste **MacThermal Monitor** da pasta Aplicações para o Lixo.
4. Opcional: apague `~/Library/Application Support/MacThermal Monitor/` e as preferências (`defaults delete pt.macthermalmonitor.app`).
