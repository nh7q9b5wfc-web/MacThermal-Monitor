# MacThermal Monitor

Aplicação nativa para macOS que monitoriza, em tempo real e **apenas em modo de leitura**, as temperaturas dos componentes internos do Mac e a velocidade das ventoinhas. Funciona na barra de menus e numa janela com informação detalhada.

- **Versão:** 1.0.1 (versão candidata — ver [CURRENT_STATE.md](CURRENT_STATE.md))
- **Plataforma:** macOS 13 Ventura ou posterior · Universal Binary (arm64 + x86_64)
- **Idiomas:** Português de Portugal (principal) e inglês
- **Validado fisicamente em:** Mac mini M4 Pro (Mac16,11), macOS 27.2.1

![Ícone](Resources/Icons/AppIcon-1024.png)

## Funcionalidades

- Leituras reais do **SMC** (Intel e Apple Silicon) e dos serviços de temperatura **IOHID** (Apple Silicon), com catálogo de sensores por geração de chip (M1–M5, Intel).
- CPU (média, máximo, núcleos P e E), GPU, SoC, memória, SSD, bateria, módulo sem fios e outros sensores detetados.
- Ventoinhas: RPM atual, mínimo, máximo, alvo, modo, % do máximo, estatísticas e histórico; deteção correta de Mac sem ventoinhas.
- Barra de menus totalmente personalizável (ordem por arrastar, estilo compacto, cores, unidades, casas decimais).
- Painel de acesso rápido com mini-gráficos.
- Histórico em buffers circulares (1 min a 24 h), gráficos Swift Charts, comparação de sensores, exportação CSV.
- Alertas com histerese, duração mínima e intervalo entre notificações; estado térmico do macOS.
- Deteção de sensores duplicados, valores inválidos, dados desatualizados e recuperação automática de falhas.
- Funciona sem privilégios de administrador, sem rede, sem telemetria.

## Estrutura

| Caminho | Conteúdo |
|---|---|
| `MacThermalMonitor.xcodeproj` | Projeto Xcode (gerado a partir de `project.yml` com XcodeGen) |
| `App/` | Aplicação (AppKit + SwiftUI): barra de menus, janelas, preferências, alertas, diagnóstico, localização |
| `Packages/MacThermalKit/` | Pacote Swift: `MTCore`, `MTHardware`, `MTMonitoring`, `MTHistory`, `MTAlerts`, ferramenta `mtsensors` e testes |
| `Tests/AppTests/` | Testes da aplicação (XCTest) |
| `Tools/` | Gerador de ícones, fundo do DMG, `build_release.sh`, sonda de sensores |
| `Resources/Icons/` | Ícone (PNG 1024, ICNS) e glifo da barra de menus |
| `Docs/Research`, `Docs/Measurements` | Evidência da viabilidade e medições |
| `dist/` | App compilada, DMG e SHA-256 (não versionado) |

## Compilar

```bash
Tools/build_release.sh
```

Ver [BUILD_INSTRUCTIONS.md](BUILD_INSTRUCTIONS.md).

## Documentação

[USER_GUIDE.md](USER_GUIDE.md) · [INSTALLATION.md](INSTALLATION.md) · [ARCHITECTURE.md](ARCHITECTURE.md) · [SENSOR_DATABASE.md](SENSOR_DATABASE.md) · [COMPATIBILITY.md](COMPATIBILITY.md) · [SECURITY.md](SECURITY.md) · [TEST_REPORT.md](TEST_REPORT.md) · [PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md) · [KNOWN_ISSUES.md](KNOWN_ISSUES.md) · [RELEASE_NOTES.md](RELEASE_NOTES.md)

## Distribuição

Assinatura *ad hoc* com hardened runtime. **Não notarizado** (não existe certificado Developer ID neste ambiente). Ver [INSTALLATION.md](INSTALLATION.md).

## Licença

Distribuído sob a [licença MIT](LICENSE). Avisos de terceiros em [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
