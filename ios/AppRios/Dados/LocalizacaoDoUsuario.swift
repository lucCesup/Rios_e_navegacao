import CoreLocation
import Foundation

/// Uma leitura da posição do usuário, pedida só quando ele toca em "Perto de mim".
/// Em Debug dá para fixar com `-localizacao -3.1386,-60.0262`, para capturas e testes de interface.
@Observable
final class LocalizacaoDoUsuario {
    nonisolated enum Estado: Equatable, Sendable {
        case desconhecida
        case buscando
        case encontrada(latitude: Double, longitude: Double)
        case negada
        case indisponivel
    }

    private(set) var estado: Estado = .desconhecida
    private let fixa: (latitude: Double, longitude: Double)?

    init(fixa: (latitude: Double, longitude: Double)? = nil) {
        self.fixa = fixa
    }

    static var doLancamento: LocalizacaoDoUsuario {
        #if DEBUG
        let argumentos = ProcessInfo.processInfo.arguments
        if let indice = argumentos.firstIndex(of: "-localizacao"), argumentos.indices.contains(indice + 1) {
            let partes = argumentos[indice + 1].split(separator: ",").compactMap { Double($0) }
            if partes.count == 2 {
                return LocalizacaoDoUsuario(fixa: (partes[0], partes[1]))
            }
        }
        #endif
        return LocalizacaoDoUsuario()
    }

    func localizar(limite: Duration = .seconds(15)) async {
        if let fixa {
            estado = .encontrada(latitude: fixa.latitude, longitude: fixa.longitude)
            return
        }
        estado = .buscando
        // A primeira leitura que vier, ou desiste depois do limite (ex.: GPS sem sinal).
        let resultado = await withTaskGroup(of: Estado?.self) { grupo in
            grupo.addTask { await Self.primeiraLeitura() }
            grupo.addTask {
                try? await Task.sleep(for: limite)
                return nil
            }
            let primeiro = await grupo.next() ?? nil
            grupo.cancelAll()
            return primeiro
        }
        estado = resultado ?? .indisponivel
    }

    @concurrent
    private static func primeiraLeitura() async -> Estado {
        let sessao = CLServiceSession(authorization: .whenInUse)
        defer { sessao.invalidate() }
        do {
            for try await atualizacao in CLLocationUpdate.liveUpdates() {
                if atualizacao.authorizationDenied || atualizacao.authorizationDeniedGlobally {
                    return .negada
                }
                if let local = atualizacao.location {
                    return .encontrada(latitude: local.coordinate.latitude, longitude: local.coordinate.longitude)
                }
            }
        } catch {
            return .indisponivel
        }
        return .indisponivel
    }
}
