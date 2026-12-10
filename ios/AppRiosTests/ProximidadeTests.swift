import Foundation
import Testing
@testable import AppRios

struct ProximidadeTests {
    @Test func `distância entre Belém e Icoaraci é de uns 17 km`() {
        let km = Proximidade.distanciaKm(latitude: DadosDeExemplo.belem.latitude, longitude: DadosDeExemplo.belem.longitude,
                                         ate: DadosDeExemplo.icoaraci)
        #expect((16.5...17.5).contains(km))
    }

    @Test func `distância até o próprio terminal é zero`() {
        let km = Proximidade.distanciaKm(latitude: DadosDeExemplo.manaus.latitude, longitude: DadosDeExemplo.manaus.longitude,
                                         ate: DadosDeExemplo.manaus)
        #expect(km < 0.001)
    }

    @Test func `ordena do mais perto ao mais longe`() {
        // Um pouco ao sul do Porto de Manaus.
        let ordem = Proximidade.ordenarPorDistancia(DadosDeExemplo.terminais, latitude: -3.14, longitude: -60.02)
        #expect(ordem.prefix(2).map(\.terminal.id) == [DadosDeExemplo.manaus.id, DadosDeExemplo.ceasa.id])
        #expect(ordem.last?.terminal.id == DadosDeExemplo.camara.id)
        #expect(zip(ordem, ordem.dropFirst()).allSatisfy { $0.distanciaKm <= $1.distanciaKm })
    }

    @Test(arguments: [(0.004, "0 m"), (0.256, "260 m"), (0.85, "850 m"), (2.34, "2,3 km"), (9.96, "10 km"), (41.4, "41 km")])
    func `formata a distância`(km: Double, esperado: String) {
        #expect(Formatos.distancia(km: km).replacingOccurrences(of: "\u{00A0}", with: " ") == esperado)
    }

    @Test func `o Camará usa a maré de Mosqueiro e os rios não têm estação`() {
        #expect(DadosDeExemplo.condicao(terminal: DadosDeExemplo.camara, data: .now)?.mareEstacao == "Ilha do Mosqueiro")
        #expect(DadosDeExemplo.condicao(terminal: DadosDeExemplo.manaus, data: .now)?.mareEstacao == nil)
    }
}
