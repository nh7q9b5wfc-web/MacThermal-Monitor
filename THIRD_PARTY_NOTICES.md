# Avisos de terceiros — MacThermal Monitor 1.0.0

O MacThermal Monitor é distribuído sob a licença MIT (ver `LICENSE`). Este documento lista as referências e componentes de terceiros.

## Código de terceiros incorporado

**Nenhum.** A aplicação usa apenas frameworks da Apple (Foundation, AppKit, SwiftUI, Swift Charts, IOKit, UserNotifications, ServiceManagement, Combine). Não há dependências do Swift Package Manager externas.

## Referências técnicas consultadas (sem cópia de código)

### Stats — https://github.com/exelban/stats
- Licença: **MIT License** — Copyright (c) 2019 Serhiy Mytrovtsiy
- Utilização: consulta das **listas factuais** de chaves SMC de temperatura por geração de chip (M1–M5) e dos nomes dos serviços de temperatura IOHID, usadas como catálogo de referência em `SensorCatalog.swift`. As listas foram reescritas, reorganizadas e, no caso do M4 Pro, validadas e corrigidas com medições próprias. A implementação (comunicação com o SMC, motor, histórico, interface) é original.
- Embora não tenha sido copiado código, a atribuição é feita por boa prática. Texto da licença MIT:

```
MIT License

Copyright (c) 2019 Serhiy Mytrovtsiy

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### VirtualSMC — https://github.com/acidanthera/VirtualSMC
- Documento `Docs/SMCSensorKeys.txt` citado como referência pública da nomenclatura das chaves SMC Intel. Nenhum código utilizado.

### Linux `applesmc` (kernel.org)
- Referência pública do formato da estrutura de parâmetros do SMC. Nenhum código utilizado.

## Ferramentas de desenvolvimento (não incluídas no produto)

- **XcodeGen** (MIT) — geração do `.xcodeproj` a partir de `project.yml`. Já estava instalado no ambiente; não é necessário para compilar o projeto existente.

## Recursos gráficos

O ícone da aplicação, o glifo da barra de menus e o fundo do DMG foram desenhados de raiz em código (`Tools/IconGenerator`, `Tools/DMG`). Os ícones de interface usam **SF Symbols** da Apple, nos termos da licença do SDK.
