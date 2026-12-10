import Foundation
import Testing
@testable import AppRios

/// Decodificação das respostas do contrato (exemplos de `docs/api-contract.md`) e mapeamento dos erros.
struct RepositorioDaAPITests {
    private let terminal = """
    {"id": 1, "nome": "Terminal Hidroviário de Belém", "cidade": "Belém", "uf": "PA", "latitude": -1.4499,
     "longitude": -48.5009, "fuso_horario": "America/Belem"}
    """

    @Test func decodificaUmaSaida() throws {
        let json = """
        {"horario_id": 55, "rota": {"id": 10, "origem": \(terminal), "destino": \(terminal),
         "duracao_estimada_min": 180, "ativa": true},
         "data": "2026-10-21", "hora_saida": "06:30", "partida_em": "2026-10-21T06:30:00-03:00",
         "chegada_estimada_em": "2026-10-21T09:30:00-03:00", "duracao_estimada_min": 180,
         "embarcacao": {"id": 3, "nome": "Lancha Rápida Marajó", "tipo": "lancha", "operador": "Navegação Exemplo Ltda."},
         "preco_centavos": 4500, "observacao": null, "fonte": "oficial", "confirmacoes": null,
         "atualizado_em": "2026-10-21T13:00:00Z"}
        """
        let saida = try JSONDecoder.daAPI.decode(Saida.self, from: Data(json.utf8))
        #expect(saida.horarioID == 55)
        #expect(saida.horaSaida == HorarioDoDia(6, 30))
        #expect(saida.precoCentavos == 4500)
        #expect(saida.rota.origem.fusoHorario == "America/Belem")
        #expect(saida.chegadaEstimadaEm?.timeIntervalSince(saida.partidaEm) == 10800)
    }

    @Test func decodificaUmaCondicaoComDataSimples() throws {
        let json = """
        {"terminal_id": 1, "data": "2026-10-21", "classificacao": "atencao", "chuva_mm": 12.5,
         "probabilidade_chuva_pct": 70, "vento_kmh": 18.0, "rajada_kmh": 32.0, "mare_max_m": 3.4, "mare_min_m": 0.3,
         "mares": [{"tipo": "alta", "hora": "13:58", "altura_m": 3.4}], "mare_estacao": "Porto de Belém",
         "resumo": "Chuva moderada.", "calculado_em": "2026-10-21T09:00:00Z"}
        """
        let condicao = try JSONDecoder.daAPI.decode(Condicao.self, from: Data(json.utf8))
        #expect(condicao.terminalID == 1)
        #expect(condicao.classificacao == .atencao)
        #expect(condicao.mares?.first?.hora == HorarioDoDia(13, 58))
        #expect(Calendar.travessias.component(.day, from: condicao.data) == 21)
    }

    @Test func erro422TrazOsItensRecusados() {
        let corpo = Data("""
        {"erro": {"codigo": "validacao", "mensagem": "x",
         "detalhes": [{"campo": "itens[1].hora_saida", "mensagem": "y"}, {"campo": "itens[3].dias_semana", "mensagem": "z"}]}}
        """.utf8)
        let erro = RepositorioDaAPI.erro(status: 422, corpo: corpo)
        #expect(erro == .validacao(campos: ["itens[1].hora_saida", "itens[3].dias_semana"]))
        #expect(erro.itensComErro == [1, 3])
    }

    @Test(arguments: [(404, ErroDaAPI.naoEncontrado), (409, .conflito), (503, .indisponivel), (500, .erroInterno)])
    func erroSemEnvelopeUsaOStatus(status: Int, esperado: ErroDaAPI) {
        #expect(RepositorioDaAPI.erro(status: status, corpo: Data()) == esperado)
    }
}
