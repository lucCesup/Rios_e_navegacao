import XCTest

/// Fluxos de toque do card F3 · Tela de busca e lista de horários.
/// A hora é fixada com `-agora` para os testes não dependerem do relógio.
final class BuscaUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    /// Abre o app numa quarta-feira (21/10/2026) na hora pedida de Belém e busca as saídas do Terminal de Belém.
    @MainActor private func buscarSaidasDeBelem(as hora: String) {
        app = XCUIApplication()
        app.launchArguments = ["-viuBoasVindas", "YES", "-extratorDeExemplo", "-dadosDeExemplo", "-agora", "2026-10-21T\(hora):00-03:00"]
        app.launch()
        let buscar = app.buttons["Buscar saídas"]
        XCTAssertTrue(buscar.waitForExistence(timeout: Espera.abertura))
        XCTAssertTrue(app.staticTexts["Terminal Hidroviário de Belém"].waitForExistence(timeout: Espera.navegacao), "origem padrão é Belém")
        buscar.tap()
        XCTAssertTrue(app.buttons["Hoje 21"].waitForExistence(timeout: Espera.navegacao), "a barra de dias começa em hoje")
    }

    @MainActor private func foto(_ nome: String) {
        let anexo = XCTAttachment(screenshot: app.screenshot())
        anexo.name = nome
        anexo.lifetime = .keepAlways
        add(anexo)
    }

    @MainActor func test1_aPartirDeAgoraEscondeAsQueJaSairam() {
        buscarSaidasDeBelem(as: "10:15")
        // Belém às 10:15 de uma quarta: a próxima é a lancha do Arapari às 12:00.
        XCTAssertTrue(app.staticTexts["12:00"].waitForExistence(timeout: Espera.navegacao))
        XCTAssertTrue(app.staticTexts["Próxima"].aparece())
        XCTAssertFalse(app.staticTexts["06:30"].exists, "saídas da manhã ficam de fora")
        XCTAssertFalse(app.staticTexts["Já saiu"].exists)
        foto("a-partir-de-agora")

        app.buttons["Dia inteiro"].tap()
        XCTAssertTrue(app.staticTexts["Já saiu"].waitForExistence(timeout: Espera.navegacao), "o dia inteiro mostra as que já saíram")
        XCTAssertTrue(app.staticTexts["Próxima"].aparece())
        foto("dia-inteiro")
    }

    @MainActor func test2_filtraPorDestino() {
        buscarSaidasDeBelem(as: "10:15")
        let camara = app.buttons["Porto de Camará"].firstMatch
        XCTAssertTrue(camara.waitForExistence(timeout: Espera.navegacao), "chip de destino")
        camara.tap()
        XCTAssertTrue(app.staticTexts["1 saída"].waitForExistence(timeout: Espera.navegacao), "só a lancha das 14:00 para o Camará")
        XCTAssertFalse(app.staticTexts["Terminal do Arapari"].exists)
        foto("filtro-camara")
        app.buttons["Todos os destinos"].tap()
        XCTAssertTrue(app.staticTexts["4 saídas"].waitForExistence(timeout: Espera.navegacao))
    }

    @MainActor func test3_restoDoDiaVazioLevaParaAmanha() {
        buscarSaidasDeBelem(as: "22:00")
        XCTAssertTrue(app.staticTexts["Nenhuma saída pelo resto do dia"].waitForExistence(timeout: Espera.navegacao))
        XCTAssertFalse(app.buttons["Qua 20"].exists, "não oferece dias antes de hoje")
        foto("resto-do-dia")

        app.buttons["Ver amanhã"].tap()
        let amanha = app.buttons["Qui 22"]
        XCTAssertTrue(amanha.waitForExistence(timeout: Espera.navegacao) && amanha.isSelected, "a ficha de amanhã fica escolhida")
        XCTAssertTrue(app.staticTexts["07:00"].waitForExistence(timeout: Espera.navegacao), "quinta: primeira lancha para o Arapari")
        XCTAssertFalse(app.buttons["Dia inteiro"].exists, "a escolha de janela só aparece hoje")
        XCTAssertTrue(app.buttons["Hoje 21"].aparece(), "dá para voltar para hoje pela ficha")
        foto("amanha")

        app.buttons["Hoje 21"].tap()
        XCTAssertTrue(app.staticTexts["Nenhuma saída pelo resto do dia"].waitForExistence(timeout: Espera.navegacao))
    }
}
