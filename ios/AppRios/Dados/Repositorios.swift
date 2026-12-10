import Foundation

/// Fonte dos dados de travessias. Cada método corresponde a um endpoint de `docs/api-contract.md`.
/// Hoje só existe o mock; a implementação real entra no card F3 · Integração com a API.
/// Os erros lançados são `ErroDaAPI`.
nonisolated protocol HorariosRepository: Sendable {
    /// `GET /v1/terminais`
    func terminais() async throws -> [Terminal]
    /// `GET /v1/rotas?origem_id=`
    func rotas(origemID: Terminal.ID?) async throws -> [Rota]
    /// `GET /v1/rotas/{id}?data=`
    func detalheDaRota(_ id: Rota.ID, data: Date) async throws -> DetalheDaRota
    /// `GET /v1/saidas`
    func buscarSaidas(_ consulta: ConsultaDeSaidas) async throws -> [Saida]
    /// `GET /v1/condicoes?terminal_id=&data=`. `nil` quando o terminal não tem condição calculada.
    func condicao(terminalID: Terminal.ID, data: Date) async throws -> Condicao?
    /// `POST /v1/contribuicoes`
    func enviarContribuicao(_ contribuicao: NovaContribuicao) async throws -> Contribuicao
    /// `GET /v1/contribuicoes?terminal_id=&status=pendente`, mais recentes primeiro.
    func contribuicoesPendentes(terminalID: Terminal.ID) async throws -> [Contribuicao]
    /// `GET /v1/contribuicoes/{id}`
    func contribuicao(id: Contribuicao.ID) async throws -> Contribuicao
    /// `POST /v1/contribuicoes/{id}/confirmacoes`
    func confirmar(contribuicaoID: Contribuicao.ID) async throws -> Contribuicao
}

/// Lê os horários de uma foto de quadro. O mock devolve um resultado fixo;
/// a versão com Vision + Foundation Models é dos cards da F4.
nonisolated protocol ExtratorDeHorarios: Sendable {
    func extrairHorarios(de imagem: Data?) async throws -> ResultadoDaExtracao
}

