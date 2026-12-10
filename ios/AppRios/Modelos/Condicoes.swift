import Foundation

/// `classificacao` do contrato. A ordem dos casos vai do melhor para o pior.
nonisolated enum NivelDaCondicao: String, CaseIterable, Hashable, Comparable, Sendable, Codable {
    case tranquila, atencao, agitada

    var titulo: String {
        switch self {
        case .tranquila: "Tranquila"
        case .atencao: "Atenção"
        case .agitada: "Agitada"
        }
    }

    var simbolo: String {
        switch self {
        case .tranquila: "checkmark.circle.fill"
        case .atencao: "exclamationmark.triangle.fill"
        case .agitada: "xmark.octagon.fill"
        }
    }

    private var gravidade: Int { Self.allCases.firstIndex(of: self)! }

    static func < (a: NivelDaCondicao, b: NivelDaCondicao) -> Bool {
        a.gravidade < b.gravidade
    }
}

/// Indicador do dia para um terminal (objeto `Condicao` do contrato).
/// Os números vêm `nil` quando a fonte de dados não respondeu.
nonisolated struct Condicao: Hashable, Sendable, Codable {
    let terminalID: Terminal.ID
    let data: Date
    let classificacao: NivelDaCondicao
    let chuvaMm: Double?
    /// 0 a 100.
    let probabilidadeChuvaPct: Int?
    let ventoKmh: Double?
    let rajadaKmh: Double?
    let mareMaxM: Double?
    let mareMinM: Double?
    /// Lista vazia: terminal sem estação de maré (comum em Manaus). `nil`: a fonte não respondeu.
    let mares: [Mare]?
    /// Estação da tábua de marés usada para este terminal, ex.: "Ilha do Mosqueiro" para o Camará (v0.4).
    var mareEstacao: String? = nil
    let resumo: String
    let calculadoEm: Date
}

nonisolated struct Mare: Identifiable, Hashable, Sendable, Codable {
    enum Tipo: String, Hashable, Sendable, Codable { case alta, baixa }

    let tipo: Tipo
    let hora: HorarioDoDia
    let alturaM: Double

    var id: String { "\(tipo.rawValue)-\(hora)" }
}

/// As duas pontas de uma rota. `classificacao` é a pior das pontas que têm condição.
nonisolated struct CondicaoRota: Hashable, Sendable, Codable {
    let classificacao: NivelDaCondicao?
    let origem: Condicao?
    let destino: Condicao?

    init(origem: Condicao?, destino: Condicao?) {
        self.origem = origem
        self.destino = destino
        self.classificacao = [origem?.classificacao, destino?.classificacao].compactMap(\.self).max()
    }
}
