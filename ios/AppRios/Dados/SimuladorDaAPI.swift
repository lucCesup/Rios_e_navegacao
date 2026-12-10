import Foundation

/// O que o backend faz em `GET /v1/saidas`, reproduzido para o mock.
/// Quando a API real entrar, isto deixa de ser usado pelo app (fica só nos testes do mock).
nonisolated enum SimuladorDaAPI {
    static func saidas(
        horarios: [Rota.ID: [Horario]],
        rotas: [Rota],
        consulta: ConsultaDeSaidas
    ) -> [Saida] {
        let rotasDaConsulta = rotas.filter { rota in
            rota.ativa && rota.origem.id == consulta.origemID
                && (consulta.destinoID == nil || rota.destino.id == consulta.destinoID)
        }

        return rotasDaConsulta
            .flatMap { rota -> [Saida] in
                // A data e a hora de saída valem no fuso do terminal de origem.
                let calendario = rota.origem.calendario
                let dia = DiaDaSemana(data: consulta.data, calendario: calendario)
                return (horarios[rota.id] ?? [])
                    .filter { $0.diasSemana.contains(dia) }
                    .filter { horario in consulta.aPartirDe.map { horario.horaSaida >= $0 } ?? true }
                    .map { saida(de: $0, rota: rota, data: consulta.data) }
            }
            .sorted { ($0.partidaEm, $0.rota.destino.nome) < ($1.partidaEm, $1.rota.destino.nome) }
    }

    static func saida(de horario: Horario, rota: Rota, data: Date) -> Saida {
        let partida = horario.horaSaida.na(data, calendario: rota.origem.calendario)
        let duracao = horario.duracaoEstimadaMin ?? rota.duracaoEstimadaMin
        return Saida(
            horarioID: horario.id,
            rota: rota,
            horaSaida: horario.horaSaida,
            partidaEm: partida,
            chegadaEstimadaEm: duracao.map { partida.addingTimeInterval(TimeInterval($0 * 60)) },
            embarcacao: horario.embarcacao,
            precoCentavos: horario.precoCentavos,
            observacao: horario.observacao,
            fonte: horario.fonte,
            confirmacoes: horario.confirmacoes,
            duracaoEstimadaMin: horario.duracaoEstimadaMin,
            atualizadoEm: horario.atualizadoEm
        )
    }

    /// Regra de `POST /v1/contribuicoes/{id}/confirmacoes`.
    static func confirmar(_ contribuicao: Contribuicao) throws(ErroDaAPI) -> Contribuicao {
        guard contribuicao.status == .pendente, !contribuicao.minha, !contribuicao.jaConfirmei else {
            throw .conflito
        }
        var atualizada = contribuicao
        atualizada.confirmacoes += 1
        atualizada.jaConfirmei = true
        if atualizada.confirmacoes >= atualizada.confirmacoesNecessarias {
            atualizada.status = .confirmada
        }
        return atualizada
    }
}
