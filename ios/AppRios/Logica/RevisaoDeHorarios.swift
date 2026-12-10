import Foundation

nonisolated enum ProblemaNoHorario: Hashable, Sendable {
    case horarioInvalido, destinoVazio, semDias, precoInvalido

    var mensagem: String {
        switch self {
        case .horarioInvalido: "Horário ilegível. Use o formato 07:30."
        case .destinoVazio: "Falta o destino."
        case .semDias: "Escolha pelo menos um dia."
        case .precoInvalido: "Preço ilegível. Use 25,00 ou deixe em branco."
        }
    }
}

nonisolated enum ErroDeRevisao: Error, Hashable {
    case semHorarios
    case horariosComProblema(quantidade: Int)
    /// A API aceita de 1 a 50 itens por contribuição.
    case horariosDemais
}

/// Validação dos horários lidos da foto antes de enviar.
nonisolated enum RevisaoDeHorarios {
    static let maximoDeItens = 50

    static func problemas(em item: HorarioExtraido) -> [ProblemaNoHorario] {
        var problemas: [ProblemaNoHorario] = []
        if HorarioDoDia(texto: item.horario) == nil { problemas.append(.horarioInvalido) }
        if item.destino.trimmingCharacters(in: .whitespaces).isEmpty { problemas.append(.destinoVazio) }
        if item.dias.isEmpty { problemas.append(.semDias) }
        if EntradaDePreco(texto: item.preco) == .invalido { problemas.append(.precoInvalido) }
        return problemas
    }

    static func quantidadeComProblema(_ itens: [HorarioExtraido]) -> Int {
        itens.count { !problemas(em: $0).isEmpty }
    }

    /// Acha o terminal que o texto do quadro nomeia ("CAMARÁ" → Porto de Camará), sem diferenciar
    /// maiúsculas nem acentos. Sem certeza, devolve `nil` e o backend tenta pelo texto.
    static func reconhecerDestino(_ texto: String, entre terminais: [Terminal]) -> Terminal? {
        let procurado = texto.normalizadoParaBusca
        guard procurado.count >= 3 else { return nil }
        let candidatos = terminais.filter { terminal in
            terminal.nome.normalizadoParaBusca.contains(procurado) || terminal.cidade.normalizadoParaBusca.contains(procurado)
        }
        if candidatos.count == 1 { return candidatos[0] }
        guard candidatos.isEmpty else { return nil }
        // Letra trocada pelo OCR ("COTIJUDA"): uma troca numa palavra do nome, se só um terminal servir.
        guard procurado.count >= 6 else { return nil }
        let parecidos = terminais.filter { terminal in
            (terminal.nome + " " + terminal.cidade).normalizadoParaBusca.split(separator: " ")
                .contains { $0.count >= 6 && umaTroca(procurado, String($0)) }
        }
        return parecidos.count == 1 ? parecidos[0] : nil
    }

    /// Mesmo tamanho e uma só letra diferente.
    private static func umaTroca(_ a: String, _ b: String) -> Bool {
        a.count == b.count && zip(a, b).count { $0 != $1 } == 1
    }

    static func montarContribuicao(
        terminalID: Terminal.ID,
        itens: [HorarioExtraido],
        metodo: MetodoDeExtracao,
        textoOCR: String?,
        destinosConhecidos: [Terminal]
    ) throws(ErroDeRevisao) -> NovaContribuicao {
        guard !itens.isEmpty else { throw .semHorarios }
        guard itens.count <= maximoDeItens else { throw .horariosDemais }
        let comProblema = quantidadeComProblema(itens)
        guard comProblema == 0 else { throw .horariosComProblema(quantidade: comProblema) }

        let convertidos = itens.map { item in
            let destino = item.destino.trimmingCharacters(in: .whitespaces)
            let embarcacao = item.embarcacao.trimmingCharacters(in: .whitespaces)
            let preco: Int? = if case .valor(let centavos) = EntradaDePreco(texto: item.preco) { centavos } else { nil }
            return ItemDeContribuicao(
                destinoTexto: destino,
                destinoID: reconhecerDestino(destino, entre: destinosConhecidos)?.id,
                // Validado acima por `problemas(em:)`.
                horaSaida: HorarioDoDia(texto: item.horario)!,
                diasSemana: item.dias,
                embarcacaoTexto: embarcacao.isEmpty ? nil : embarcacao,
                precoCentavos: preco
            )
        }
        return NovaContribuicao(terminalID: terminalID, metodoExtracao: metodo, textoOCR: textoOCR, itens: convertidos)
    }
}
