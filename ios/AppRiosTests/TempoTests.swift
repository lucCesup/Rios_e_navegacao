import Foundation
import Testing
@testable import AppRios

struct HorarioDoDiaTests {
    @Test(arguments: [
        ("07:30", 7, 30), ("7:30", 7, 30), ("7h30", 7, 30), ("7h", 7, 0),
        ("07H00", 7, 0), ("18.45", 18, 45), (" 6:05 ", 6, 5), ("23:59", 23, 59), ("0:00", 0, 0),
    ])
    func `interpreta os formatos comuns dos quadros`(texto: String, hora: Int, minuto: Int) throws {
        let horario = try #require(HorarioDoDia(texto: texto))
        #expect(horario.hora == hora)
        #expect(horario.minuto == minuto)
    }

    @Test(arguments: ["14:3O", "24:00", "7:60", "", "sete e meia", "7:3", "123:00", "7:30h"])
    func `rejeita textos ilegíveis`(texto: String) {
        #expect(HorarioDoDia(texto: texto) == nil)
    }

    @Test func `formata sempre com dois dígitos`() {
        #expect(HorarioDoDia(7, 5).description == "07:05")
        #expect(HorarioDoDia(18, 30).description == "18:30")
    }

    @Test func `ordena pelo horário do dia`() {
        #expect(HorarioDoDia(6, 30) < HorarioDoDia(7, 0))
        #expect(!(HorarioDoDia(14, 0) < HorarioDoDia(9, 59)))
    }

    @Test func `lê a hora no fuso de cada terminal`() throws {
        let meioDiaUTC = try #require(ISO8601DateFormatter().date(from: "2026-10-21T12:00:00Z"))
        #expect(HorarioDoDia(data: meioDiaUTC, calendario: .travessias(fuso: "America/Belem")) == HorarioDoDia(9, 0))
        #expect(HorarioDoDia(data: meioDiaUTC, calendario: .travessias(fuso: "America/Manaus")) == HorarioDoDia(8, 0))
    }

    @Test func `põe o horário na data, no fuso do calendário`() throws {
        let manaus = Calendar.travessias(fuso: "America/Manaus")
        let dia = try #require(manaus.date(from: DateComponents(year: 2026, month: 10, day: 21, hour: 12)))
        let partida = HorarioDoDia(18, 0).na(dia, calendario: manaus)
        #expect(partida == ISO8601DateFormatter().date(from: "2026-10-21T22:00:00Z"))
    }
}

struct DiaDaSemanaTests {
    @Test(arguments: [(19, DiaDaSemana.segunda), (21, .quarta), (24, .sabado), (25, .domingo)])
    func `converte a data no dia ISO do contrato`(dia: Int, esperado: DiaDaSemana) throws {
        let data = try #require(Calendar.travessias.date(from: DateComponents(year: 2026, month: 10, day: dia, hour: 12)))
        #expect(DiaDaSemana(data: data, calendario: .travessias) == esperado)
    }

    @Test func `segue a numeração ISO, 1 = segunda e 7 = domingo`() {
        #expect(DiaDaSemana.segunda.rawValue == 1)
        #expect(DiaDaSemana.domingo.rawValue == 7)
    }

    @Test(arguments: [
        (DiaDaSemana.todos, "Todos os dias"),
        (DiaDaSemana.uteis, "Seg a Sex"),
        (DiaDaSemana.fimDeSemana, "Sáb e Dom"),
        (DiaDaSemana.uteis.union([.sabado]), "Seg a Sáb"),
        ([.domingo, .segunda, .quarta], "Seg, Qua, Dom"),
        ([], "Nenhum dia"),
    ] as [(Set<DiaDaSemana>, String)])
    func `descreve os dias de operação`(dias: Set<DiaDaSemana>, esperado: String) {
        #expect(dias.descricao == esperado)
    }
}
