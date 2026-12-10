import Foundation

/// Preço digitado pelo usuário na revisão: "R$ 25,00", "25", "25,5", "1.250,00" ou vazio.
nonisolated enum EntradaDePreco: Hashable, Sendable {
    case vazio
    case valor(centavos: Int)
    case invalido

    init(texto: String) {
        var limpo = texto.replacingOccurrences(of: "R$", with: "")
        limpo.removeAll { $0.isWhitespace }
        guard !limpo.isEmpty else {
            self = .vazio
            return
        }
        guard let partes = limpo.wholeMatch(of: /(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d{1,2}))?/),
              let reais = Int(partes.1.replacingOccurrences(of: ".", with: ""))
        else {
            self = .invalido
            return
        }
        let centavos = partes.2.map { $0.count == 1 ? Int($0)! * 10 : Int($0)! } ?? 0
        let (total, estourou) = reais.multipliedReportingOverflow(by: 100)
        self = estourou ? .invalido : .valor(centavos: total + centavos)
    }
}

nonisolated enum Formatos {
    static func preco(centavos: Int) -> String {
        (Decimal(centavos) / 100).formatted(.currency(code: "BRL").locale(.ptBR))
    }

    /// Nome curto para o pino do mapa: o que vem depois do último " de ", " da " ou " do "
    /// ("Terminal Hidroviário de Belém" -> "Belém"). Sem preposição, o nome inteiro.
    static func rotuloCurto(_ nome: String) -> String {
        let fim = [" de ", " da ", " do "]
            .compactMap { nome.range(of: $0, options: .backwards)?.upperBound }
            .max()
        guard let fim, fim < nome.endIndex else { return nome }
        return String(nome[fim...])
    }

    static func duracao(minutos: Int) -> String {
        // Espaço não separável, para "20 h" não quebrar entre o número e a unidade.
        switch (minutos / 60, minutos % 60) {
        case (0, let m): "\(m)\u{00A0}min"
        case (let h, 0): "\(h)\u{00A0}h"
        case (let h, let m): "\(h)\u{00A0}h \(m)\u{00A0}min"
        }
    }

    /// "Hoje", "Amanhã" ou a data curta ("qui., 23 de out.").
    static func dataDeViagem(_ data: Date, agora: Date, calendario: Calendar = .travessias) -> String {
        if calendario.isDate(data, inSameDayAs: agora) { return "Hoje" }
        if let amanha = calendario.date(byAdding: .day, value: 1, to: agora),
           calendario.isDate(data, inSameDayAs: amanha) {
            return "Amanhã"
        }
        let estilo = Date.FormatStyle(locale: calendario.locale ?? .ptBR, calendar: calendario, timeZone: calendario.timeZone)
            .weekday(.abbreviated)
            .day()
            .month(.abbreviated)
        return data.formatted(estilo)
    }

    /// "Hoje, qua 21 out" — o campo de data da tela Início, que mostra o dia da semana junto.
    static func dataComDiaDaSemana(_ data: Date, agora: Date, calendario: Calendar = .travessias) -> String {
        let estilo = Date.FormatStyle(locale: calendario.locale ?? .ptBR, calendar: calendario, timeZone: calendario.timeZone)
            .weekday(.abbreviated)
            .day()
            .month(.abbreviated)
        let completa = data.formatted(estilo)
        let relativa = dataDeViagem(data, agora: agora, calendario: calendario)
        return relativa == completa ? completa : "\(relativa), \(completa)"
    }

    /// "Maré alta 14:20 · vento 18 km/h · chuva 60%", com as partes que a condição trouxer.
    static func detalhesDaCondicao(_ condicao: Condicao) -> String? {
        var partes: [String] = []
        if let mareAlta = condicao.mares?.first(where: { $0.tipo == .alta }) {
            partes.append("Maré alta \(mareAlta.hora)")
        }
        if let vento = condicao.ventoKmh {
            partes.append("vento \(Int(vento.rounded())) km/h")
        }
        if let chuva = condicao.probabilidadeChuvaPct {
            partes.append("chuva \(chuva)%")
        }
        return partes.isEmpty ? nil : partes.joined(separator: " · ")
    }

    /// "chega 09:30", ou "chega amanhã 14:00" / "chega qui. 14:00" quando cai em outra data.
    /// A hora é a local do destino.
    static func chegada(_ chegada: Date, partida: Date, calendarioDoDestino: Calendar) -> String {
        let hora = HorarioDoDia(data: chegada, calendario: calendarioDoDestino).description
        let diaDaPartida = calendarioDoDestino.startOfDay(for: partida)
        let diaDaChegada = calendarioDoDestino.startOfDay(for: chegada)
        let dias = calendarioDoDestino.dateComponents([.day], from: diaDaPartida, to: diaDaChegada).day ?? 0
        switch dias {
        case ...0:
            return "chega \(hora)"
        case 1:
            return "chega no dia seguinte, \(hora)"
        default:
            let estilo = Date.FormatStyle(locale: .ptBR, calendar: calendarioDoDestino, timeZone: calendarioDoDestino.timeZone)
                .weekday(.abbreviated).day()
            return "chega \(chegada.formatted(estilo)), \(hora)"
        }
    }

    /// "hoje às 10:15", "ontem às 18:00" ou "em 19/10 às 08:00", para dizer quando algo foi salvo.
    static func momento(_ data: Date, agora: Date, calendario: Calendar = .travessias) -> String {
        let hora = HorarioDoDia(data: data, calendario: calendario).description
        if calendario.isDate(data, inSameDayAs: agora) { return "hoje às \(hora)" }
        if let ontem = calendario.date(byAdding: .day, value: -1, to: agora), calendario.isDate(data, inSameDayAs: ontem) {
            return "ontem às \(hora)"
        }
        let dia = calendario.dateComponents([.day, .month], from: data)
        return String(format: "em %02d/%02d às %@", dia.day ?? 0, dia.month ?? 0, hora)
    }

    static func numero(_ valor: Double, casas: Int = 1) -> String {
        valor.formatted(.number.precision(.fractionLength(0...casas)).locale(.ptBR))
    }
}
