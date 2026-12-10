import XCTest

/// Tempos de espera dos testes de interface. Generosos de propósito: neste Mac, com outras
/// sessões trabalhando, o primeiro lançamento depois de ligar o simulador passa de um minuto,
/// e qualquer toque pode demorar. Esperar mais não deixa a rodada mais lenta quando passa —
/// só adia a falha quando algo está mesmo quebrado.
enum Espera {
    /// Abrir o app ou trocar de aba.
    static let abertura: TimeInterval = 60
    /// Abrir uma tela, folha ou resultado depois de um toque.
    static let navegacao: TimeInterval = 40
}

extension XCUIElement {
    /// Espera o elemento aparecer, com o tempo de navegação.
    func aparece(_ tempo: TimeInterval = Espera.navegacao) -> Bool {
        waitForExistence(timeout: tempo)
    }
}
