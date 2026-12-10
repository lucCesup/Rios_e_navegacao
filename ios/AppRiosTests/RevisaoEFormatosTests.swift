import Foundation
import Testing
@testable import AppRios

struct EntradaDePrecoTests {
    @Test(arguments: [
        ("R$ 25,00", 2500), ("25", 2500), ("25,5", 2550), ("25,50", 2550),
        ("1.250,00", 125_000), ("R$7", 700), (" 0,99 ", 99),
    ])
    func `interpreta preços em reais`(texto: String, centavos: Int) {
        #expect(EntradaDePreco(texto: texto) == .valor(centavos: centavos))
    }

    @Test(arguments: ["4O,00", "25,999", "25.5", "R$ -3", "abc", "1.25,00"])
    func `rejeita preços ilegíveis`(texto: String) {
        #expect(EntradaDePreco(texto: texto) == .invalido)
    }

    @Test(arguments: ["", "   ", "R$"])
    func `preço em branco é aceito`(texto: String) {
        #expect(EntradaDePreco(texto: texto) == .vazio)
    }
}

struct FormatosTests {
    @Test(arguments: [(45, "45 min"), (60, "1 h"), (90, "1 h 30 min"), (180, "3 h"), (1200, "20 h")])
    func `formata a duração da travessia`(minutos: Int, esperado: String) {
        #expect(Formatos.duracao(minutos: minutos).replacingOccurrences(of: "\u{00A0}", with: " ") == esperado)
    }

    @Test func `formata preço em reais`() {
        let texto = Formatos.preco(centavos: 3250)
        #expect(texto.contains("R$"))
        #expect(texto.contains("32,50"))
    }

    @Test func `chama hoje e amanhã pelo nome`() {
        let calendario = Calendar.travessias
        let agora = calendario.date(from: DateComponents(year: 2026, month: 10, day: 21, hour: 23, minute: 30))!
        let amanha = calendario.date(byAdding: .hour, value: 1, to: agora)!
        let depois = calendario.date(byAdding: .day, value: 2, to: agora)!

        #expect(Formatos.dataDeViagem(agora, agora: agora, calendario: calendario) == "Hoje")
        #expect(Formatos.dataDeViagem(amanha, agora: agora, calendario: calendario) == "Amanhã")
        #expect(Formatos.dataDeViagem(depois, agora: agora, calendario: calendario).contains("23"))
    }

    @Test func `avisa quando a chegada cai em outro dia`() {
        let manaus = Calendar.travessias(fuso: "America/Manaus")
        let partida = Fixtures.quarta(18, fuso: "America/Manaus")
        #expect(Formatos.chegada(partida.addingTimeInterval(3 * 3600), partida: partida, calendarioDoDestino: manaus) == "chega 21:00")
        #expect(Formatos.chegada(partida.addingTimeInterval(20 * 3600), partida: partida, calendarioDoDestino: manaus)
            == "chega no dia seguinte, 14:00")
        #expect(Formatos.chegada(partida.addingTimeInterval(40 * 3600), partida: partida, calendarioDoDestino: manaus)
            .hasSuffix("10:00"))
    }
}

struct RevisaoDeHorariosTests {
    let valido = HorarioExtraido(horario: "07:30", destino: "Camará", dias: DiaDaSemana.uteis,
                                 embarcacao: "Lancha", preco: "R$ 45,00")

    @Test func `horário completo não tem problemas`() {
        #expect(RevisaoDeHorarios.problemas(em: valido).isEmpty)
    }

    @Test func `aponta cada campo com problema`() {
        var item = valido
        item.horario = "14:3O"
        item.destino = "  "
        item.dias = []
        item.preco = "4O,00"
        #expect(RevisaoDeHorarios.problemas(em: item) == [.horarioInvalido, .destinoVazio, .semDias, .precoInvalido])
    }

