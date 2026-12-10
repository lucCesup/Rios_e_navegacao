import Foundation

nonisolated struct TerminalProximo: Identifiable, Hashable, Sendable {
    let terminal: Terminal
    let distanciaKm: Double

    var id: Terminal.ID { terminal.id }
}

/// Distâncias até os terminais, sem depender do CoreLocation (para os testes).
nonisolated enum Proximidade {
    private static let raioDaTerraKm = 6371.0

    /// Distância em linha reta (fórmula de haversine).
    static func distanciaKm(latitude: Double, longitude: Double, ate terminal: Terminal) -> Double {
        let (lat1, lat2) = (latitude * .pi / 180, terminal.latitude * .pi / 180)
        let deltaLat = lat2 - lat1
        let deltaLon = (terminal.longitude - longitude) * .pi / 180
        let a = sin(deltaLat / 2) * sin(deltaLat / 2) + cos(lat1) * cos(lat2) * sin(deltaLon / 2) * sin(deltaLon / 2)
        return 2 * raioDaTerraKm * asin(min(1, sqrt(a)))
    }

    static func ordenarPorDistancia(_ terminais: [Terminal], latitude: Double, longitude: Double) -> [TerminalProximo] {
        terminais
            .map { TerminalProximo(terminal: $0, distanciaKm: distanciaKm(latitude: latitude, longitude: longitude, ate: $0)) }
            .sorted { $0.distanciaKm < $1.distanciaKm }
    }
}

extension Formatos {
    /// "850 m", "2,3 km", "41 km".
    nonisolated static func distancia(km: Double) -> String {
        switch km {
        case ..<1: "\(Int((km * 1000 / 10).rounded()) * 10)\u{00A0}m"
        case ..<10: "\(numero(km))\u{00A0}km"
        default: "\(Int(km.rounded()))\u{00A0}km"
        }
    }
}
