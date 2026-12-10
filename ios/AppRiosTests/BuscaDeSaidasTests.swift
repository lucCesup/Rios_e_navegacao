import Foundation
import Testing
@testable import AppRios

/// Fixtures pequenas: A e B em Belém (-03), C em Manaus (-04).
enum Fixtures {
    static let a = Terminal(id: 1, nome: "Alfa", cidade: "A", uf: "PA", latitude: 0, longitude: 0, fusoHorario: "America/Belem")
    static let b = Terminal(id: 2, nome: "Bravo", cidade: "B", uf: "PA", latitude: 1, longitude: 1, fusoHorario: "America/Belem")
    static let c = Terminal(id: 3, nome: "Charlie", cidade: "C", uf: "AM", latitude: 2, longitude: 2, fusoHorario: "America/Manaus")

    static let rotas = [
        Rota(id: 10, origem: a, destino: b, duracaoEstimadaMin: 60),
        Rota(id: 11, origem: b, destino: a, duracaoEstimadaMin: 60),
        Rota(id: 12, origem: a, destino: c, duracaoEstimadaMin: nil),
        Rota(id: 13, origem: c, destino: a, duracaoEstimadaMin: 1200),
        Rota(id: 14, origem: b, destino: c, duracaoEstimadaMin: 30, ativa: false),
    ]

    static func horario(_ id: Int, _ hora: Int, _ minuto: Int = 0, _ dias: Set<DiaDaSemana>, duracao: Int? = nil) -> Horario {
        Horario(id: id, horaSaida: HorarioDoDia(hora, minuto), diasSemana: dias, embarcacao: nil, precoCentavos: nil,
                observacao: nil, fonte: .oficial, confirmacoes: nil, duracaoEstimadaMin: duracao, atualizadoEm: .distantPast)
    }

    static let horarios: [Rota.ID: [Horario]] = [
        10: [horario(1, 14, 0, DiaDaSemana.todos), horario(2, 7, 0, DiaDaSemana.uteis, duracao: 45)],
        11: [horario(3, 10, 0, DiaDaSemana.todos)],
        12: [horario(4, 9, 0, [.quarta]), horario(5, 8, 0, [.sabado])],
        13: [horario(6, 18, 0, [.quarta])],
        14: [horario(7, 6, 0, DiaDaSemana.todos)],
    ]

    /// Dia 21/10/2026 (quarta-feira) no fuso pedido.
    static func quarta(_ hora: Int, _ minuto: Int = 0, fuso: String = "America/Belem") -> Date {
        Calendar.travessias(fuso: fuso).date(from: DateComponents(year: 2026, month: 10, day: 21, hour: hora, minute: minuto))!
    }
}

struct SimuladorDaAPITests {
    func buscar(_ consulta: ConsultaDeSaidas) -> [Saida] {
        SimuladorDaAPI.saidas(horarios: Fixtures.horarios, rotas: Fixtures.rotas, consulta: consulta)
    }

    @Test func `filtra pela origem e pelo dia, em ordem de partida`() {
        let saidas = buscar(ConsultaDeSaidas(origemID: 1, destinoID: nil, data: Fixtures.quarta(6)))
        #expect(saidas.map(\.horarioID) == [2, 4, 1])
    }

