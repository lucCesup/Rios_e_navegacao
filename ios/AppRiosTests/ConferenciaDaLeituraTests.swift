import Foundation
import Testing
@testable import AppRios

struct ConferenciaDaLeituraTests {
    private func conferir(_ itens: [HorarioExtraido], texto: String) -> [HorarioExtraido] {
        ConferenciaDaLeitura.conferir(itens, com: LeituraPorRegras.extrair(texto).itens)
    }

    @Test
    func `leitura igual à das regras não levanta dúvida`() {
        let lido = [HorarioExtraido(horario: "06:30", destino: "Arapari", dias: DiaDaSemana.uteis)]
        #expect(conferir(lido, texto: "06:30 ARAPARI SEG A SEX")[0].duvidas.isEmpty)
    }

    @Test
    func `dias diferentes viram dúvida e ficam como o modelo leu`() {
        let lido = [HorarioExtraido(horario: "9:40", destino: "Arapari", dias: [.terca, .quarta])]
        let item = conferir(lido, texto: "09:40 ARAPARI TER QUI")[0]
        #expect(item.dias == [.terca, .quarta])
        #expect(item.duvidas == [.diasDivergentes])
    }

    @Test
    func `dias vazios são preenchidos com os do quadro`() {
        let lido = [HorarioExtraido(horario: "09:00", destino: "Cotijuba")]
        let item = conferir(lido, texto: "COTIJUBA\n09:00\nTODOS OS DIAS")[0]
        #expect(item.dias == DiaDaSemana.todos)
        #expect(item.duvidas.isEmpty)
    }

    @Test
    func `dias que ninguém leu viram dúvida`() {
        let lido = [HorarioExtraido(horario: "09:00", destino: "Cotijuba", dias: DiaDaSemana.todos)]
        #expect(conferir(lido, texto: "09:00 COTIJUBA")[0].duvidas == [.diasNaoLidos])
        let vazio = [HorarioExtraido(horario: "09:00", destino: "Cotijuba")]
        #expect(conferir(vazio, texto: "09:00 COTIJUBA")[0].dias.isEmpty, "sem dias no quadro, quem escolhe é o usuário")
    }

    @Test
    func `item que não está no texto é marcado e saída esquecida é acrescentada`() {
        let lido = [
            HorarioExtraido(horario: "07:00", destino: "Camará", dias: [.domingo]),
            HorarioExtraido(horario: "07:00", destino: "SEGA", dias: DiaDaSemana.todos),
        ]
        let itens = conferir(lido, texto: "07:00 CAMARÁ DOM\n08:00 CAMARÁ SÁB")
        #expect(itens.map(\.horario) == ["07:00", "07:00", "08:00"])
        #expect(itens.map(\.duvidas) == [[], [.horarioNaoEncontrado], [.acrescentado]])
    }

    @Test
    func `barco dentro do destino é separado`() {
        let lido = [HorarioExtraido(horario: "16:00", destino: "ICOARACI LANCHA DIÁRIO")]
        let item = conferir(lido, texto: "16:00 ICOARACI LANCHA DIÁRIO")[0]
        #expect(item.destino == "ICOARACI")
        #expect(item.embarcacao == "LANCHA")
        #expect(item.dias == DiaDaSemana.todos)
    }

    @Test
    func `sem nada reconhecido pelas regras, a leitura do modelo fica, mas marcada`() {
        let lido = [HorarioExtraido(horario: "09:00", destino: "Cotijuba", dias: DiaDaSemana.todos)]
        #expect(ConferenciaDaLeitura.conferir(lido, com: [])[0].duvidas == [.horarioNaoEncontrado])
    }

    @Test
    func `regras marcam os dias que não leram`() {
        let itens = LeituraPorRegras.extrair("08:00 CAMARÁ POM\n09:00 CAMARÁ\nDOM").itens
        #expect(itens.map(\.duvidas) == [[.diasNaoLidos], []])
    }

    @Test(arguments: [("CAMAKÁ", 3), ("COTIJUDA", 4), ("ARAPARl", 5)])
    func `destino com uma letra trocada é reconhecido`(texto: String, id: Int) {
        #expect(RevisaoDeHorarios.reconhecerDestino(texto, entre: DadosDeExemplo.terminais)?.id == id)
    }
}