actor MockHorariosRepository: HorariosRepository {
    private let latencia: Duration
    /// Simula o aparelho sem sinal: toda chamada falha com `semConexao`.
    private let offline: Bool
    /// O "agora" das condições de exemplo (que só existem para os próximos dias).
    private let relogio: Relogio
    private var contribuicoes: [Contribuicao]
    private var proximoID = 200
    /// O que o app enviou, para os testes conferirem.
    private(set) var contribuicoesEnviadas: [NovaContribuicao] = []

    init(latencia: Duration = .milliseconds(350), agora: Date = .now, offline: Bool = false, relogio: Relogio = .doLancamento) {
        self.latencia = latencia
        self.relogio = relogio
        self.offline = offline
        self.contribuicoes = DadosDeExemplo.contribuicoesPendentes(agora: agora)
    }

    func terminais() async throws -> [Terminal] {
        try await simularRede()
        return DadosDeExemplo.terminais
    }

    func rotas(origemID: Terminal.ID?) async throws -> [Rota] {
        try await simularRede()
        return DadosDeExemplo.rotas.filter { rota in origemID.map { rota.origem.id == $0 } ?? true }
    }

    func detalheDaRota(_ id: Rota.ID, data: Date) async throws -> DetalheDaRota {
        try await simularRede()
        guard let rota = DadosDeExemplo.rotas.first(where: { $0.id == id }) else { throw ErroDaAPI.naoEncontrado }
        return DetalheDaRota(
            rota: rota,
            horarios: (DadosDeExemplo.horariosPorRota[id] ?? []).sorted { $0.horaSaida < $1.horaSaida },
            condicao: CondicaoRota(
                origem: DadosDeExemplo.condicao(terminal: rota.origem, data: data, agora: relogio.agora),
                destino: DadosDeExemplo.condicao(terminal: rota.destino, data: data, agora: relogio.agora)
            )
        )
    }

    func buscarSaidas(_ consulta: ConsultaDeSaidas) async throws -> [Saida] {
        try await simularRede()
        guard DadosDeExemplo.terminal(consulta.origemID) != nil,
              consulta.destinoID.map({ DadosDeExemplo.terminal($0) != nil }) ?? true
        else { throw ErroDaAPI.naoEncontrado }
        return SimuladorDaAPI.saidas(horarios: DadosDeExemplo.horariosPorRota, rotas: DadosDeExemplo.rotas, consulta: consulta)
    }

    func condicao(terminalID: Terminal.ID, data: Date) async throws -> Condicao? {
        try await simularRede()
        return DadosDeExemplo.terminal(terminalID).flatMap { DadosDeExemplo.condicao(terminal: $0, data: data, agora: relogio.agora) }
    }

    func enviarContribuicao(_ nova: NovaContribuicao) async throws -> Contribuicao {
        try await simularRede()
        guard let terminal = DadosDeExemplo.terminal(nova.terminalID) else { throw ErroDaAPI.naoEncontrado }
        contribuicoesEnviadas.append(nova)
        // O backend reconhece qualquer terminal cadastrado (e cria a rota se ela não existir).
        let destinosConhecidos = DadosDeExemplo.terminais.filter { $0.id != terminal.id }
        let contribuicao = Contribuicao(
            id: proximoID,
            terminal: terminal,
            metodoExtracao: nova.metodoExtracao,
            status: .pendente,
            enviadaEm: .now,
            confirmacoes: 0,
            confirmacoesNecessarias: 2,
            minha: true,
            jaConfirmei: false,
            itens: nova.itens.map { item in
                ItemContribuido(
                    destinoTexto: item.destinoTexto,
                    destino: item.destinoID.flatMap(DadosDeExemplo.terminal)
                        ?? RevisaoDeHorarios.reconhecerDestino(item.destinoTexto, entre: destinosConhecidos),
                    horaSaida: item.horaSaida,
                    diasSemana: item.diasSemana,
                    embarcacaoTexto: item.embarcacaoTexto,
                    precoCentavos: item.precoCentavos
                )
            }
        )
        proximoID += 1
        contribuicoes.insert(contribuicao, at: 0)
        return contribuicao
    }

    func contribuicoesPendentes(terminalID: Terminal.ID) async throws -> [Contribuicao] {
        try await simularRede()
        return contribuicoes
            .filter { $0.terminal.id == terminalID && $0.status == .pendente }
            .sorted { $0.enviadaEm > $1.enviadaEm }
    }

    func contribuicao(id: Contribuicao.ID) async throws -> Contribuicao {
        try await simularRede()
        guard let encontrada = contribuicoes.first(where: { $0.id == id }) else { throw ErroDaAPI.naoEncontrado }
        return encontrada
    }

    func confirmar(contribuicaoID: Contribuicao.ID) async throws -> Contribuicao {
        try await simularRede()
        guard let indice = contribuicoes.firstIndex(where: { $0.id == contribuicaoID }) else { throw ErroDaAPI.naoEncontrado }
        let atualizada = try SimuladorDaAPI.confirmar(contribuicoes[indice])
        contribuicoes[indice] = atualizada
        return atualizada
    }

    private func simularRede() async throws {
        if offline { throw ErroDaAPI.semConexao }
        if latencia > .zero {
            try await Task.sleep(for: latencia)
        }
    }
}

nonisolated struct MockExtratorDeHorarios: ExtratorDeHorarios {
    var latencia: Duration = .milliseconds(1200)

    func extrairHorarios(de imagem: Data?) async throws -> ResultadoDaExtracao {
        try await Task.sleep(for: latencia)
        return ResultadoDaExtracao(
            metodo: .aparelho,
            textoOCR: DadosDeExemplo.textoDoQuadro,
            itens: DadosDeExemplo.horariosExtraidos(),
            avisos: ["Linha 5 ilegível, ignorada."]
        )
    }
}
