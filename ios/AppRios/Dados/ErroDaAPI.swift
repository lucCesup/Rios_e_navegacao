import Foundation

/// Erros da API, pelo `codigo` do envelope. O `mensagem` da API é técnico e não vai para a tela.
nonisolated enum ErroDaAPI: Error, Hashable, Sendable {
    /// Sem internet ou servidor fora do ar.
    case semConexao
    case requisicaoInvalida
    case naoEncontrado
    case conflito
    /// `detalhes[].campo` do 422, ex.: "itens[0].hora_saida".
    case validacao(campos: [String])
    case indisponivel
    case erroInterno

    /// Índices dos itens de contribuição apontados num erro de validação.
    var itensComErro: Set<Int> {
        guard case .validacao(let campos) = self else { return [] }
        return Set(campos.compactMap { campo in
            campo.firstMatch(of: /itens\[(\d+)\]/).flatMap { Int($0.1) }
        })
    }
}