    @Test func `filtra pelo destino e pela hora mínima`() {
        #expect(buscar(ConsultaDeSaidas(origemID: 1, destinoID: 3, data: Fixtures.quarta(6))).map(\.horarioID) == [4])
        #expect(buscar(ConsultaDeSaidas(origemID: 1, destinoID: nil, data: Fixtures.quarta(6), aPartirDe: HorarioDoDia(9, 0)))
            .map(\.horarioID) == [4, 1])
    }

    @Test func `no sábado só aparecem as saídas que operam no sábado`() {
        let sabado = Calendar.travessias.date(from: DateComponents(year: 2026, month: 10, day: 24, hour: 6))!
        #expect(buscar(ConsultaDeSaidas(origemID: 1, destinoID: nil, data: sabado)).map(\.horarioID) == [5, 1])
    }

    @Test func `ignora rotas inativas`() {
        #expect(buscar(ConsultaDeSaidas(origemID: 2, destinoID: nil, data: Fixtures.quarta(6))).map(\.horarioID) == [3])
    }

    @Test func `usa a duração da saída antes da duração da rota`() throws {
        let saidas = buscar(ConsultaDeSaidas(origemID: 1, destinoID: 2, data: Fixtures.quarta(6)))
        let sete = try #require(saidas.first { $0.horarioID == 2 })
        let quatorze = try #require(saidas.first { $0.horarioID == 1 })
        #expect(sete.duracaoMin == 45)
        #expect(sete.chegadaEstimadaEm == Fixtures.quarta(7, 45))
        #expect(quatorze.duracaoMin == 60)
    }

    @Test func `rota sem duração não tem chegada estimada`() throws {
        let saida = try #require(buscar(ConsultaDeSaidas(origemID: 1, destinoID: 3, data: Fixtures.quarta(6))).first)
        #expect(saida.chegadaEstimadaEm == nil)
    }

    @Test func `partida usa o fuso do terminal de origem`() throws {
        let saida = try #require(buscar(ConsultaDeSaidas(origemID: 3, destinoID: nil, data: Fixtures.quarta(12, fuso: "America/Manaus"))).first)
        #expect(saida.partidaEm == Fixtures.quarta(18, fuso: "America/Manaus"))
        #expect(saida.partidaEm == ISO8601DateFormatter().date(from: "2026-10-21T22:00:00Z"))
    }

    @Test func `confirmar soma uma confirmação e fecha com 2`() throws {
        var contribuicao = DadosDeExemplo.contribuicoesPendentes(agora: .now).first { $0.id == 2 }!
        #expect(contribuicao.confirmacoes == 1)
        contribuicao = try SimuladorDaAPI.confirmar(contribuicao)
        #expect(contribuicao.confirmacoes == 2)
        #expect(contribuicao.jaConfirmei)
        #expect(contribuicao.status == .confirmada)
    }

    @Test func `não deixa confirmar duas vezes nem a própria contribuição`() throws {
        func contribuicao(minha: Bool, jaConfirmei: Bool, status: StatusDaContribuicao = .pendente) -> Contribuicao {
            Contribuicao(id: 1, terminal: Fixtures.a, metodoExtracao: .manual, status: status, enviadaEm: .now,
                         confirmacoes: 1, confirmacoesNecessarias: 2, minha: minha, jaConfirmei: jaConfirmei, itens: [])
        }
        #expect(throws: ErroDaAPI.conflito) { try SimuladorDaAPI.confirmar(contribuicao(minha: false, jaConfirmei: true)) }
        #expect(throws: ErroDaAPI.conflito) { try SimuladorDaAPI.confirmar(contribuicao(minha: true, jaConfirmei: false)) }
        #expect(throws: ErroDaAPI.conflito) {
            try SimuladorDaAPI.confirmar(contribuicao(minha: false, jaConfirmei: false, status: .confirmada))
        }
    }
}

struct BuscaDeSaidasTests {
    let saidas = SimuladorDaAPI.saidas(
        horarios: Fixtures.horarios, rotas: Fixtures.rotas,
        consulta: ConsultaDeSaidas(origemID: 1, destinoID: nil, data: Fixtures.quarta(6))
    )

    @Test func `próxima saída é a primeira que ainda não partiu`() {
        #expect(BuscaDeSaidas.proximaSaida(em: saidas, agora: Fixtures.quarta(8, 30)) == saidas[1].id)
        #expect(BuscaDeSaidas.proximaSaida(em: saidas, agora: Fixtures.quarta(9, 0)) == saidas[1].id)
        #expect(BuscaDeSaidas.proximaSaida(em: saidas, agora: Fixtures.quarta(15)) == nil)
    }

