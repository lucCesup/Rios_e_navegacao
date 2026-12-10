import Foundation
import Testing
@testable import AppRios

/// Remoto de teste: o mock de sempre, com a rede ligada ou desligada.
actor RemotoAlternavel: HorariosRepository {
    private let mock: MockHorariosRepository
    private var offline = false

    init(relogio: Relogio = Relogio()) {
        mock = MockHorariosRepository(latencia: .zero, relogio: relogio)
    }

    func definirOffline(_ valor: Bool) { offline = valor }

    private func rede() throws {
        if offline { throw ErroDaAPI.semConexao }
    }

    func terminais() async throws -> [Terminal] { try rede(); return try await mock.terminais() }
    func rotas(origemID: Terminal.ID?) async throws -> [Rota] { try rede(); return try await mock.rotas(origemID: origemID) }
    func detalheDaRota(_ id: Rota.ID, data: Date) async throws -> DetalheDaRota {
        try rede(); return try await mock.detalheDaRota(id, data: data)
    }
    func buscarSaidas(_ consulta: ConsultaDeSaidas) async throws -> [Saida] { try rede(); return try await mock.buscarSaidas(consulta) }
    func condicao(terminalID: Terminal.ID, data: Date) async throws -> Condicao? {
        try rede(); return try await mock.condicao(terminalID: terminalID, data: data)
    }
    func enviarContribuicao(_ contribuicao: NovaContribuicao) async throws -> Contribuicao {
        try rede(); return try await mock.enviarContribuicao(contribuicao)
    }
    func contribuicoesPendentes(terminalID: Terminal.ID) async throws -> [Contribuicao] {
        try rede(); return try await mock.contribuicoesPendentes(terminalID: terminalID)
    }
    func contribuicao(id: Contribuicao.ID) async throws -> Contribuicao {
        try rede(); return try await mock.contribuicao(id: id)
    }
    func confirmar(contribuicaoID: Contribuicao.ID) async throws -> Contribuicao {
        try rede(); return try await mock.confirmar(contribuicaoID: contribuicaoID)
    }
}

struct CacheOfflineTests {
    let remoto = RemotoAlternavel(relogio: Relogio(fixo: Fixtures.quarta(8)))
    let cache = CacheLocal.emMemoria()
    let conexao = StatusDaConexao()
    let salvoAs = Fixtures.quarta(9)
    let repositorio: RepositorioComCache

    init() {
        repositorio = RepositorioComCache(remoto: remoto, cache: cache, status: conexao, relogio: Relogio(fixo: salvoAs))
    }

    func consulta(_ data: Date, destino: Terminal.ID? = DadosDeExemplo.camara.id, aPartirDe: HorarioDoDia? = nil) -> ConsultaDeSaidas {
        ConsultaDeSaidas(origemID: DadosDeExemplo.belem.id, destinoID: destino, data: data, aPartirDe: aPartirDe)
    }

    @Test func `sem rede devolve o que foi salvo e avisa quando foi salvo`() async throws {
        let online = try await repositorio.terminais()
        #expect(conexao.dadosSalvosEm == nil)

        await remoto.definirOffline(true)
        let offline = try await repositorio.terminais()
        #expect(offline == online)
        #expect(conexao.dadosSalvosEm == salvoAs)

        await remoto.definirOffline(false)
        _ = try await repositorio.terminais()
        #expect(conexao.dadosSalvosEm == nil, "a volta da rede limpa o aviso")
    }

    @Test func `sem rede e sem nada salvo, o erro chega à tela`() async {
        await remoto.definirOffline(true)
        await #expect(throws: ErroDaAPI.semConexao) { try await repositorio.terminais() }
        await #expect(throws: ErroDaAPI.semConexao) { try await repositorio.buscarSaidas(consulta(Fixtures.quarta(6))) }
        #expect(conexao.dadosSalvosEm == nil)
    }

    @Test func `a mesma busca sem rede vem do cache`() async throws {
        let online = try await repositorio.buscarSaidas(consulta(Fixtures.quarta(6)))
        await remoto.definirOffline(true)
        #expect(try await repositorio.buscarSaidas(consulta(Fixtures.quarta(6))) == online)
    }

    @Test func `detalhe sem rede noutro dia mantém os horários e some com a condição`() async throws {
        let id = DadosDeExemplo.rota(de: DadosDeExemplo.belem, para: DadosDeExemplo.camara).id
        let online = try await repositorio.detalheDaRota(id, data: Fixtures.quarta(9))
        #expect(online.condicao.classificacao != nil)

        await remoto.definirOffline(true)
        let mesmoDia = try await repositorio.detalheDaRota(id, data: Fixtures.quarta(15))
        #expect(mesmoDia.condicao == online.condicao)
        let amanha = try await repositorio.detalheDaRota(id, data: Calendar.travessias.date(byAdding: .day, value: 1, to: Fixtures.quarta(9))!)
        #expect(amanha.horarios == online.horarios)
        #expect(amanha.condicao.classificacao == nil)
    }

    @Test func `não usa o cache quando a resposta é de verdade um erro`() async throws {
        await #expect(throws: ErroDaAPI.naoEncontrado) {
            try await repositorio.detalheDaRota(999, data: Fixtures.quarta(9))
        }
        #expect(!ErroDaAPI.naoEncontrado.permiteUsarCache)
        #expect(!ErroDaAPI.validacao(campos: []).permiteUsarCache)
        #expect(ErroDaAPI.indisponivel.permiteUsarCache)
    }

    @Test func `contribuições não têm cache`() async throws {
        _ = try await repositorio.contribuicoesPendentes(terminalID: 1)
        await remoto.definirOffline(true)
        await #expect(throws: ErroDaAPI.semConexao) { try await repositorio.contribuicoesPendentes(terminalID: 1) }
    }

    @Test func `salvar de novo a mesma chave substitui`() async throws {
        try await cache.salvar([1, 2], chave: "x", em: Fixtures.quarta(9))
        try await cache.salvar([3], chave: "x", em: Fixtures.quarta(10))
        #expect(try await cache.quantidade() == 1)
        let lido = try #require(try await cache.ler([Int].self, chave: "x"))
        #expect(lido.valor == [3])
        #expect(lido.salvoEm == Fixtures.quarta(10))
    }
}

struct ChaveDoCacheTests {
    @Test func `buscas diferentes têm chaves diferentes`() {
        let base = ConsultaDeSaidas(origemID: 1, destinoID: 3, data: Fixtures.quarta(6))
        var semDestino = base
        semDestino.destinoID = nil
        var aPartirDe = base
        aPartirDe.aPartirDe = HorarioDoDia(10, 0)
        let chaves = [base, semDestino, aPartirDe].map(ChaveDoCache.saidas)
        #expect(Set(chaves).count == 3)
        #expect(chaves[0] == "saidas?origem_id=1&destino_id=3&data=2026-10-21&a_partir_de=")
    }

    @Test func `diz quando os dados foram salvos`() {
        let agora = Fixtures.quarta(15)
        #expect(Formatos.momento(Fixtures.quarta(10, 15), agora: agora) == "hoje às 10:15")
        #expect(Formatos.momento(Calendar.travessias.date(byAdding: .day, value: -1, to: Fixtures.quarta(18))!, agora: agora) == "ontem às 18:00")
        #expect(Formatos.momento(Calendar.travessias.date(byAdding: .day, value: -2, to: Fixtures.quarta(8))!, agora: agora) == "em 19/10 às 08:00")
    }
}
