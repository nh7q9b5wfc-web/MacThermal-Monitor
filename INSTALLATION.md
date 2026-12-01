# Instalação — MacThermal Monitor 1.0.1

## Requisitos
- macOS 13 Ventura ou posterior.
- Mac com Apple Silicon (nativo arm64) ou Intel (nativo x86_64). Não precisa de Rosetta 2.
- Não precisa de privilégios de administrador para usar a app (copiar para /Applications pode pedir a palavra-passe se a conta não for de administrador).

## Instalar

1. Verifique a integridade (opcional):
   ```bash
   shasum -a 256 -c MacThermal_Monitor_v1.0.1_Universal.dmg.sha256
   ```
2. Abra `MacThermal_Monitor_v1.0.1_Universal.dmg`.
3. Arraste **MacThermal Monitor** para **Aplicações**.
4. Ejete o disco e abra a app a partir de Aplicações.

## Aviso do Gatekeeper (outros computadores)

A app tem **assinatura ad hoc e não está notarizada**. No Mac onde foi compilada abre normalmente. Num Mac diferente, depois de descarregada, o macOS bloqueia a primeira abertura. Para autorizar **apenas esta app**:

1. Tente abrir a app uma vez.
2. **Definições do Sistema › Privacidade e segurança › Segurança › Abrir mesmo assim**.
3. Confirme com a palavra-passe ou o Touch ID.

Não desative o Gatekeeper nem o SIP.

## Primeiro arranque

- O ícone aparece na barra de menus e a janela principal abre.
- Para arrancar com o macOS: **Preferências › Geral › Iniciar automaticamente com o macOS**. O sistema pode pedir aprovação em **Definições do Sistema › Geral › Itens de início de sessão**.
- As notificações só são pedidas quando ativar os alertas por notificação.

## Atualizar

Termine a app e substitua-a na pasta Aplicações. As preferências e o histórico guardado mantêm-se.

## Desinstalar

Ver [USER_GUIDE.md](USER_GUIDE.md), secção 10.
