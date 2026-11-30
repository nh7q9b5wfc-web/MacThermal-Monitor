# Roadmap — MacThermal Monitor

## 1.0.0 (atual — versão candidata)
Ver RELEASE_NOTES.md e CURRENT_STATE.md.

## 1.0.x — consolidação
- Assinatura Developer ID + notarização + agrafo (requer certificado).
- Testes físicos em: MacBook Air (sem ventoinhas), MacBook Pro (bateria, 2 ventoinhas, notch), Mac Intel, macOS 13/14/15/26.
- Validar fisicamente os catálogos M1–M3 e M5 (testes de carga como na Fase 1) e marcar as chaves como `validated`.
- Reduzir o custo da janela principal (atualizar os gráficos a cada 10 s em vez de a cada recolha; desenhar mini-gráficos com `Canvas`).

## 1.1 — funcionalidades
- Potência (W) de CPU/GPU/ANE/DRAM via IOReport (só leitura).
- Frequência da CPU/GPU e utilização por núcleo.
- Widget de Centro de Notificações (WidgetKit) e atalhos (App Intents).
- Ícone em formato Icon Composer (`.icon`) com variantes Liquid Glass.
- Perfis de alerta por modelo (limites sugeridos por família de Mac).
- Exportação JSON e relatório HTML do histórico.

## Futuro
- Catálogo de sensores atualizável (ficheiro de dados assinado, sem rede obrigatória).
- Monitorização de discos externos (SMART) e GPUs externas.
- Modo de demonstração separado e explicitamente identificado (para capturas de ecrã), nunca misturado com leituras reais.
- **Controlo de ventoinhas não está previsto** sem uma reavaliação de segurança completa.
