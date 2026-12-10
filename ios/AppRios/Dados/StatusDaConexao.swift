import Foundation

/// Se as telas estão vendo dados da rede ou do cache. O repositório com cache atualiza a cada chamada.
@Observable
final class StatusDaConexao {
    /// Quando foram salvos os dados mostrados sem conexão; `nil` quando a última resposta veio da rede.
    private(set) var dadosSalvosEm: Date?

    func registrarOnline() {
        if dadosSalvosEm != nil { dadosSalvosEm = nil }
    }

    func registrarOffline(dadosDe data: Date) {
        dadosSalvosEm = data
    }
}
