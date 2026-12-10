import XCTest

/// Fluxos de toque do card F3 · Mapa dos terminais com MapKit.
/// A posição do usuário é fixada com `-localizacao`, sem pedir permissão de verdade.
final class MapaUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    @MainActor private func abrirMapa(localizacao: String? = nil) {
        app = XCUIApplication()
        app.launchArguments = ["-viuBoasVindas", "YES", "-extratorDeExemplo", "-dadosDeExemplo", "-agora", "2026-10-21T10:15:00-03:00"] + (localizacao.map { ["-localizacao", $0] } ?? [])
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Mapa"].waitForExistence(timeout: Espera.abertura))
        app.tabBars.buttons["Mapa"].tap()
        XCTAssertTrue(app.buttons["Terminal Hidroviário de Belém"].waitForExistence(timeout: Espera.abertura), "faixa de Belém")
    }

    @MainActor private func foto(_ nome: String) {
        let anexo = XCTAttachment(screenshot: app.screenshot())
        anexo.name = nome
        anexo.lifetime = .keepAlways
        add(anexo)
    }

    @MainActor func test1_pertoDeMimVaiParaManausEOrdenaPorDistancia() {
        // Ao lado do Porto de Manaus.
        abrirMapa(localizacao: "-3.1370,-60.0240")
        app.buttons["Perto de mim"].tap()

        let manaus = app.buttons["Porto de Manaus"]
        XCTAssertTrue(manaus.waitForExistence(timeout: Espera.navegacao), "a faixa mudou para Manaus")
        XCTAssertTrue(app.buttons["Manaus"].isSelected, "o seletor de região foi para Manaus")
        let ceasa = app.buttons["Porto da Ceasa"]
        XCTAssertTrue(ceasa.aparece())
        XCTAssertLessThan(manaus.frame.minX, ceasa.frame.minX, "o mais perto vem primeiro")
        XCTAssertTrue((manaus.value as? String)?.contains("m") == true, "mostra a distância")
        foto("perto-de-mim-manaus")

        manaus.tap()
        XCTAssertTrue(app.buttons["Ver saídas"].waitForExistence(timeout: Espera.navegacao), "abre o painel do terminal")
        foto("folha-porto-de-manaus")
    }

    @MainActor func test2_regiaoSemLocalizacaoEmOrdemAlfabetica() {
        abrirMapa()
        XCTAssertTrue(app.buttons["Belém"].isSelected)
        app.buttons["Manaus"].tap()
        let ceasa = app.buttons["Porto da Ceasa"]
        XCTAssertTrue(ceasa.waitForExistence(timeout: Espera.navegacao))
        XCTAssertLessThan(ceasa.frame.minX, app.buttons["Porto de Manaus"].frame.minX, "sem localização, por nome")
        foto("manaus-por-nome")
    }

    @MainActor func test3_condicoesMostramAtribuicaoEEstacaoDeMare() {
        abrirMapa()
        app.buttons["Porto de Camará"].tap()
        let condicao = app.buttons["Condições"]
        XCTAssertTrue(condicao.waitForExistence(timeout: Espera.navegacao))
        condicao.tap()
        let estacao = app.staticTexts["Maré de referência: Ilha do Mosqueiro."]
        let lista = app.scrollViews.firstMatch
        XCTAssertTrue(lista.aparece())
        for _ in 0..<6 where !estacao.waitForExistence(timeout: 2) { lista.swipeUp() }
        XCTAssertTrue(estacao.exists, "estação de maré do Camará")
        XCTAssertTrue(app.links["Dados de clima: Open-Meteo.com"].exists || app.buttons["Dados de clima: Open-Meteo.com"].exists,
                      "atribuição do Open-Meteo")
        XCTAssertTrue(app.staticTexts["Marés: Marinha do Brasil (previsão)"].aparece())
        foto("condicoes-camara-atribuicao")
    }
}