    @Test func `num dia futuro não há próxima nem saída que já saiu`() {
        let ontem = Calendar.travessias.date(byAdding: .day, value: -1, to: Fixtures.quarta(23))!
        let proxima = BuscaDeSaidas.proximaSaida(em: saidas, agora: ontem)
        #expect(proxima == nil)
        #expect(saidas.map { BuscaDeSaidas.status(de: $0, proximaID: proxima, agora: ontem) } == [.normal, .normal, .normal])
    }

    @Test func `marca as que já saíram e a próxima`() {
        let agora = Fixtures.quarta(10)
        let proxima = BuscaDeSaidas.proximaSaida(em: saidas, agora: agora)
        #expect(saidas.map { BuscaDeSaidas.status(de: $0, proximaID: proxima, agora: agora) } == [.jaSaiu, .jaSaiu, .proxima])
    }

    @Test func `horários de um dia da semana vêm ordenados`() {
        let daRota = Fixtures.horarios[10]!
        #expect(BuscaDeSaidas.horarios(daRota, noDia: .segunda).map(\.id) == [2, 1])
        #expect(BuscaDeSaidas.horarios(daRota, noDia: .domingo).map(\.id) == [1])
    }

    @Test func `origens e destinos não se repetem e vêm em ordem alfabética`() {
        #expect(BuscaDeSaidas.origens(rotas: Fixtures.rotas).map(\.id) == [1, 2, 3])
        #expect(BuscaDeSaidas.destinos(partindoDe: 1, rotas: Fixtures.rotas).map(\.id) == [2, 3])
        #expect(BuscaDeSaidas.destinos(partindoDe: 99, rotas: Fixtures.rotas).isEmpty)
    }

    @Test func `ida e volta viram um único trecho no mapa`() {
        #expect(Set(BuscaDeSaidas.trechos(rotas: Fixtures.rotas).map(\.id)) == ["1|2", "1|3", "2|3"])
    }
}

struct CondicaoRotaTests {
    func condicao(_ nivel: NivelDaCondicao) -> Condicao {
        Condicao(terminalID: 1, data: .now, classificacao: nivel, chuvaMm: nil, probabilidadeChuvaPct: nil, ventoKmh: nil,
                 rajadaKmh: nil, mareMaxM: nil, mareMinM: nil, mares: nil, resumo: "", calculadoEm: .now)
    }

    @Test func `vale a pior das duas pontas`() {
        #expect(CondicaoRota(origem: condicao(.tranquila), destino: condicao(.agitada)).classificacao == .agitada)
        #expect(CondicaoRota(origem: condicao(.atencao), destino: condicao(.tranquila)).classificacao == .atencao)
    }

    @Test func `com uma ponta só, vale a dela; sem nenhuma, nil`() {
        #expect(CondicaoRota(origem: nil, destino: condicao(.atencao)).classificacao == .atencao)
        #expect(CondicaoRota(origem: nil, destino: nil).classificacao == nil)
    }
}

struct ListaDeTerminaisTests {
    @Test func `filtra por nome ou cidade sem ligar para acento`() {
        let terminais = DadosDeExemplo.terminais
        #expect(ListaDeTerminais.filtrar(terminais, texto: "camara").map(\.id) == [3])
        #expect(ListaDeTerminais.filtrar(terminais, texto: "BELEM").map(\.id) == [1, 2, 4])
        #expect(ListaDeTerminais.filtrar(terminais, texto: "  ").count == terminais.count)
        #expect(ListaDeTerminais.filtrar(terminais, texto: "xyz").isEmpty)
    }

    @Test func `agrupa por cidade, em ordem de cidade e nome`() {
        let grupos = ListaDeTerminais.agrupadosPorCidade(DadosDeExemplo.terminais)
        #expect(grupos.map(\.cidade) == ["Barcarena", "Belém", "Careiro da Várzea", "Itacoatiara", "Manaus", "Parintins", "Salvaterra"])
        #expect(grupos.first { $0.cidade == "Belém" }?.terminais.map(\.id) == [1, 2, 4])
        #expect(grupos.first { $0.cidade == "Manaus" }?.terminais.map(\.nome) == ["Porto da Ceasa", "Porto de Manaus"])
    }
}

struct JanelaDaBuscaTests {
    let belem = DadosDeExemplo.belem

