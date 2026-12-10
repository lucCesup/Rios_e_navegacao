import Foundation

nonisolated enum MetodoDeExtracao: String, Hashable, Sendable, Codable {
    /// Vision + Foundation Models no iPhone.
    case aparelho
    /// `POST /v1/extracoes`, para iPhones sem Foundation Models.
    case backendLLM = "backend_llm"
    case manual
}

/// Um horário lido da foto de um quadro, ainda em texto, para o usuário revisar.
nonisolated struct HorarioExtraido: Identifiable, Hashable, Sendable {
    let id: UUID
    var horario: String
    var destino: String
    var dias: Set<DiaDaSemana>
    var embarcacao: String
    var preco: String
    /// O que vale conferir no quadro; some quando o usuário edita o horário.
    var duvidas: [DuvidaNaLeitura] = []

    init(
        id: UUID = UUID(),
        horario: String = "",
        destino: String = "",
        dias: Set<DiaDaSemana> = [],
        embarcacao: String = "",
        preco: String = ""
    ) {
        self.id = id
        self.horario = horario
        self.destino = destino
        self.dias = dias
        self.embarcacao = embarcacao
        self.preco = preco
    }
}

/// O que o extrator (no aparelho ou no backend) devolve para a tela de revisão.
nonisolated struct ResultadoDaExtracao: Hashable, Sendable {
    let metodo: MetodoDeExtracao
    let textoOCR: String?
    let itens: [HorarioExtraido]
    /// Ex.: "Linha 3 ilegível, ignorada."
    var avisos: [String] = []
}

/// Item do corpo de `POST /v1/contribuicoes`.
nonisolated struct ItemDeContribuicao: Hashable, Sendable {
    let destinoTexto: String
    let destinoID: Terminal.ID?
    let horaSaida: HorarioDoDia
    let diasSemana: Set<DiaDaSemana>
    let embarcacaoTexto: String?
    let precoCentavos: Int?
}

/// Corpo de `POST /v1/contribuicoes`. O terminal é a origem de todos os itens.
nonisolated struct NovaContribuicao: Hashable, Sendable {
    let terminalID: Terminal.ID
    let metodoExtracao: MetodoDeExtracao
    let textoOCR: String?
    let itens: [ItemDeContribuicao]
}

nonisolated enum StatusDaContribuicao: String, Hashable, Sendable, Codable {
    case pendente, confirmada, rejeitada
}

/// Item de uma `Contribuicao` como a API devolve.
nonisolated struct ItemContribuido: Hashable, Sendable, Codable {
    let destinoTexto: String
    /// Preenchido quando o backend reconhece o texto como terminal cadastrado.
    let destino: Terminal?
    let horaSaida: HorarioDoDia
    let diasSemana: Set<DiaDaSemana>
    let embarcacaoTexto: String?
    let precoCentavos: Int?
}

nonisolated struct Contribuicao: Identifiable, Hashable, Sendable, Codable {
    let id: Int
    let terminal: Terminal
    let metodoExtracao: MetodoDeExtracao
    var status: StatusDaContribuicao
    let enviadaEm: Date
    var confirmacoes: Int
    let confirmacoesNecessarias: Int
    /// Calculados a partir do `X-Dispositivo-Id`.
    let minha: Bool
    var jaConfirmei: Bool
    let itens: [ItemContribuido]
}
