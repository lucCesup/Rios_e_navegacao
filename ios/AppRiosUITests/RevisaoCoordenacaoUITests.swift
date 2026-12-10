import XCTest

/// Testes de interface da coordenação (pi3-be) para o card F3 · Setup do projeto.
/// Esperas ajustadas pela pi3-46 (ver Espera.swift), a pedido da coordenação.
final class RevisaoCoordenacaoUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    @MainActor private func abrir() {
        app = XCUIApplication()
        app.launchArguments = ["-viuBoasVindas", "YES", "-extratorDeExemplo", "-dadosDeExemplo"]
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: Espera.abertura))
    }

    @MainActor private func foto(_ nome: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = nome; a.lifetime = .keepAlways; add(a)
    }

    @MainActor func test1_mapaBuscarSaidasDaquiPreencheOrigem() {
        abrir()
        app.tabBars.buttons["Mapa"].tap()
        let icoaraci = app.buttons["Terminal Hidroviário de Icoaraci"].firstMatch
        XCTAssertTrue(icoaraci.waitForExistence(timeout: Espera.abertura), "faixa com o nome do terminal")
        var tentativas = 0
        let y = icoaraci.frame.midY / app.frame.height
        while icoaraci.frame.maxX > app.frame.width && tentativas < 8 {
            let de = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: y))
            de.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: y)))
            tentativas += 1
        }
        foto("faixa-rolada")
        icoaraci.tap()
        let buscar = app.buttons["Ver saídas"]
        XCTAssertTrue(buscar.waitForExistence(timeout: Espera.navegacao), "botão no painel do terminal")
        foto("folha-icoaraci")
        buscar.tap()
        XCTAssertTrue(app.staticTexts["Para onde vamos?"].waitForExistence(timeout: Espera.navegacao), "foi para a aba Buscar")
        XCTAssertTrue(app.staticTexts["Terminal Hidroviário de Icoaraci"].waitForExistence(timeout: Espera.navegacao), "origem preenchida com Icoaraci")
        XCTAssertFalse(app.sheets.firstMatch.exists)
        foto("busca-com-icoaraci")
    }

    @MainActor func test2_escolherOrigemComBuscaSemAcentoEDestinos() {
        abrir()
        app.tabBars.buttons["Buscar"].tap()
        let saindo = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Origem'")).firstMatch
        XCTAssertTrue(saindo.aparece())
        saindo.tap()
        let campo = app.searchFields.firstMatch
        if !campo.waitForExistence(timeout: Espera.navegacao) { app.collectionViews.firstMatch.swipeDown() }
        XCTAssertTrue(campo.aparece())
        campo.tap(); campo.typeText("camara")
        XCTAssertTrue(app.staticTexts["Porto de Camará"].waitForExistence(timeout: Espera.navegacao), "camara acha Camará")
        foto("busca-camara")
        campo.buttons.firstMatch.exists ? campo.buttons.firstMatch.tap() : ()
        if let t = campo.value as? String, !t.isEmpty, t != "Nome ou cidade" {
            campo.tap(); campo.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: t.count))
        }
        campo.typeText("manaus")
        let manaus = app.staticTexts["Porto de Manaus"]
        XCTAssertTrue(manaus.waitForExistence(timeout: Espera.navegacao))
        foto("busca-manaus")
        manaus.tap()
        XCTAssertTrue(app.staticTexts["Para onde vamos?"].waitForExistence(timeout: Espera.navegacao))
        app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Destino'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Qualquer destino"].waitForExistence(timeout: Espera.navegacao))
        XCTAssertTrue(app.buttons["Porto de Parintins"].aparece())
        XCTAssertTrue(app.buttons["Porto de Itacoatiara"].aparece())
        XCTAssertFalse(app.buttons["Porto do Careiro"].exists, "Careiro não tem rota saindo de Manaus")
        XCTAssertFalse(app.buttons["Terminal Hidroviário de Belém"].exists)
        foto("destinos-de-manaus")
    }

    @MainActor func test3_revisaoReconheceDestinoETextoNovo() {
        abrir()
        app.tabBars.buttons["Enviar horários"].tap()
        XCTAssertTrue(app.buttons["Usar quadro de exemplo"].aparece())
        app.buttons["Usar quadro de exemplo"].tap()
        let revisar = app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Revisar'")).firstMatch
        XCTAssertTrue(revisar.waitForExistence(timeout: Espera.abertura))
        revisar.tap()
        XCTAssertTrue(app.navigationBars["Revise os horários"].waitForExistence(timeout: Espera.abertura))
        app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Terminal' AND label CONTAINS 'Escolha'")).firstMatch.tap()
        let belem = app.buttons["Terminal Hidroviário de Belém"].firstMatch
        XCTAssertTrue(belem.waitForExistence(timeout: Espera.navegacao)); belem.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Porto de Camará'")).firstMatch.waitForExistence(timeout: Espera.navegacao), "Camará reconhecido")
        foto("revisao-belem")
        XCTAssertTrue(app.staticTexts["Destino não lido"].firstMatch.aparece())
        app.staticTexts["Destino não lido"].firstMatch.tap()
        let destino = app.textFields["Ex.: Camará"]
        XCTAssertTrue(destino.waitForExistence(timeout: Espera.navegacao))
        destino.tap(); destino.typeText("Maués")
        app.buttons["OK"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Destino ainda não cadastrado'")).firstMatch.waitForExistence(timeout: Espera.navegacao), "texto novo do item B")
        foto("revisao-maues")
    }
}
