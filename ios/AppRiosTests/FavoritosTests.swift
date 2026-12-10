import Foundation
import Testing
@testable import AppRios

@MainActor
@Suite("Favoritos")
struct FavoritosTests {
    /// Um UserDefaults só deste teste, para não encostar no do app.
    private func defaultsLimpo() -> UserDefaults {
        let defaults = UserDefaults(suiteName: "testes-favoritos-\(UUID().uuidString)")!
        defaults.removePersistentDomain(forName: defaults.description)
        return defaults
    }

    @Test func `favoritar e desfavoritar a mesma rota`() {
        let favoritos = Favoritos(defaults: defaultsLimpo())
        let rota = DadosDeExemplo.rotas[0]
        #expect(!favoritos.contem(rota.id))

        favoritos.alternar(rota)
        #expect(favoritos.contem(rota.id))
        #expect(favoritos.rotas.count == 1)

        favoritos.alternar(rota)
        #expect(!favoritos.contem(rota.id))
        #expect(favoritos.rotas.isEmpty)
    }

    @Test func `a última favoritada fica no topo`() {
        let favoritos = Favoritos(defaults: defaultsLimpo())
        for rota in DadosDeExemplo.rotas.prefix(3) { favoritos.alternar(rota) }
        #expect(favoritos.rotas.map(\.id) == DadosDeExemplo.rotas.prefix(3).map(\.id).reversed())
    }

    @Test func `continua favoritada depois de fechar o app`() {
        let defaults = defaultsLimpo()
        let rota = DadosDeExemplo.rotas[1]
        Favoritos(defaults: defaults).alternar(rota)

        let depoisDeAbrirDeNovo = Favoritos(defaults: defaults)
        #expect(depoisDeAbrirDeNovo.rotas.map(\.id) == [rota.id])
        // A rota salva traz os nomes, para a lista abrir sem rede.
        #expect(depoisDeAbrirDeNovo.rotas[0].origem.nome == rota.origem.nome)
    }

    @Test func `remover uma rota não mexe nas outras`() {
        let favoritos = Favoritos(defaults: defaultsLimpo())
        let rotas = Array(DadosDeExemplo.rotas.prefix(2))
        for rota in rotas { favoritos.alternar(rota) }
        favoritos.remover(rotas[0].id)
        #expect(favoritos.rotas.map(\.id) == [rotas[1].id])
    }
}