    @Test func `o exemplo do OCR traz dois horários para corrigir`() {
        #expect(RevisaoDeHorarios.quantidadeComProblema(DadosDeExemplo.horariosExtraidos()) == 2)
    }

    @Test(arguments: [("CAMARÁ", 3), ("camara", 3), ("Arapari", 5), ("barcarena", 5)])
    func `reconhece o destino sem ligar para acento nem maiúscula`(texto: String, id: Int) {
        let terminais = [DadosDeExemplo.camara, DadosDeExemplo.arapari, DadosDeExemplo.icoaraci]
        #expect(RevisaoDeHorarios.reconhecerDestino(texto, entre: terminais)?.id == id)
    }

    @Test(arguments: ["Ponta de Pedras", "MAUÉS", "Po", "", "Terminal"])
    func `não chuta destino desconhecido ou ambíguo`(texto: String) {
        let terminais = [DadosDeExemplo.camara, DadosDeExemplo.arapari, DadosDeExemplo.icoaraci]
        #expect(RevisaoDeHorarios.reconhecerDestino(texto, entre: terminais) == nil)
    }

    @Test func `monta o corpo do POST com os valores interpretados`() throws {
        var semPreco = valido
        semPreco.horario = "10h"
        semPreco.preco = ""
        semPreco.embarcacao = "  "
        semPreco.destino = " Ponta de Pedras "

        let corpo = try RevisaoDeHorarios.montarContribuicao(
            terminalID: 1, itens: [valido, semPreco], metodo: .aparelho, textoOCR: "texto",
            destinosConhecidos: [DadosDeExemplo.camara]
        )

        #expect(corpo.terminalID == 1)
        #expect(corpo.metodoExtracao == .aparelho)
        #expect(corpo.textoOCR == "texto")
        #expect(corpo.itens.map(\.horaSaida) == [HorarioDoDia(7, 30), HorarioDoDia(10, 0)])
        #expect(corpo.itens.map(\.precoCentavos) == [4500, nil])
        #expect(corpo.itens.map(\.destinoID) == [3, nil])
        #expect(corpo.itens[1].destinoTexto == "Ponta de Pedras")
        #expect(corpo.itens[1].embarcacaoTexto == nil)
    }

    @Test func `não monta contribuição vazia, grande demais ou com problemas`() {
        #expect(throws: ErroDeRevisao.semHorarios) {
            try RevisaoDeHorarios.montarContribuicao(terminalID: 1, itens: [], metodo: .manual, textoOCR: nil, destinosConhecidos: [])
        }
        #expect(throws: ErroDeRevisao.horariosDemais) {
            try RevisaoDeHorarios.montarContribuicao(terminalID: 1, itens: Array(repeating: valido, count: 51),
                                                     metodo: .manual, textoOCR: nil, destinosConhecidos: [])
        }
        #expect(throws: ErroDeRevisao.horariosComProblema(quantidade: 2)) {
            try RevisaoDeHorarios.montarContribuicao(terminalID: 1, itens: DadosDeExemplo.horariosExtraidos(),
                                                     metodo: .aparelho, textoOCR: nil, destinosConhecidos: [])
        }
    }

    @Test func `lê os índices dos itens recusados num 422`() {
        let erro = ErroDaAPI.validacao(campos: ["itens[0].hora_saida", "itens[3].dias_semana", "terminal_id"])
        #expect(erro.itensComErro == [0, 3])
        #expect(ErroDaAPI.conflito.itensComErro.isEmpty)
    }
}

struct MockERepositorioTests {
    @Test func `dados de exemplo batem com o seed do backend`() {
        let horarios = DadosDeExemplo.horariosPorRota.values.flatMap(\.self)
        #expect(DadosDeExemplo.terminais.map(\.id) == Array(1...10))
        #expect(DadosDeExemplo.rotas.map(\.id) == Array(1...14))
        #expect(horarios.count == 73)
        #expect(Set(horarios.map(\.id)) == Set(1...73))
    }

