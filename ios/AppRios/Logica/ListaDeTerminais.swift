import Foundation

extension String {
    /// Para comparar textos sem diferenciar maiúsculas nem acentos ("CAMARÁ" = "camara").
    nonisolated var normalizadoParaBusca: String {
        folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .ptBR)
            .trimmingCharacters(in: .whitespaces)
    }
}

nonisolated struct GrupoDeTerminais: Identifiable, Hashable, Sendable {
    let cidade: String
    let uf: String
    let terminais: [Terminal]

    var id: String { "\(cidade)-\(uf)" }
}

/// Lista de terminais na tela de escolha: filtro por texto e agrupamento por cidade,
/// na mesma ordem que `GET /v1/terminais` (cidade, depois nome).
nonisolated enum ListaDeTerminais {
    static func filtrar(_ terminais: [Terminal], texto: String) -> [Terminal] {
        let procurado = texto.normalizadoParaBusca
        guard !procurado.isEmpty else { return terminais }
        return terminais.filter {
            $0.nome.normalizadoParaBusca.contains(procurado) || $0.cidade.normalizadoParaBusca.contains(procurado)
        }
    }

    static func agrupadosPorCidade(_ terminais: [Terminal]) -> [GrupoDeTerminais] {
        Dictionary(grouping: terminais) { "\($0.cidade)|\($0.uf)" }
            .values
            .map { doGrupo in
                GrupoDeTerminais(
                    cidade: doGrupo[0].cidade,
                    uf: doGrupo[0].uf,
                    terminais: doGrupo.sorted { $0.nome.localizedStandardCompare($1.nome) == .orderedAscending }
                )
            }
            .sorted { $0.cidade.localizedStandardCompare($1.cidade) == .orderedAscending }
    }
}
