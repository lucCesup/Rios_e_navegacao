#if DEBUG
import SwiftUI

/// Abre uma tela direto, para capturas de tela e revisão no simulador:
/// `xcrun simctl launch booted br.edu.pi3.AppRios -vitrine revisao`
enum Vitrine: String, CaseIterable {
    case boasvindas, busca, escolher, resultados, todos, diainteiro, vazio, semconexao, manaus, detalhe, condicoes, mapa, enviar, processando, revisao, enviado, confirmar, favoritos, favoritosvazio, perfil

    /// Telas de fundo escuro: a barra de status precisa de texto claro.
    var escura: Bool { self == .boasvindas || self == .enviar }

    static var pedida: Vitrine? {
        let argumentos = ProcessInfo.processInfo.arguments
        guard let indice = argumentos.firstIndex(of: "-vitrine"), argumentos.indices.contains(indice + 1) else { return nil }
        return Vitrine(rawValue: argumentos[indice + 1])
    }

    @ViewBuilder
    var tela: some View {
        switch self {
        case .boasvindas:
            BoasVindasView(aoComecar: {})
        case .busca:
            BuscaView()
                .environment(Favoritos.deExemplo())
        case .escolher:
            empilhada { EscolherTerminalDeExemplo() }
        case .mapa:
            MapaTerminaisView()
        case .enviar:
            EnviarFotoView()
        case .processando:
            ProcessandoDeExemplo()
        case .enviado:
            empilhada {
                EnviadoView(enviada: DadosDeExemplo.contribuicoesPendentes(agora: Relogio.doLancamento.agora)[0], aoConcluir: {})
            }
        case .resultados:
            empilhada { Self.resultados(origem: DadosDeExemplo.belem, destino: DadosDeExemplo.camara) }
        case .todos:
            empilhada { Self.resultados(origem: DadosDeExemplo.belem, destino: nil) }
        case .diainteiro:
            empilhada { Self.resultados(origem: DadosDeExemplo.ceasa, destino: DadosDeExemplo.careiro, janela: .diaInteiro) }
        case .vazio:
            // Itacoatiara → Manaus só opera de segunda a sábado.
            empilhada { Self.resultados(origem: DadosDeExemplo.itacoatiara, destino: DadosDeExemplo.manaus, data: Self.proximo(.domingo)) }
        case .semconexao:
            empilhada { Self.resultados(origem: DadosDeExemplo.belem, destino: nil) }
                .environment(\.horarios, RepositorioComFalha(erro: .semConexao))
        case .manaus:
            empilhada {
                ResultadosView(pedido: PedidoDeBusca(
                    consulta: ConsultaDeSaidas(origemID: DadosDeExemplo.parintins.id, destinoID: DadosDeExemplo.manaus.id,
                                               data: Self.proximo(.domingo)),
                    origem: DadosDeExemplo.parintins, destino: DadosDeExemplo.manaus
                ))
            }
        case .detalhe:
            empilhada { DetalheRotaView(rota: DadosDeExemplo.rotas[0]) }
        case .condicoes:
            empilhada { CondicoesDoDiaView(terminais: [DadosDeExemplo.belem, DadosDeExemplo.camara]) }
        case .revisao:
            empilhada {
                RevisaoHorariosView(
                    pendente: RevisaoPendente(
                        imagem: nil,
                        resultado: ResultadoDaExtracao(metodo: .aparelho, textoOCR: DadosDeExemplo.textoDoQuadro,
                                                       itens: DadosDeExemplo.horariosExtraidos(),
                                                       avisos: ["Linha 5 ilegível, ignorada."])
                    ),
                    aoConcluir: {}
                )
            }
        case .confirmar:
            empilhada { ConfirmarHorariosView(terminalInicial: DadosDeExemplo.belem) }
        case .favoritos:
            FavoritosView()
                .environment(Favoritos.deExemplo())
        case .favoritosvazio:
            FavoritosView()
                .environment(Favoritos.deExemplo([]))
        case .perfil:
            PerfilView()
                .environment(Favoritos.deExemplo())
                .environment(MinhasContribuicoes.deExemplo())
        }
    }

    private static func resultados(
        origem: Terminal, destino: Terminal?, data: Date? = nil, janela: JanelaDaBusca = .aPartirDeAgora
    ) -> some View {
        ResultadosView(
            pedido: PedidoDeBusca(
                consulta: ConsultaDeSaidas(origemID: origem.id, destinoID: destino?.id, data: data ?? Relogio.doLancamento.agora),
                origem: origem, destino: destino
            ),
            janela: janela
        )
    }

    /// O próximo dia da semana pedido, a partir da hora do lançamento.
    private static func proximo(_ dia: DiaDaSemana) -> Date {
        let calendario = Calendar.travessias
        // `Calendar` conta domingo = 1; o contrato, segunda = 1.
        let diaDoCalendario = dia.rawValue % 7 + 1
        return calendario.nextDate(after: Relogio.doLancamento.agora, matching: DateComponents(hour: 12, weekday: diaDoCalendario),
                                   matchingPolicy: .nextTime) ?? .now
    }

    private func empilhada(@ViewBuilder _ conteudo: () -> some View) -> some View {
        NavigationStack {
            conteudo()
                .navigationDestination(for: Rota.self) { DetalheRotaView(rota: $0) }
        }
    }
}

private struct ProcessandoDeExemplo: View {
    @State private var caminho: [PassoDoEnvio] = []

    var body: some View {
        NavigationStack {
            ProcessandoView(imagem: nil, caminho: $caminho)
        }
    }
}

private struct EscolherTerminalDeExemplo: View {
    @State private var selecao: Terminal.ID? = DadosDeExemplo.belem.id

    var body: some View {
        EscolherTerminalView(titulo: "Saindo de", terminais: DadosDeExemplo.terminais, selecao: $selecao)
    }
}

/// Repositório que sempre falha, para ver os estados de erro.
private struct RepositorioComFalha: HorariosRepository {
    let erro: ErroDaAPI

    func terminais() async throws -> [Terminal] { throw erro }
    func rotas(origemID: Terminal.ID?) async throws -> [Rota] { throw erro }
    func detalheDaRota(_ id: Rota.ID, data: Date) async throws -> DetalheDaRota { throw erro }
    func buscarSaidas(_ consulta: ConsultaDeSaidas) async throws -> [Saida] { throw erro }
    func condicao(terminalID: Terminal.ID, data: Date) async throws -> Condicao? { throw erro }
    func enviarContribuicao(_ contribuicao: NovaContribuicao) async throws -> Contribuicao { throw erro }
    func contribuicoesPendentes(terminalID: Terminal.ID) async throws -> [Contribuicao] { throw erro }
    func contribuicao(id: Contribuicao.ID) async throws -> Contribuicao { throw erro }
    func confirmar(contribuicaoID: Contribuicao.ID) async throws -> Contribuicao { throw erro }
}
#endif
