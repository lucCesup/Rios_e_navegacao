import Foundation

/// As rotas que o usuário marcou com estrela, guardadas no aparelho.
/// Guarda a rota inteira, e não só o `id`, para a aba abrir e listar sem rede.
@MainActor @Observable
final class Favoritos {
    private static let chave = "rotas-favoritas"
    private let defaults: UserDefaults

    /// A favoritada mais recentemente fica no topo.
    private(set) var rotas: [Rota] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let dados = defaults.data(forKey: Self.chave),
           let salvas = try? JSONDecoder().decode([Rota].self, from: dados) {
            rotas = salvas
        }
    }

    func contem(_ id: Rota.ID) -> Bool {
        rotas.contains { $0.id == id }
    }

    /// Favorita a rota, ou tira dos favoritos se já estiver lá.
    func alternar(_ rota: Rota) {
        if contem(rota.id) {
            remover(rota.id)
        } else {
            rotas.insert(rota, at: 0)
            salvar()
        }
    }

    func remover(_ id: Rota.ID) {
        rotas.removeAll { $0.id == id }
        salvar()
    }

    private func salvar() {
        guard let dados = try? JSONEncoder().encode(rotas) else { return }
        defaults.set(dados, forKey: Self.chave)
    }
}

#if DEBUG
extension Favoritos {
    /// Favoritos de exemplo, num armazenamento descartável, para a vitrine e as capturas.
    static func deExemplo(_ rotas: [Rota] = Array(DadosDeExemplo.rotas.prefix(3))) -> Favoritos {
        let favoritos = Favoritos(defaults: UserDefaults(suiteName: "vitrine-favoritos")!)
        favoritos.rotas = rotas
        return favoritos
    }
}
#endif
