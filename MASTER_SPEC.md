# Especificação principal — MacThermal Monitor 1.0.0

Documento de referência que resume o pedido original (`Docs/Research/original_request.webarchive-clipboard.md` contém a cópia recebida) e o estado de cumprimento de cada requisito. Legenda: ✅ cumprido e verificado · 🟡 parcial/limitado · ⬜ não cumprido.

## Identificação
| Item | Valor |
|---|---|
| Nome | MacThermal Monitor |
| Versão | 1.0.0 (versão candidata) |
| Bundle ID | `pt.macthermalmonitor.app` |
| Plataforma | macOS 13+ · Universal (arm64 + x86_64) |
| Idiomas | pt-PT (principal, região de desenvolvimento), inglês |
| Ambiente | Xcode 27.0 (27A266a), Swift 6.4, macOS 27.2.1 (26B131), Mac mini M4 Pro 24 GB |

## Requisitos e estado

| § | Requisito | Estado | Notas |
|---|---|---|---|
| 3 | Janela principal + barra de menus, segundo plano, só leitura | ✅ | |
| 4 | Deteção de modelo, identificador, arquitetura, chip, macOS, memória, sensores, ventoinhas, capacidades | ✅ | Informação do sistema |
| 4 | Compatibilidade Intel e todas as gerações Apple Silicon | 🟡 | Compilação + catálogo; físico só M4 Pro |
| 5 | macOS 13–27 | 🟡 | `minos 13.0`; testado só no 27 |
| 6 | CPU geral/média/máxima/núcleos/P/E/package | 🟡 | Package só em Intel; sem chave equivalente em Apple Silicon |
| 6 | GPU média/máxima/die/hotspot | 🟡 | Hotspot não exposto |
| 6 | SoC, memória, SSD, bateria, placa, Wi‑Fi | ✅ | Bateria testada só por simulação |
| 6 | Neural Engine, controlador de memória/SSD, Thunderbolt, VRM, fonte, ar, dissipadores | 🟡 | Só quando o hardware os expõe (catálogo Intel / IOHID MTR) |
| 6 | Medido vs. média vs. máximo distinguidos | ✅ | Distintivos «Média»/«Máximo» |
| 7 | Ventoinhas: todos os campos, estados distintos | ✅ | parada / sem ventoinhas / indisponível / falha |
| 7 | Sem controlo de ventoinhas | ✅ | Seletor de escrita inexistente |
| 8 | Descoberta dinâmica, formatos, validação, duplicados, desatualizados, recuperação, catálogo | ✅ | |
| 8 | Estado térmico ≠ temperatura | ✅ | |
| 9 | Barra de menus totalmente personalizável, algarismos fixos, notch, claro/escuro, persistência | ✅ | |
| 10 | Painel de acesso rápido | ✅ | |
| 11 | Secções da janela principal | ✅ | |
| 12 | Gráficos 1 min–24 h, seleção, comparação, ponto temporal, mín/máx/média, legendas, lacunas, reinício de estatísticas | ✅ | |
| 12 | Buffers circulares + agregação; persistência opcional; CSV | ✅ | |
| 13 | Alertas: limites individuais, notificações, cores, avisos, som, histerese, duração, intervalo, estados pt-PT | ✅ | |
| 14 | Frequências 1–60 s (2 s por omissão), recolhedor único, assíncrono, bateria, repouso/despertar | ✅ | |
| 15 | HIG, SwiftUI/AppKit, SF Symbols, Swift Charts, materiais, Liquid Glass (26+) | ✅ | |
| 15 | VoiceOver, teclado, contraste, movimento reduzido | 🟡 | Etiquetas e suportes implementados; não testado com VoiceOver ativo |
| 16 | Ícone original + recursos + ICNS + glifo da barra de menus | ✅ | |
| 17 | Preferências em 6 categorias, SMAppService | ✅ | |
| 18 | < 1 % CPU, < 100 MB, sem fugas, sem crescimento | ✅ | Medido: 0,34 % (0,48 % em 30 min), 34 MB, 0 fugas |
| 19 | Segurança e privacidade | ✅ | SECURITY.md |
| 20 | Arquitetura modular, protocolos, testes, sem bibliotecas externas | ✅ | |
| 22 | Universal Binary verificado | ✅ | `lipo`/`file`/`otool` |
| 23 | Testes automatizados, funcionais, robustez, desempenho, matriz | 🟡 | Ver TEST_REPORT (alguns testes manuais não executados) |
| 24 | App + DMG + verificações + SHA-256 | ✅ | |
| 24 | Developer ID + notarização | ⬜ | Sem certificado Developer ID |
| 25 | 19 documentos | ✅ | |
| 26 | Git local com commits por fase | ✅ | Nada publicado |

## Critérios de aceitação (§28)
Todos cumpridos, exceto **notarização** e **testes físicos fora do M4 Pro**. Por isso a versão é identificada como **versão candidata** (ver CURRENT_STATE.md).
