import Foundation

extension ErroDaAPI {
    /// Erros em que vale mostrar o que está salvo: sem rede ou servidor fora do ar.
    /// "Não encontrado", conflito e validação são respostas de verdade e passam direto.
    nonisolated var permiteUsarCache: Bool {
        switch self {
        case .semConexao, .indisponivel, .erroInterno: true
        case .requisicaoInvalida, .naoEncontrado, .conflito, .validacao: false
        }
    }
}

/// Envolve o repositório remoto: tenta sempre a rede primeiro e guarda cada resposta no aparelho.
/// Sem rede, devolve a última resposta salva para a mesma chamada e avisa o `StatusDaConexao`.
/// Contribuições e confirmações não têm cache: sem rede, o erro chega à tela.
actor RepositorioComCache: HorariosRepository {
    private let remoto: any HorariosRepository
    private let cache: CacheLocal
    private let status: StatusDaConexao
    private let relogio: Relogio

    init(remoto: any HorariosRepository, cache: CacheLocal, status: StatusDaConexao, relogio: Relogio = Relogio()) {
        self.remoto = remoto
        self.cache = cache
        self.status = status
        self.relogio = relogio
    }

    func terminais() async throws -> [Terminal] {
        try await comCache(ChaveDoCache.terminais) { try await remoto.terminais() }
    }

    func rotas(origemID: Terminal.ID?) async throws -> [Rota] {
        try await comCache(ChaveDoCache.rotas(origemID: origemID)) { try await remoto.rotas(origemID: origemID) }
    }

    func detalheDaRota(_ id: Rota.ID, data: Date) async throws -> DetalheDaRota {
        let detalhe = try await comCache(ChaveDoCache.rota(id)) { try await remoto.detalheDaRota(id, data: data) }
        // Os horários valem para qualquer dia, mas a condição salva só vale para o dia em que foi calculada.
        let condicaoDoDia = detalhe.condicao.origem.map { detalhe.rota.origem.calendario.isDate($0.data, inSameDayAs: data) } ?? true
        return condicaoDoDia ? detalhe : DetalheDaRota(rota: detalhe.rota, horarios: detalhe.horarios,
                                                       condicao: CondicaoRota(origem: nil, destino: nil))
    }

    func buscarSaidas(_ consulta: ConsultaDeSaidas) async throws -> [Saida] {
        try await comCache(ChaveDoCache.saidas(consulta)) { try await remoto.buscarSaidas(consulta) }
    }

    func condicao(terminalID: Terminal.ID, data: Date) async throws -> Condicao? {
        try await comCache(ChaveDoCache.condicao(terminalID: terminalID, data: data)) {
            try await remoto.condicao(terminalID: terminalID, data: data)
        }
    }

    func enviarContribuicao(_ contribuicao: NovaContribuicao) async throws -> Contribuicao {
        try await remoto.enviarContribuicao(contribuicao)
    }

    func contribuicoesPendentes(terminalID: Terminal.ID) async throws -> [Contribuicao] {
        try await remoto.contribuicoesPendentes(terminalID: terminalID)
    }

    func contribuicao(id: Contribuicao.ID) async throws -> Contribuicao {
        try await remoto.contribuicao(id: id)
    }

    func confirmar(contribuicaoID: Contribuicao.ID) async throws -> Contribuicao {
        try await remoto.confirmar(contribuicaoID: contribuicaoID)
    }

    private func comCache<Valor: Codable & Sendable>(
        _ chave: String,
        buscar: () async throws -> Valor
    ) async throws -> Valor {
        do {
            let valor = try await buscar()
            try? await cache.salvar(valor, chave: chave, em: relogio.agora)
            await status.registrarOnline()
            return valor
        } catch let erro as ErroDaAPI where erro.permiteUsarCache {
            guard let (valor, salvoEm) = try? await cache.ler(Valor.self, chave: chave) else { throw erro }
            await status.registrarOffline(dadosDe: salvoEm)
            return valor
        }
    }
}
