import Foundation
import Testing
@testable import AppRios

@MainActor
@Suite("Minhas contribuições")
struct MinhasContribuicoesTests {
    private func defaultsLimpo() -> UserDefaults {
        let defaults = UserDefaults(suiteName: "testes-minhas-\(UUID().uuidString)")!
        defaults.removePersistentDomain(forName: defaults.description)
        return defaults
    }

    /// Uma contribuição como a API devolveria, com `n` horários para Camará.
    private func contribuicao(id: Int, horarios n: Int = 2, em data: Date = .now) -> Contribuicao {
        let item = ItemContribuido(
            destinoTexto: "Camará", destino: DadosDeExemplo.camara, horaSaida: HorarioDoDia(texto: "08:00")!,
            diasSemana: [], embarcacaoTexto: nil, precoCentavos: nil
        )
        return Contribuicao(
            id: id, terminal: DadosDeExemplo.belem, metodoExtracao: .manual, status: .pendente, enviadaEm: data,
            confirmacoes: 0, confirmacoesNecessarias: 2, minha: true, jaConfirmei: false,
            itens: Array(repeating: item, count: n)
        )
    }

    @Test func `começa vazio`() {
        let minhas = MinhasContribuicoes(defaults: defaultsLimpo())
        #expect(minhas.quadrosEnviados == 0)
        #expect(minhas.horariosEnviados == 0)
        #expect(minhas.confirmacoesFeitas == 0)
        #expect(minhas.colaboradorDesde == nil)
    }

    @Test func `registrar envio e confirmação muda os números`() {
        let minhas = MinhasContribuicoes(defaults: defaultsLimpo())
        minhas.registrarEnvio(contribuicao(id: 1, horarios: 2))
        minhas.registrarEnvio(contribuicao(id: 2, horarios: 3))
        minhas.registrarConfirmacao()
        #expect(minhas.quadrosEnviados == 2)
        #expect(minhas.horariosEnviados == 5)
        #expect(minhas.confirmacoesFeitas == 1)
        #expect(minhas.envios[0].origem == "Belém")
        #expect(minhas.envios[0].destinos == "Camará")
    }

    @Test func `as últimas são as 3 mais recentes`() {
        let minhas = MinhasContribuicoes(defaults: defaultsLimpo())
        for id in 1...4 { minhas.registrarEnvio(contribuicao(id: id)) }
        #expect(minhas.ultimas.map(\.id) == [4, 3, 2])
    }

    @Test func `colaborador desde o primeiro envio ou confirmação`() {
        let minhas = MinhasContribuicoes(defaults: defaultsLimpo())
        let antes = Date(timeIntervalSince1970: 1_000_000)
        let depois = antes.addingTimeInterval(86_400)
        minhas.registrarConfirmacao(em: depois)
        #expect(minhas.colaboradorDesde == depois)
        minhas.registrarEnvio(contribuicao(id: 1, em: antes))
        #expect(minhas.colaboradorDesde == antes)
    }

    @Test func `continua guardado depois de fechar o app`() {
        let defaults = defaultsLimpo()
        let minhas = MinhasContribuicoes(defaults: defaults)
        minhas.registrarEnvio(contribuicao(id: 7))
        minhas.registrarConfirmacao()
        minhas.atualizarStatus(.confirmada, de: 7)

        let reaberto = MinhasContribuicoes(defaults: defaults)
        #expect(reaberto.envios.map(\.id) == [7])
        #expect(reaberto.envios[0].status == .confirmada)
        #expect(reaberto.confirmacoesFeitas == 1)
    }
}
