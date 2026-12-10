import SwiftUI

/// Aba "Favoritos": as rotas que o usuário marcou, com as saídas de hoje.
/// Abre sem conexão — as rotas ficam no aparelho e os horários vêm do cache.
struct FavoritosView: View {
    @Environment(Favoritos.self) private var favoritos
    @Environment(\.horarios) private var horarios
    @Environment(\.relogio) private var relogio
    @Environment(StatusDaConexao.self) private var conexao: StatusDaConexao?
    @State private var horariosDoDia: [Rota.ID: Carregamento<[Horario]>] = [:]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Favoritos")
                        .font(.tituloDeTela)
                        .foregroundStyle(Color.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("Rotas salvas ficam disponíveis sem internet")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 20)

                VStack(spacing: 10) {
                    if let salvosEm = conexao?.dadosSalvosEm {
                        avisoSemConexao(salvosEm)
                    }
                    ForEach(favoritos.rotas) { rota in
                        cartao(rota)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 20)
            }
            .background(Color.ground)
            .overlay {
                if favoritos.rotas.isEmpty {
                    ContentUnavailableView(
                        "Nenhuma rota favorita",
                        systemImage: "star",
                        description: Text("Abra uma rota na busca e toque na estrela. As rotas salvas ficam disponíveis sem internet.")
                    )
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Rota.self) { rota in
                DetalheRotaView(rota: rota)
            }
            .task(id: favoritos.rotas.map(\.id)) { await carregar() }
        }
    }

    /// Aviso escuro do protótipo; o texto segue o de `AvisoDeDadosSalvos`.
    private func avisoSemConexao(_ salvosEm: Date) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.slash")
                .foregroundStyle(Color(hex: 0xF3B98E))
            Text("Sem conexão. Mostrando dados salvos \(Formatos.momento(salvosEm, agora: relogio.agora)).")
                .font(.system(size: 14))
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0x16323B), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    /// O cartão leva à rota; a estrela fica por cima do link, fora dele, para não navegar.
    private func cartao(_ rota: Rota) -> some View {
        ZStack(alignment: .topTrailing) {
            NavigationLink(value: rota) {
                conteudo(rota)
                    .cartao()
                    .contentShape(.rect(cornerRadius: 16))
            }
            .buttonStyle(.plain)

            Button {
                favoritos.remover(rota.id)
            } label: {
                Image(systemName: "star.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Color.destaque)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tirar dos favoritos")
            .padding(.top, 3)
            .padding(.trailing, 3)
        }
    }

    private func conteudo(_ rota: Rota) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(rota.origem.nomeCurto) → \(rota.destino.nomeCurto)")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.ink)
                .frame(minHeight: 30, alignment: .leading)
                .padding(.trailing, 40)

            switch horariosDoDia[rota.id] ?? .carregando {
            case .carregando:
                ProgressView()
            case .falhou:
                Text("Horários não disponíveis agora.")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.muted)
            case .pronto(let doDia) where doDia.isEmpty:
                Text("Sem saídas hoje.")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.muted)
            case .pronto(let doDia):
                HorariosEmSequencia(horarios: Self.horasDeSaida(doDia))
            }

            Label("Salvo no aparelho", systemImage: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.tranquila)
        }
        .accessibilityElement(children: .combine)
    }

    /// As horas de saída, sem repetir: duas embarcações podem sair no mesmo horário,
    /// e na lista isso apareceria como a mesma hora duas vezes.
    private static func horasDeSaida(_ horarios: [Horario]) -> [HorarioDoDia] {
        var vistas = Set<HorarioDoDia>()
        return horarios.map(\.horaSaida).filter { vistas.insert($0).inserted }
    }

    /// Busca as saídas de hoje de cada favorita. Sem rede, vêm do cache; o que não
    /// estiver salvo fica como "não disponível", sem travar a lista.
    private func carregar() async {
        for rota in favoritos.rotas {
            do {
                let detalhe = try await horarios.detalheDaRota(rota.id, data: relogio.agora)
                let dia = DiaDaSemana(data: relogio.agora, calendario: rota.origem.calendario)
                horariosDoDia[rota.id] = .pronto(BuscaDeSaidas.horarios(detalhe.horarios, noDia: dia))
            } catch is CancellationError {
                return
            } catch {
                horariosDoDia[rota.id] = .falhou(mensagemDeErro(error))
            }
        }
    }
}

/// As horas de saída em etiquetas, na ordem, quebrando linha quando não cabem.
struct HorariosEmSequencia: View {
    let horarios: [HorarioDoDia]

    var body: some View {
        EtiquetasEmFluxo(espaco: 6) {
            ForEach(horarios, id: \.self) { hora in
                Text(hora.description)
                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color.river)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.river50, in: .rect(cornerRadius: 8))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Saídas de hoje: \(horarios.map(\.description).formatted(.list(type: .and)))")
    }
}

/// Coloca os itens em linha e passa para a seguinte quando a largura acaba.
private struct EtiquetasEmFluxo: Layout {
    var espaco: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        posicionar(subviews, largura: proposal.width ?? .infinity).tamanho
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let resultado = posicionar(subviews, largura: bounds.width)
        for (subview, ponto) in zip(subviews, resultado.pontos) {
            subview.place(at: CGPoint(x: bounds.minX + ponto.x, y: bounds.minY + ponto.y), proposal: .unspecified)
        }
    }

    private func posicionar(_ subviews: Subviews, largura: CGFloat) -> (pontos: [CGPoint], tamanho: CGSize) {
        var pontos: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, alturaDaLinha: CGFloat = 0, maior: CGFloat = 0
        for subview in subviews {
            let tamanho = subview.sizeThatFits(.unspecified)
            if x > 0, x + tamanho.width > largura {
                x = 0
                y += alturaDaLinha + espaco
                alturaDaLinha = 0
            }
            pontos.append(CGPoint(x: x, y: y))
            x += tamanho.width + espaco
            alturaDaLinha = max(alturaDaLinha, tamanho.height)
            maior = max(maior, x - espaco)
        }
        return (pontos, CGSize(width: maior, height: y + alturaDaLinha))
    }
}

#Preview {
    let favoritos = Favoritos()
    for rota in DadosDeExemplo.rotas.prefix(3) where !favoritos.contem(rota.id) {
        favoritos.alternar(rota)
    }
    return FavoritosView()
        .environment(favoritos)
        .environment(\.locale, .ptBR)
}