    @Test func `hoje a partir de agora manda a hora local da origem`() {
        let consulta = BuscaDeSaidas.consulta(origem: belem, destinoID: 3, data: Fixtures.quarta(6),
                                              janela: .aPartirDeAgora, agora: Fixtures.quarta(10, 25))
        #expect(consulta.aPartirDe == HorarioDoDia(10, 25))
        #expect(consulta.destinoID == 3)
        #expect(BuscaDeSaidas.motivoDoVazio(consulta) == .nenhumaNoRestoDoDia)
    }

    @Test func `usa o fuso da origem para a hora mínima`() {
        // 10:25 em Belém = 09:25 em Manaus.
        let consulta = BuscaDeSaidas.consulta(origem: DadosDeExemplo.manaus, destinoID: nil, data: Fixtures.quarta(6),
                                              janela: .aPartirDeAgora, agora: Fixtures.quarta(10, 25))
        #expect(consulta.aPartirDe == HorarioDoDia(9, 25))
    }

    @Test func `dia inteiro ou outra data não mandam hora mínima`() {
        let diaInteiro = BuscaDeSaidas.consulta(origem: belem, destinoID: nil, data: Fixtures.quarta(6),
                                                janela: .diaInteiro, agora: Fixtures.quarta(10))
        let amanha = BuscaDeSaidas.consulta(origem: belem, destinoID: nil,
                                            data: Calendar.travessias.date(byAdding: .day, value: 1, to: Fixtures.quarta(6))!,
                                            janela: .aPartirDeAgora, agora: Fixtures.quarta(10))
        #expect(diaInteiro.aPartirDe == nil)
        #expect(amanha.aPartirDe == nil)
        #expect(BuscaDeSaidas.motivoDoVazio(amanha) == .nenhumaNoDia)
    }

    @Test func `a barra de datas não volta para antes de hoje`() {
        let calendario = Calendar.travessias
        let agora = Fixtures.quarta(10)
        #expect(BuscaDeSaidas.diaVizinho(de: agora, dias: -1, agora: agora, calendario: calendario) == nil)
        let amanha = BuscaDeSaidas.diaVizinho(de: agora, dias: 1, agora: agora, calendario: calendario)!
        #expect(DiaDaSemana(data: amanha, calendario: calendario) == .quinta)
        #expect(BuscaDeSaidas.diaVizinho(de: amanha, dias: -1, agora: agora, calendario: calendario) != nil)
    }

    @Test func `filtra os resultados por destino`() {
        let saidas = SimuladorDaAPI.saidas(horarios: Fixtures.horarios, rotas: Fixtures.rotas,
                                           consulta: ConsultaDeSaidas(origemID: 1, destinoID: nil, data: Fixtures.quarta(6)))
        #expect(BuscaDeSaidas.destinos(em: saidas).map(\.id) == [2, 3])
        #expect(BuscaDeSaidas.filtrar(saidas, destinoID: 3).map(\.horarioID) == [4])
        #expect(BuscaDeSaidas.filtrar(saidas, destinoID: nil).count == saidas.count)
    }
}

struct AlvoDaRolagemTests {
    let saidas = SimuladorDaAPI.saidas(horarios: Fixtures.horarios, rotas: Fixtures.rotas,
                                       consulta: ConsultaDeSaidas(origemID: 1, destinoID: nil, data: Fixtures.quarta(6)))

    @Test func `rola até a saída anterior à próxima`() {
        // 07:00, 09:00 e 14:00; às 10:00 a próxima é a das 14:00.
        #expect(BuscaDeSaidas.alvoDaRolagem(em: saidas, agora: Fixtures.quarta(10)) == saidas[1].id)
    }

    @Test func `quando a próxima é a primeira, começa nela; sem próxima, não rola`() {
        #expect(BuscaDeSaidas.alvoDaRolagem(em: saidas, agora: Fixtures.quarta(5)) == saidas[0].id)
        #expect(BuscaDeSaidas.alvoDaRolagem(em: saidas, agora: Fixtures.quarta(15)) == nil)
    }
}
