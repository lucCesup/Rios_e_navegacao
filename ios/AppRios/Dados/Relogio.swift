import SwiftUI

/// Hora "de agora" das telas. Em Debug dá para fixar com `-agora 2026-10-21T22:00:00-03:00`,
/// para as capturas de tela e os testes da coordenação não dependerem da hora real.
nonisolated struct Relogio: Sendable {
    var fixo: Date? = nil

    var agora: Date { fixo ?? .now }

    static var doLancamento: Relogio {
        #if DEBUG
        let argumentos = ProcessInfo.processInfo.arguments
        if let indice = argumentos.firstIndex(of: "-agora"), argumentos.indices.contains(indice + 1),
           let data = ISO8601DateFormatter().date(from: argumentos[indice + 1]) {
            return Relogio(fixo: data)
        }
        #endif
        return Relogio()
    }
}

extension EnvironmentValues {
    @Entry var relogio = Relogio()
}
