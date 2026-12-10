import Foundation

/// Leitura do texto do OCR por regras, sem IA: porte enxuto do `ExtratorRegras` do backend
/// (`backend/app/extracao.py`). Entende uma saída por linha (ou vários horários na mesma
/// linha), cabeçalho de destino, dias, preço e a embarcação. Não precisa ser perfeito:
/// a revisão do usuário corrige o resto.
nonisolated enum LeituraPorRegras {
    static func extrair(_ texto: String) -> (itens: [HorarioExtraido], avisos: [String]) {
        var itens: [HorarioExtraido] = []
        var avisos: [String] = []
        var destinoAtual: String?
        var anteriores: [Int] = []  // índices dos itens da última linha com horário
        var avisoSemDias: String?  // sai da lista se a linha seguinte trouxer os dias

        for (indice, bruta) in texto.components(separatedBy: .newlines).enumerated() {
            let numero = indice + 1
            guard !bruta.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            var linha = Linha(bruta.split(separator: " ").joined(separator: " "))

            let preco = linha.tirar(Padroes.preco).first.map { precoNormalizado(linha.texto($0)) }
            let horarios = horarios(linha.tirar(Padroes.hora), em: linha)
            let embarcacao = linha.tirar(Padroes.embarcacao).first
                .map { linha.texto($0).split(separator: " ").joined(separator: " ").uppercased() }
            let dias = dias(de: &linha)
            let destino = linha.sobra()

            if horarios.isEmpty {
                let temDigito = linha.original.contains(where: \.isNumber)
                if !anteriores.isEmpty, destino == nil, !dias.isEmpty || preco != nil || embarcacao != nil {
                    // Continuação da linha anterior ("CAMARÁ 06:30" / "SEG A SEX R$ 45").
                    for i in anteriores {
                        if !dias.isEmpty, avisoSemDias != nil {
                            itens[i].dias = dias
                            itens[i].duvidas = []
                        }
                        if itens[i].preco.isEmpty, let preco { itens[i].preco = preco }
                        if itens[i].embarcacao.isEmpty, let embarcacao { itens[i].embarcacao = embarcacao }
                    }
                    if !dias.isEmpty, let aviso = avisoSemDias { avisos.removeAll { $0 == aviso } }
                    avisoSemDias = nil
                } else if let destino, !temDigito, dias.isEmpty {
                    destinoAtual = destino  // cabeçalho: vale para as linhas seguintes
                    anteriores = []
                } else {
                    avisos.append("Linha \(numero) ignorada.")
                }
                continue
            }

            guard let destinoDaLinha = destino ?? destinoAtual else {
                avisos.append("Linha \(numero) ignorada.")
                anteriores = []
                continue
            }
            avisoSemDias = nil
            var diasDaLinha = dias
            if diasDaLinha.isEmpty {
                diasDaLinha = DiaDaSemana.todos
                let aviso = "Linha \(numero) sem dias da semana; considerado todos os dias, confira."
                avisoSemDias = aviso
                avisos.append(aviso)
            }
            anteriores = []
            for horario in horarios {
                anteriores.append(itens.count)
                var item = HorarioExtraido(horario: horario, destino: destinoDaLinha, dias: diasDaLinha,
                                           embarcacao: embarcacao ?? "", preco: preco ?? "")
                if avisoSemDias != nil { item.duvidas = [.diasNaoLidos] }
                itens.append(item)
            }
        }
        return (itens, avisos)
    }

    // MARK: - Horários e dias

    /// "06:30", "6h30", "10h" e "14:3O" (letra O no lugar do zero) viram "HH:MM".
    private static func horarios(_ achados: [NSTextCheckingResult], em linha: Linha) -> [String] {
        achados.compactMap { achado in
            let hora = linha.grupo(achado, 1).replacingOccurrences(of: "o", with: "0")
            let minuto = (linha.grupo(achado, 2).nonEmpty ?? linha.grupo(achado, 3).nonEmpty ?? "00")
                .replacingOccurrences(of: "o", with: "0")
            guard let h = Int(hora), let m = Int(minuto), h < 24, m < 60 else { return nil }
            return String(format: "%02d:%02d", h, m)
        }
    }

    /// "45,72R$" vira "R$ 45,72"; os outros formatos ficam como estão no quadro.
    private static func precoNormalizado(_ texto: String) -> String {
        let preco = texto.uppercased()
        guard preco.hasSuffix("$"), let valor = preco.split(separator: "R").first else { return preco }
        return "R$ " + valor.trimmingCharacters(in: .whitespaces)
    }

    private static func dias(de linha: inout Linha) -> Set<DiaDaSemana> {
        var dias: Set<DiaDaSemana> = []
        if !linha.tirar(Padroes.todos).isEmpty { dias.formUnion(DiaDaSemana.todos) }
        if !linha.tirar(Padroes.fimDeSemana).isEmpty { dias.formUnion(DiaDaSemana.fimDeSemana) }
        for faixa in linha.tirar(Padroes.faixa) {
            guard let inicio = dia(linha.grupo(faixa, 1)), let fim = dia(linha.grupo(faixa, 2)) else { continue }
            let (a, b) = (inicio.rawValue, fim.rawValue)
            let sequencia = a <= b ? Array(a...b) : Array(a...7) + Array(1...b)
            dias.formUnion(sequencia.compactMap(DiaDaSemana.init(rawValue:)))
        }
        for achado in linha.tirar(Padroes.diaSolto) {
            if let d = dia(linha.texto(achado)) { dias.insert(d) }
        }
        return dias
    }

    private static func dia(_ texto: String) -> DiaDaSemana? {
        switch texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .trimmingCharacters(in: CharacterSet(charactersIn: ". ")).prefix(3) {
        case "seg": .segunda
        case "ter": .terca
        case "qua": .quarta
        case "qui": .quinta
        case "sex": .sexta
        case "sab": .sabado
        case "dom": .domingo
        default: nil
        }
    }

    // MARK: - Padrões

    private enum Padroes {
        static let dia = #"(?:segunda|terca|quarta|quinta|sexta|sabado|domingo|seg|ter|qua|qui|sex|sab|dom)"#
        static let hora = regex(#"(?<![\w$,])([0-2o]?[\do])\s*(?::\s*([0-5o][\do])(?:\s?h(?:rs?|s)?)?|h\s*([0-5o][\do])?)(?![\w:])"#)
        static let preco = regex(#"(?<![\d:])\d{1,4}[.,]\d{2}\s*r\s?\$(?!\s*\d)|r\s?\$\s*\d{1,4}(?:[.,]\d{2})?|(?<![\d:])\d{1,4},\d{2}(?!\d)"#)
        static let todos = regex(#"\btodos\s+os\s+dias\b|\bdiariamente\b|\bdiari[oa]\b"#)
        static let fimDeSemana = regex(#"\bfim\s+de\s+semana\b|\bfds\b"#)
        static let faixa = regex(#"\b(\#(dia))\b\.?\s*(?:\ba\b|\bate\b|-)\s*\b(\#(dia))\b"#)
        static let diaSolto = regex(#"\b\#(dia)\b\.?"#)
        private static let fimDoNome = #"(?=\s{2,}|\s*[-|;,]|\s*$|\s+\#(dia)\b|\s+todos\s+os\b|\s+diari)"#
        static let embarcacao = regex(
            #"\b(?:lancha|n/m|b/m|n\.m\.?|ferry|balsa|expresso|barco)(?:\s+(?!diari|todos\s+os\b|\#(dia)\b)[a-z0-9][a-z0-9. ]*?)?"# + fimDoNome)

        static func regex(_ padrao: String) -> NSRegularExpression {
            // Os padrões são fixos; um erro aqui é de programação.
            try! NSRegularExpression(pattern: padrao)
        }
    }

    /// Palavras que sobram sem serem destino ("SÁB E DOM", "SAÍDAS:").
    private static let sobras: Set<String> = [
        "e", "a", "as", "ate", "ao", "de", "da", "do", "das", "dos", "h", "hs", "partida", "partidas",
        "saida", "saidas", "horario", "horarios", "via", "para", "destino",
    ]

    /// Uma linha do quadro sendo lida: o que já foi reconhecido é marcado como usado.
    private struct Linha {
        let original: String
        let caracteres: [Character]
        /// Minúsculas e sem acento, com um caractere por caractere do original.
        let base: [Character]
        var usado: [Bool]

        init(_ texto: String) {
            original = texto
            caracteres = Array(texto)
            base = caracteres.map { c in
                let f = String(c).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
                return f.utf16.count == 1 ? Character(f) : "#"
            }
            usado = Array(repeating: false, count: caracteres.count)
        }

        private var livre: String {
            String(zip(base, usado).map { $1 ? " " : $0 })
        }

        mutating func tirar(_ padrao: NSRegularExpression) -> [NSTextCheckingResult] {
            let texto = livre
            let achados = padrao.matches(in: texto, range: NSRange(texto.startIndex..., in: texto))
            for achado in achados { for i in achado.range.location..<achado.range.location + achado.range.length { usado[i] = true } }
            return achados
        }

        /// Texto original coberto pelo achado (a base tem o mesmo tamanho do original).
        func texto(_ achado: NSTextCheckingResult) -> String {
            String(caracteres[achado.range.location..<achado.range.location + achado.range.length])
        }

        func grupo(_ achado: NSTextCheckingResult, _ n: Int) -> String {
            let r = achado.range(at: n)
            return r.location == NSNotFound ? "" : String(base[r.location..<r.location + r.length])
        }

        /// O texto que ninguém reconheceu, com os acentos originais: é o destino.
        func sobra() -> String? {
            let letras = String(zip(caracteres, usado).map { c, u in !u && (c.isLetter || c == "." || c == " ") ? c : " " })
            var palavras = letras.split(separator: " ").map(String.init).filter { !$0.trimmingCharacters(in: ["."]).isEmpty }
            func simples(_ p: String) -> String {
                p.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).trimmingCharacters(in: [".", ":"])
            }
            if palavras.allSatisfy({ sobras.contains(simples($0)) }) { return nil }
            while let primeira = palavras.first, ["para", "destino"].contains(simples(primeira)) { palavras.removeFirst() }
            let destino = palavras.joined(separator: " ").uppercased().trimmingCharacters(in: [" ", "."])
            return destino.isEmpty ? nil : destino
        }
    }
}

nonisolated private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
