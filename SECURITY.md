# Segurança e privacidade — MacThermal Monitor 1.0.0

## Garantias

| Requisito | Estado | Como é garantido |
|---|---|---|
| Só leitura do hardware | ✅ | `SMCConnection` só envia os seletores 5 (ler), 8 (chave por índice) e 9 (informação). O seletor de escrita (6) não existe no código. As chaves de controlo das ventoinhas (`F%dMd`, `F%dTg`, `Ftst`, `FS! `) nunca são escritas. |
| Sem privilégios de administrador | ✅ | O user client `AppleSMC` e o `IOHIDEventSystemClient` são acessíveis a utilizadores normais. Não há *helper* privilegiado, `sudo`, `SMJobBless` nem `AuthorizationServices`. |
| Sem rede | ✅ | Nenhuma API de rede é usada (sem `URLSession`, sockets ou WebKit). A app não tem a entitlement `network.client` — irrelevante sem sandbox, mas não há código de rede. |
| Sem telemetria, contas ou publicidade | ✅ | Não existe nenhum destes componentes. |
| Dados pessoais | ✅ | Não são recolhidos. O relatório de diagnóstico exclui número de série, UUID de hardware e nome de utilizador. |
| SIP / Gatekeeper | ✅ | Não são desativados nem contornados. Não são modificados ficheiros protegidos. |
| Hardened runtime | ✅ | Ativo (`flags=0x10002(adhoc,runtime)`). Sem *entitlements* de exceção. |

## Interfaces não documentadas

| Interface | Uso | Isolamento e proteção |
|---|---|---|
| AppleSMC user client (`IOConnectCallStructMethod`, seletor 2) | Leitura de temperaturas e ventoinhas | `MTHardware/PrivateAPI/SMCConnection.swift`. Estrutura de 80 bytes verificada por teste. Erros → «Falha de comunicação», recuperação com espera exponencial. |
| `IOHIDEventSystemClient*`, `IOHIDServiceClientCopyEvent`, `IOHIDEventGetFloatValue` | Sensores de temperatura com nome Apple (arm64) | `MTHardware/PrivateAPI/HIDTemperatureSensors.swift`. Símbolos resolvidos com `dlsym`; se faltarem, o fornecedor fica «Indisponível» sem afetar o resto. |

Uma atualização do macOS que altere estas interfaces resulta em sensores indisponíveis, **nunca** no encerramento da app.

## App Sandbox

A app **não** usa App Sandbox: o sandbox impede `IOServiceOpen` no `AppleSMC`. Por isso, não pode ser distribuída na Mac App Store. Em contrapartida, não pede qualquer permissão de privacidade (câmara, ficheiros, contactos, etc.); os únicos ficheiros escritos são:

- preferências: `~/Library/Preferences/pt.macthermalmonitor.app.plist`;
- histórico (opcional): `~/Library/Application Support/MacThermal Monitor/history.plist`;
- ficheiros exportados pelo utilizador através de um painel de gravação.

## Permissões do sistema pedidas

| Permissão | Quando | Obrigatória? |
|---|---|---|
| Notificações | Só ao ativar «Notificações do macOS» nos alertas | Não |
| Item de início de sessão (SMAppService) | Só ao ativar «Iniciar automaticamente» | Não |

## Assinatura e distribuição

- Assinatura **ad hoc** (`codesign -s -`) com hardened runtime.
- **Não notarizada**: não há certificado *Developer ID Application* disponível (apenas «Apple Development»). O `spctl --assess` rejeita a app, como esperado.
- Para distribuição pública é necessário: certificado Developer ID, `codesign --options runtime --timestamp`, `notarytool submit --wait` e `stapler staple` (ver BUILD_INSTRUCTIONS.md).

## Auditoria rápida

```bash
grep -rn "data8 = Selector" Packages/MacThermalKit/Sources   # apenas readKey/keyFromIndex/keyInfo
grep -rnE "URLSession|NWConnection|socket\(" App Packages/MacThermalKit/Sources   # sem resultados
```

## Reporte de vulnerabilidades

Projeto de uso pessoal. Problemas podem ser registados localmente em KNOWN_ISSUES.md.
