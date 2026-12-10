import Foundation

extension Locale {
    nonisolated static let ptBR = Locale(identifier: "pt_BR")
}

extension Calendar {
    /// Calendário gregoriano em português no fuso pedido (nome IANA, como o `fuso_horario` dos terminais).
    nonisolated static func travessias(fuso: String) -> Calendar {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(identifier: fuso) ?? TimeZone(identifier: "America/Belem")!
        calendario.locale = .ptBR
        return calendario
    }

    /// Fuso de Belém. Usado quando a tela ainda não sabe qual é o terminal.
    nonisolated static let travessias = travessias(fuso: "America/Belem")
}

/// Hora de saída de uma embarcação, sem data (ex.: 07:30). No contrato da API é `"HH:MM"`.
nonisolated struct HorarioDoDia: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    let hora: Int
    let minuto: Int

    private enum CodingKeys: String, CodingKey { case hora, minuto }

    /// A API manda `"06:30"`. O cache guarda `{hora, minuto}`; as duas formas são aceitas.
    init(from decoder: any Decoder) throws {
        if let texto = try? decoder.singleValueContainer().decode(String.self) {
            guard let lido = HorarioDoDia(texto: texto) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Hora inválida: \(texto)"))
            }
            self = lido
        } else {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.init(try c.decode(Int.self, forKey: .hora), try c.decode(Int.self, forKey: .minuto))
        }
    }

    init(_ hora: Int, _ minuto: Int = 0) {
        precondition((0..<24).contains(hora) && (0..<60).contains(minuto), "Horário fora do intervalo: \(hora):\(minuto)")
        self.hora = hora
        self.minuto = minuto
    }

    /// Interpreta o jeito como os horários aparecem nos quadros: "07:30", "7:30", "7h30", "7h", "18.45".
    init?(texto: String) {
        let limpo = texto.trimmingCharacters(in: .whitespaces).lowercased()
        guard let partes = limpo.wholeMatch(of: /(\d{1,2})(?:\s*[:h.]\s*(\d{2})|\s*h)/),
              let hora = Int(partes.1)
        else { return nil }
        let minuto = partes.2.flatMap { Int($0) } ?? 0
        guard (0..<24).contains(hora), (0..<60).contains(minuto) else { return nil }
        self.init(hora, minuto)
    }

    init(data: Date, calendario: Calendar) {
        let componentes = calendario.dateComponents([.hour, .minute], from: data)
        self.init(componentes.hour ?? 0, componentes.minute ?? 0)
    }

    var minutosDesdeMeiaNoite: Int { hora * 60 + minuto }

    var description: String {
        let h = hora < 10 ? "0\(hora)" : "\(hora)"
        let m = minuto < 10 ? "0\(minuto)" : "\(minuto)"
        return "\(h):\(m)"
    }

    /// Este horário na data pedida, no fuso do calendário.
    func na(_ data: Date, calendario: Calendar) -> Date {
        calendario.date(bySettingHour: hora, minute: minuto, second: 0, of: data) ?? data
    }

    static func < (a: HorarioDoDia, b: HorarioDoDia) -> Bool {
        a.minutosDesdeMeiaNoite < b.minutosDesdeMeiaNoite
    }
}

/// Os valores seguem o contrato da API (ISO 8601): 1 = segunda … 7 = domingo.
nonisolated enum DiaDaSemana: Int, CaseIterable, Hashable, Sendable, Codable, Identifiable {
    case segunda = 1, terca, quarta, quinta, sexta, sabado, domingo

    var id: Int { rawValue }

    init(data: Date, calendario: Calendar) {
        // `Calendar` conta domingo = 1, segunda = 2 … sábado = 7.
        let diaDoCalendario = calendario.component(.weekday, from: data)
        self = DiaDaSemana(rawValue: (diaDoCalendario + 5) % 7 + 1)!
    }

    static let todos = Set(allCases)
    static let uteis: Set<DiaDaSemana> = [.segunda, .terca, .quarta, .quinta, .sexta]
    static let fimDeSemana: Set<DiaDaSemana> = [.sabado, .domingo]

    var abreviacao: String {
        switch self {
        case .segunda: "Seg"
        case .terca: "Ter"
        case .quarta: "Qua"
        case .quinta: "Qui"
        case .sexta: "Sex"
        case .sabado: "Sáb"
        case .domingo: "Dom"
        }
    }

    var nome: String {
        switch self {
        case .segunda: "Segunda-feira"
        case .terca: "Terça-feira"
        case .quarta: "Quarta-feira"
        case .quinta: "Quinta-feira"
        case .sexta: "Sexta-feira"
        case .sabado: "Sábado"
        case .domingo: "Domingo"
        }
    }
}

extension Set where Element == DiaDaSemana {
    /// Texto curto para os dias de operação: "Todos os dias", "Seg a Sex", "Seg, Qua, Sex".
    nonisolated var descricao: String {
        switch self {
        case []: "Nenhum dia"
        case DiaDaSemana.todos: "Todos os dias"
        case DiaDaSemana.uteis: "Seg a Sex"
        case DiaDaSemana.uteis.union([.sabado]): "Seg a Sáb"
        case DiaDaSemana.fimDeSemana: "Sáb e Dom"
        default:
            DiaDaSemana.allCases.filter(contains).map(\.abreviacao).joined(separator: ", ")
        }
    }
}