    @Test func `dados de exemplo são consistentes`() {
        let terminais = Set(DadosDeExemplo.terminais.map(\.id))
        let rotas = Set(DadosDeExemplo.rotas.map(\.id))
        let horarios = DadosDeExemplo.horariosPorRota.values.flatMap(\.self)

        #expect(Set(DadosDeExemplo.horariosPorRota.keys).isSubset(of: rotas), "Horário em rota desconhecida")
        for terminal in DadosDeExemplo.terminais {
            #expect(TimeZone(identifier: terminal.fusoHorario) != nil, "Fuso inválido em \(terminal.nome)")
        }
        for rota in DadosDeExemplo.rotas {
            #expect(terminais.contains(rota.origem.id) && terminais.contains(rota.destino.id), "Rota \(rota.id) usa terminal desconhecido")
        }
        for horario in horarios {
            #expect(!horario.diasSemana.isEmpty, "Horário \(horario.id) sem dias")
            #expect((horario.fonte == .oficial) == (horario.confirmacoes == nil), "Horário \(horario.id): confirmações só em contribuição")
        }
    }

    @Test func `condições só para hoje e amanhã, como o seed`() {
        let calendario = DadosDeExemplo.belem.calendario
        let agora = Fixtures.quarta(9)
        func nivel(_ dias: Int) -> NivelDaCondicao? {
            DadosDeExemplo.condicao(terminal: DadosDeExemplo.belem,
                                    data: calendario.date(byAdding: .day, value: dias, to: agora)!, agora: agora)?.classificacao
        }
        #expect(nivel(0) == .atencao)
        #expect(nivel(1) == .tranquila)
        #expect(nivel(2) == nil)
        #expect(nivel(-1) == nil)
    }

    @Test func `Manaus não tem maré e o Arapari não tem condição`() {
        #expect(DadosDeExemplo.condicao(terminal: DadosDeExemplo.manaus, data: .now)?.mares == [])
        #expect(DadosDeExemplo.condicao(terminal: DadosDeExemplo.belem, data: .now)?.mares?.count == 3)
        #expect(DadosDeExemplo.condicao(terminal: DadosDeExemplo.arapari, data: .now) == nil)
    }

    @Test func `duas empresas saem para o Camará às 06:30`() async throws {
        let repositorio = MockHorariosRepository(latencia: .zero)
        let saidas = try await repositorio.buscarSaidas(
            ConsultaDeSaidas(origemID: DadosDeExemplo.belem.id, destinoID: DadosDeExemplo.camara.id, data: Fixtures.quarta(6))
        )
        #expect(saidas.map(\.horaSaida.description) == ["06:30", "06:30", "14:00"])
        #expect(Set(saidas.prefix(2).compactMap(\.embarcacao?.operador)).count == 2)

        await #expect(throws: ErroDaAPI.naoEncontrado) {
            try await repositorio.buscarSaidas(ConsultaDeSaidas(origemID: 999, destinoID: nil, data: .now))
        }
    }

    @Test func `o recreio de domingo à noite chega na segunda`() async throws {
        let repositorio = MockHorariosRepository(latencia: .zero)
        let domingo = DadosDeExemplo.parintins.calendario.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 12))!
        let saidas = try await repositorio.buscarSaidas(
            ConsultaDeSaidas(origemID: DadosDeExemplo.parintins.id, destinoID: DadosDeExemplo.manaus.id, data: domingo)
        )
        let recreio = try #require(saidas.first)
        #expect(recreio.horaSaida == HorarioDoDia(20, 0))
        let chegada = try #require(recreio.chegadaEstimadaEm)
        #expect(DiaDaSemana(data: chegada, calendario: DadosDeExemplo.manaus.calendario) == .segunda)
    }

    @Test func `rota sem duração do seed não tem chegada`() async throws {
        let repositorio = MockHorariosRepository(latencia: .zero)
        let saidas = try await repositorio.buscarSaidas(
            ConsultaDeSaidas(origemID: DadosDeExemplo.itacoatiara.id, destinoID: nil, data: Fixtures.quarta(6, fuso: "America/Manaus"))
        )
        #expect(!saidas.isEmpty)
        #expect(saidas.allSatisfy { $0.chegadaEstimadaEm == nil })
    }

    @Test func `enviar contribuição devolve ela como minha e pendente`() async throws {
        let repositorio = MockHorariosRepository(latencia: .zero)
        let corpo = NovaContribuicao(terminalID: 1, metodoExtracao: .manual, textoOCR: nil, itens: [
            ItemDeContribuicao(destinoTexto: "CAMARÁ", destinoID: nil, horaSaida: HorarioDoDia(8, 0),
                               diasSemana: [.domingo], embarcacaoTexto: nil, precoCentavos: nil),
        ])

        let contribuicao = try await repositorio.enviarContribuicao(corpo)
        #expect(contribuicao.minha)
        #expect(contribuicao.status == .pendente)
        #expect(contribuicao.itens.first?.destino?.id == DadosDeExemplo.camara.id)
        #expect(await repositorio.contribuicoesEnviadas == [corpo])
        #expect(try await repositorio.contribuicoesPendentes(terminalID: 1).first?.id == contribuicao.id)

        await #expect(throws: ErroDaAPI.conflito) {
            try await repositorio.confirmar(contribuicaoID: contribuicao.id)
        }
    }
}

