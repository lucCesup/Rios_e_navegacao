# App Rios e Navegação: iOS

App em SwiftUI, iOS 26 ou mais novo. Os dados vêm de um mock que segue `docs/api-contract.md` (v0.3) e repete o seed do backend (`backend/app/seed.py`): mesmos ids, horários e casos. A API real entra no card F3 · Integração com a API.

## Compilar e testar

O projeto é gerado pelo [XcodeGen](https://github.com/yonaskolb/XcodeGen) a partir de `project.yml`. O `AppRios.xcodeproj` já está gerado; só rode `xcodegen generate` depois de criar ou mover arquivos.

```sh
cd ios
xcodebuild -project AppRios.xcodeproj -scheme AppRios \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -derivedDataPath build test
```

Isso roda os testes unitários (`AppRiosTests`, Swift Testing, menos de 1 s) e os de interface (`AppRiosUITests`, XCUITest, cerca de 2 min). Para rodar só os unitários, acrescente `-only-testing:AppRiosTests`.

O app compilado fica em `build/Build/Products/Debug-iphonesimulator/AppRios.app`.

## Abrir uma tela direto (só em Debug)

```sh
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/AppRios.app
xcrun simctl launch booted br.edu.pi3.AppRios -vitrine revisao
```

Telas: `boasvindas`, `busca`, `escolher`, `resultados`, `manaus` (Parintins → Manaus no domingo, chega na segunda), `detalhe`, `condicoes`, `mapa`, `enviar`, `processando`, `revisao`, `enviado`, `confirmar`, `favoritos`, `perfil`. Sem `-vitrine`, o app abre normalmente nas abas.

Para fixar a hora do app (afeta "próxima", "já saiu" e "a partir de agora"), acrescente `-agora 2026-10-21T22:00:00-03:00`. Funciona com ou sem `-vitrine`; os testes de interface usam isso.

A tela de boas-vindas aparece só na primeira abertura (`@AppStorage("viuBoasVindas")`). Para pular, acrescente `-viuBoasVindas YES`; para vê-la de novo, `-viuBoasVindas NO`. Os testes de interface passam `YES`.

Para usar o resultado fixo do mock no lugar da leitura real do quadro, acrescente `-extratorDeExemplo` (só em Debug; os testes de interface passam esse argumento).

## Leitura do quadro de horários

O extrator padrão (`ExtratorNoAparelho`) faz o OCR com o Vision (`RecognizeTextRequest`) e organiza o texto com o Foundation Models (geração guiada). Se o aparelho não tem o modelo, ou ele falha, a leitura cai para `LeituraPorRegras` (porte do `ExtratorRegras` do backend) e a revisão mostra um aviso. Em "Usar quadro de exemplo", o app desenha o quadro e passa pelo mesmo OCR.

## Organização

| Pasta | O quê |
|---|---|
| `AppRios/Modelos` | Objetos do contrato da API (Terminal, Rota, Horario, Saida, Condicao, Contribuicao) |
| `AppRios/Logica` | Regras puras e testadas: próxima saída, revisão dos horários lidos, formatos |
| `AppRios/Dados` | Protocolo `HorariosRepository`, mock, dados de exemplo e a simulação da API |
| `AppRios/Telas` | SwiftUI, uma pasta por fluxo |
| `AppRiosTests` | Testes unitários (Swift Testing) |
| `AppRiosUITests` | Testes de interface (XCUITest), com os da coordenação em `RevisaoCoordenacaoUITests.swift` |
