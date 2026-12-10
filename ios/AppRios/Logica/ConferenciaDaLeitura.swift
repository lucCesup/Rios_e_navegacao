import Foundation

/// O que o usuário deve conferir num horário lido. Não impede o envio: só destaca o cartão.
nonisolated enum DuvidaNaLeitura: Hashable, Sendable {
    case diasDivergentes, diasNaoLidos, horarioNaoEncontrado, acrescentado

    var mensagem: String {
        switch self {
        case .diasDivergentes: "As duas leituras dos dias não batem. Confira no quadro."
        case .diasNaoLidos: "Os dias não foram lidos no quadro. Confira."
        case .horarioNaoEncontrado: "Este horário não foi achado no texto do quadro. Confira."
        case .acrescentado: "A IA não leu esta saída; ela veio da leitura por regras. Confira."
        }
    }
}

/// Compara o que o Foundation Models leu com a leitura por regras do mesmo texto: preenche o que
/// veio vazio e marca o que diverge, sem escolher um lado.
nonisolated enum ConferenciaDaLeitura {
    static func conferir(_ itens: [HorarioExtraido], com regras: [HorarioExtraido]) -> [HorarioExtraido] {
        var restantes = regras
        var conferidos = itens.map { lido in
            var item = lido
            guard let hora = HorarioDoDia(texto: item.horario),
                  let indice = restantes.firstIndex(where: { HorarioDoDia(texto: $0.horario) == hora })
            else {
                item.duvidas = [.horarioNaoEncontrado]
                return item
            }
            let regra = restantes.remove(at: indice)
            let diasLidos = !regra.duvidas.contains(.diasNaoLidos)
            if item.dias.isEmpty {
                if diasLidos { item.dias = regra.dias }
            } else if !diasLidos {
                item.duvidas.append(.diasNaoLidos)
            } else if item.dias != regra.dias {
                item.duvidas.append(.diasDivergentes)
            }
            if item.embarcacao.isEmpty, !regra.embarcacao.isEmpty {
                item.embarcacao = regra.embarcacao
                // O modelo às vezes põe o barco dentro do destino ("ICOARACI LANCHA").
                if item.destino.normalizadoParaBusca.contains(regra.embarcacao.normalizadoParaBusca) {
                    item.destino = regra.destino
                }
            }
            if item.preco.isEmpty { item.preco = regra.preco }
            return item
        }
        conferidos += restantes.map { regra in
            var item = regra
            item.duvidas = [.acrescentado]
            return item
        }
        return conferidos
    }
}
