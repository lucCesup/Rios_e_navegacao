import Foundation

// Objetos do contrato da API (docs/api-contract.md v0.2), com nomes em camelCase.

nonisolated struct Terminal: Identifiable, Hashable, Sendable, Codable {
    let id: Int
    let nome: String
    let cidade: String
    let uf: String
    let latitude: Double
    let longitude: Double
    /// Nome IANA, ex.: "America/Belem".
    let fusoHorario: String
    /// Só vem no `Terminal` completo; o `TerminalResumo` não traz.
    var endereco: String? = nil

    var calendario: Calendar { .travessias(fuso: fusoHorario) }
}

nonisolated enum TipoEmbarcacao: String, CaseIterable, Hashable, Sendable, Codable, Identifiable {
    case lancha
    case expresso
    case barcoRecreio = "barco_recreio"
    case ferryBalsa = "ferry_balsa"

    var id: String { rawValue }

    var nome: String {
        switch self {
        case .lancha: "Lancha"
        case .expresso: "Expresso"
        case .barcoRecreio: "Barco de recreio"
        case .ferryBalsa: "Ferry / balsa"
        }
    }

    var simbolo: String {
        switch self {
        case .ferryBalsa: "car.ferry"
        case .lancha, .expresso, .barcoRecreio: "ferry"
        }
    }
}

nonisolated struct Embarcacao: Identifiable, Hashable, Sendable, Codable {
    let id: Int
    let nome: String
    let tipo: TipoEmbarcacao
    let operador: String
}

/// Cada rota tem um sentido só; a volta é outra rota.
nonisolated struct Rota: Identifiable, Hashable, Sendable, Codable {
    let id: Int
    let origem: Terminal
    let destino: Terminal
    let duracaoEstimadaMin: Int?
    var ativa = true
}

nonisolated enum FonteDoHorario: String, Hashable, Sendable, Codable {
    /// Cadastrado pela equipe.
    case oficial
    /// Veio de foto de passageiro, confirmada por outros. O preço não é oficial.
    case contribuicao
}

/// Saída regular de uma rota (objeto `Horario` do contrato).
nonisolated struct Horario: Identifiable, Hashable, Sendable, Codable {
    let id: Int
    let horaSaida: HorarioDoDia
    let diasSemana: Set<DiaDaSemana>
    let embarcacao: Embarcacao?
    let precoCentavos: Int?
    let observacao: String?
    let fonte: FonteDoHorario
    /// `nil` quando a fonte é oficial.
    let confirmacoes: Int?
    /// Pode diferir da rota: na mesma rota o expresso leva 10 h e o recreio 20 h.
    let duracaoEstimadaMin: Int?
    let atualizadoEm: Date
}

/// Um horário concretizado numa data, como vem da busca (objeto `Saida` do contrato).
nonisolated struct Saida: Identifiable, Hashable, Sendable, Codable {
    let horarioID: Horario.ID
    let rota: Rota
    let horaSaida: HorarioDoDia
    let partidaEm: Date
    /// No fuso do destino; pode cair em outra data (viagens longas).
    let chegadaEstimadaEm: Date?
    let embarcacao: Embarcacao?
    let precoCentavos: Int?
    let observacao: String?
    let fonte: FonteDoHorario
    let confirmacoes: Int?
    let duracaoEstimadaMin: Int?
    let atualizadoEm: Date

    var id: String { "\(horarioID)@\(Int(partidaEm.timeIntervalSince1970))" }
}

/// Resposta de `GET /v1/rotas/{id}`.
nonisolated struct DetalheDaRota: Hashable, Sendable, Codable {
    let rota: Rota
    /// Ordenados por hora de saída.
    let horarios: [Horario]
    let condicao: CondicaoRota
}

nonisolated struct ConsultaDeSaidas: Hashable, Sendable {
    var origemID: Terminal.ID
    /// `nil` significa qualquer destino.
    var destinoID: Terminal.ID?
    var data: Date
    /// Só saídas a partir desta hora (parâmetro `a_partir_de`).
    var aPartirDe: HorarioDoDia? = nil
}
