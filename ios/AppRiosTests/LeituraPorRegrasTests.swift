import CoreGraphics
import Foundation
import Testing
@testable import AppRios

struct LeituraPorRegrasTests {
    @Test
    func `lê as linhas do quadro de exemplo`() {
        let leitura = LeituraPorRegras.extrair(DadosDeExemplo.textoDoQuadro)
        #expect(leitura.itens.map(\.horario) == ["06:30", "10:00", "14:30", "07:00"])
        #expect(leitura.itens.map(\.destino) == ["CAMARÁ", "CAMARÁ", "CAMARÁ", "P. DE PEDRAS"])
        #expect(leitura.itens[0].dias == DiaDaSemana.todos)
        #expect(leitura.itens[1].dias == DiaDaSemana.uteis)
        #expect(leitura.itens[3].dias == [.segunda, .quarta, .sexta])
        #expect(leitura.itens[1].preco == "R$ 45")
        #expect(leitura.avisos.isEmpty)
    }

    @Test
    func `lê embarcação, preço e zero escrito como letra O`() {
        let leitura = LeituraPorRegras.extrair("06:30 - COTIJUBA - LANCHA COTIJUBA - TODOS OS DIAS - R$ 6,00\nCAMARÁ 14:3O SÁB E DOM 45,00")
        #expect(leitura.itens.count == 2)
        #expect(leitura.itens[0].destino == "COTIJUBA")
        #expect(leitura.itens[0].embarcacao == "LANCHA COTIJUBA")
        #expect(leitura.itens[0].preco == "R$ 6,00")
        #expect(leitura.itens[1].horario == "14:30")
        #expect(leitura.itens[1].dias == DiaDaSemana.fimDeSemana)
    }

    @Test
    func `cabeçalho de destino vale para as linhas seguintes`() {
        let leitura = LeituraPorRegras.extrair("ARAPARI\n07:00  9h30  12h  SEG A SEX\n5\n")
        #expect(leitura.itens.map(\.horario) == ["07:00", "09:30", "12:00"])
        #expect(leitura.itens.allSatisfy { $0.destino == "ARAPARI" && $0.dias == DiaDaSemana.uteis })
        #expect(leitura.avisos == ["Linha 3 ignorada."])
    }

    @Test
    func `lê preço com R$ depois do valor, hora com dois-pontos e h, e barco seguido de diário`() {
        let leitura = LeituraPorRegras.extrair("07:00 CAMARÁ SEG A SÁB 45,72R$\n12:30h ICOARACI SEG A SEX\n16:00 ICOARACI LANCHA DIÁRIO\n08:00 CAMARÁ DOM R$ 12")
        #expect(leitura.itens.map(\.horario) == ["07:00", "12:30", "16:00", "08:00"])
        #expect(leitura.itens.map(\.destino) == ["CAMARÁ", "ICOARACI", "ICOARACI", "CAMARÁ"])
        #expect(leitura.itens.map(\.preco) == ["R$ 45,72", "", "", "R$ 12"])
        #expect(leitura.itens[2].embarcacao == "LANCHA")
        #expect(leitura.itens[2].dias == DiaDaSemana.todos)
        #expect(leitura.avisos.isEmpty)
    }

    @Test
    func `monta as linhas do OCR a partir de caixas fora de ordem`() {
        // Origem embaixo: y maior = mais acima.
        let caixas: [(texto: String, caixa: CGRect)] = [
            ("R$ 32", CGRect(x: 0.8, y: 0.50, width: 0.1, height: 0.05)),
            ("CAMARÁ", CGRect(x: 0.3, y: 0.51, width: 0.2, height: 0.05)),
            ("HORÁRIOS", CGRect(x: 0.3, y: 0.90, width: 0.3, height: 0.05)),
            ("06:30", CGRect(x: 0.1, y: 0.49, width: 0.1, height: 0.05)),
        ]
        #expect(ExtratorNoAparelho.linhas(de: caixas) == ["HORÁRIOS", "06:30  CAMARÁ  R$ 32"])
    }
}
