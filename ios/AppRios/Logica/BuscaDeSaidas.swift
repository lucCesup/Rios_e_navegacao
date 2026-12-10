import Foundation

nonisolated enum StatusDaSaida: Hashable, Sendable {
    case normal, proxima, jaSaiu
}

/// Trecho do mapa entre dois terminais, sem sentido (ida e volta viram um só).
nonisolated struct Trecho: Identifiable, Hashable, Sendable {
    let a: Terminal
    let b: Terminal

    var id: String { "\(a.id)|\(b.id)" }
}

extension Saida {
    /// A duração da saída, ou a da rota quando a saída não traz.
    nonisolated var duracaoMin: Int? { duracaoEstimadaMin ?? rota.duracaoEstimadaMin }
}

/// Regras de tela sobre as saídas que a API devolve. Funções puras, para poderem ser testadas.
nonisolated enum BuscaDeSaidas {
    /// A primeira saída de hoje que ainda não partiu. A lista vem ordenada por `partidaEm`.
    /// Em outra data não há "próxima": o selo só faz sentido para quem está indo agora.
    static func proximaSaida(em saidas: [Saida], agora: Date) -> Saida.ID? {
        saidas.first { saida in
            saida.partidaEm >= agora && saida.rota.origem.calendario.isDate(saida.partidaEm, inSameDayAs: agora)
        }?.id
    }

    static func status(de saida: Saida, proximaID: Saida.ID?, agora: Date) -> StatusDaSaida {
        if saida.id == proximaID { return .proxima }
        return saida.partidaEm < agora ? .jaSaiu : .normal
    }

    /// Horários de uma rota que operam num dia da semana, em ordem de saída.
    static func horarios(_ horarios: [Horario], noDia dia: DiaDaSemana) -> [Horario] {
        horarios.filter { $0.diasSemana.contains(dia) }.sorted { $0.horaSaida < $1.horaSaida }
    }

    /// Terminais que têm pelo menos uma rota saindo deles, em ordem alfabética.
    static func origens(rotas: [Rota]) -> [Terminal] {
        semRepetir(rotas.map(\.origem))
    }

    static func destinos(partindoDe origemID: Terminal.ID, rotas: [Rota]) -> [Terminal] {
        semRepetir(rotas.filter { $0.origem.id == origemID }.map(\.destino))
    }

    static func trechos(rotas: [Rota]) -> [Trecho] {
        var vistos = Set<String>()
        var resultado: [Trecho] = []
        for rota in rotas {
            let par = [rota.origem, rota.destino].sorted { $0.id < $1.id }
            let trecho = Trecho(a: par[0], b: par[1])
            if vistos.insert(trecho.id).inserted {
                resultado.append(trecho)
            }
        }
        return resultado
    }

    private static func semRepetir(_ terminais: [Terminal]) -> [Terminal] {
        var vistos = Set<Terminal.ID>()
        return terminais
            .filter { vistos.insert($0.id).inserted }
            .sorted { $0.nome.localizedStandardCompare($1.nome) == .orderedAscending }
    }
}

/// Hoje a lista pode começar agora (parâmetro `a_partir_de`) ou mostrar o dia inteiro.
nonisolated enum JanelaDaBusca: Hashable, Sendable {
    case aPartirDeAgora, diaInteiro
}

/// Por que a lista veio vazia: muda o texto e as saídas oferecidas na tela.
nonisolated enum MotivoDoVazio: Hashable, Sendable {
    /// Hoje, a partir de agora: as saídas do dia já partiram (ou não há nenhuma).
    case nenhumaNoRestoDoDia
    case nenhumaNoDia
}

extension BuscaDeSaidas {
    static func ehHoje(_ data: Date, origem: Terminal, agora: Date) -> Bool {
        origem.calendario.isDate(data, inSameDayAs: agora)
    }

    /// A consulta que vai para a API. A janela só vale para hoje; em outra data a busca é sempre do dia inteiro.
    static func consulta(
        origem: Terminal,
        destinoID: Terminal.ID?,
        data: Date,
        janela: JanelaDaBusca,
        agora: Date
    ) -> ConsultaDeSaidas {
        let aPartirDe = janela == .aPartirDeAgora && ehHoje(data, origem: origem, agora: agora)
            ? HorarioDoDia(data: agora, calendario: origem.calendario)
            : nil
        return ConsultaDeSaidas(origemID: origem.id, destinoID: destinoID, data: data, aPartirDe: aPartirDe)
    }

    static func motivoDoVazio(_ consulta: ConsultaDeSaidas) -> MotivoDoVazio {
        consulta.aPartirDe == nil ? .nenhumaNoDia : .nenhumaNoRestoDoDia
    }

    /// O dia anterior ou seguinte na barra de datas. Não volta para antes de hoje.
    static func diaVizinho(de data: Date, dias: Int, agora: Date, calendario: Calendar) -> Date? {
        guard let vizinho = calendario.date(byAdding: .day, value: dias, to: data) else { return nil }
        return calendario.startOfDay(for: vizinho) < calendario.startOfDay(for: agora) ? nil : vizinho
    }

    /// Destinos presentes nos resultados, para filtrar quando a busca foi para "qualquer destino".
    static func destinos(em saidas: [Saida]) -> [Terminal] {
        var vistos = Set<Terminal.ID>()
        return saidas.map(\.rota.destino)
            .filter { vistos.insert($0.id).inserted }
            .sorted { $0.nome.localizedStandardCompare($1.nome) == .orderedAscending }
    }

    /// Onde a lista do dia inteiro começa: na saída anterior à próxima, inteira, como contexto
    /// do que acabou de sair. Se a próxima é a primeira, começa nela.
    static func alvoDaRolagem(em saidas: [Saida], agora: Date) -> Saida.ID? {
        guard let proximaID = proximaSaida(em: saidas, agora: agora),
              let indice = saidas.firstIndex(where: { $0.id == proximaID })
        else { return nil }
        return saidas[max(indice - 1, 0)].id
    }

    static func filtrar(_ saidas: [Saida], destinoID: Terminal.ID?) -> [Saida] {
        guard let destinoID else { return saidas }
        return saidas.filter { $0.rota.destino.id == destinoID }
    }
}