@Suite("Formatos da tela Início")
struct FormatosDoInicioTests {
    private let calendario = Calendar.travessias

    @Test func `a data mostra o dia da semana junto`() {
        let quarta = Fixtures.quarta(9)
        #expect(Formatos.dataComDiaDaSemana(quarta, agora: quarta, calendario: calendario).hasPrefix("Hoje, "))
        let amanha = calendario.date(byAdding: .day, value: 1, to: quarta)!
        let texto = Formatos.dataComDiaDaSemana(amanha, agora: quarta, calendario: calendario)
        #expect(texto.hasPrefix("Amanhã, ") && texto.contains("22"))
    }

    @Test func `os detalhes da condição juntam maré, vento e chuva`() {
        let condicao = Condicao(
            terminalID: 1, data: Fixtures.quarta(9), classificacao: .atencao,
            chuvaMm: 4, probabilidadeChuvaPct: 60, ventoKmh: 18.4, rajadaKmh: 30,
            mareMaxM: 3.1, mareMinM: 0.4,
            mares: [Mare(tipo: .baixa, hora: HorarioDoDia(8, 10), alturaM: 0.4),
                    Mare(tipo: .alta, hora: HorarioDoDia(14, 20), alturaM: 3.1)],
            resumo: "Chuva moderada à tarde.", calculadoEm: Fixtures.quarta(6)
        )
        #expect(Formatos.detalhesDaCondicao(condicao) == "Maré alta 14:20 · vento 18 km/h · chuva 60%")

        let semDados = Condicao(
            terminalID: 2, data: Fixtures.quarta(9), classificacao: .tranquila,
            chuvaMm: nil, probabilidadeChuvaPct: nil, ventoKmh: nil, rajadaKmh: nil,
            mareMaxM: nil, mareMinM: nil, mares: [], resumo: "Sem alertas.", calculadoEm: Fixtures.quarta(6)
        )
        #expect(Formatos.detalhesDaCondicao(semDados) == nil)
    }
}

struct RotuloCurtoTests {
    @Test func `pino mostra o trecho depois da preposição`() {
        #expect(Formatos.rotuloCurto("Terminal Hidroviário de Belém") == "Belém")
        #expect(Formatos.rotuloCurto("Porto da Ceasa") == "Ceasa")
        #expect(Formatos.rotuloCurto("Terminal do Arapari") == "Arapari")
        #expect(Formatos.rotuloCurto("Porto de Manaus") == "Manaus")
        #expect(Formatos.rotuloCurto("Trapiche") == "Trapiche")
    }
}
