import SwiftUI

/// Horários enviados por outros passageiros num terminal, esperando confirmação.
/// Com 2 confirmações de outros aparelhos, a contribuição vira `confirmada` e entra na busca.
struct ConfirmarHorariosView: View {
    var terminalInicial: Terminal? = nil

    @Environment(\.horarios) private var horarios
    @Environment(MinhasContribuicoes.self) private var minhas: MinhasContribuicoes?
    @State private var terminais: [Terminal] = []
    @State private var terminalID: Terminal.ID?
    @State private var estado: Carregamento<[Contribuicao]> = .carregando
    @State private var confirmando: Contribuicao.ID?
    @State private var erro: String?

    var body: some View {
        List {
            Section {
                Picker("Terminal", selection: $terminalID) {
                    ForEach(terminais) { terminal in
                        Text(terminal.nome).tag(Optional(terminal.id))
                    }
                }
            } footer: {
                Text("Confirme só o que você viu no quadro do terminal ou no barco.")
            }

            switch estado {
            case .carregando:
                Section {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }
            case .falhou(let mensagem):
                Section {
                    Label(mensagem, systemImage: "wifi.exclamationmark")
                        .foregroundStyle(.secondary)
                }
            case .pronto(let contribuicoes) where contribuicoes.isEmpty:
                Section {
                    ContentUnavailableView(
                        "Nada para confirmar",
                        systemImage: "checkmark.circle",
                        description: Text("Não há horários enviados aguardando confirmação neste terminal.")
                    )
                }
            case .pronto(let contribuicoes):
                ForEach(contribuicoes) { contribuicao in
                    ContribuicaoSection(
                        contribuicao: contribuicao,
                        confirmando: confirmando == contribuicao.id
                    ) {
                        Task { await confirmar(contribuicao) }
                    }
                }
            }
        }
        .navigationTitle("Confirmar horários")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Não foi possível confirmar", isPresented: Binding(
            get: { erro != nil },
            set: { if !$0 { erro = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text(erro ?? "")
        }
        .task { await carregarTerminais() }
        .task(id: terminalID) { await carregarContribuicoes() }
        .refreshable { await carregarContribuicoes() }
    }

    private func carregarTerminais() async {
        guard terminais.isEmpty else { return }
        terminais = (try? await horarios.terminais()) ?? []
        if terminalID == nil {
            terminalID = terminalInicial?.id ?? terminais.first?.id
        }
    }

    private func carregarContribuicoes() async {
        guard let terminalID else { return }
        estado = .carregando
        do {
            estado = .pronto(try await horarios.contribuicoesPendentes(terminalID: terminalID))
        } catch is CancellationError {
            return
        } catch {
            estado = .falhou(mensagemDeErro(error))
        }
    }

    private func confirmar(_ contribuicao: Contribuicao) async {
        confirmando = contribuicao.id
        defer { confirmando = nil }
        do {
            let atualizada = try await horarios.confirmar(contribuicaoID: contribuicao.id)
            minhas?.registrarConfirmacao()
            if case .pronto(var lista) = estado, let indice = lista.firstIndex(where: { $0.id == atualizada.id }) {
                lista[indice] = atualizada
                estado = .pronto(lista)
            }
        } catch ErroDaAPI.conflito {
            erro = "Você já confirmou esses horários, ou eles já foram confirmados por outros passageiros."
        } catch {
            erro = mensagemDeErro(error)
        }
    }
}

private struct ContribuicaoSection: View {
    let contribuicao: Contribuicao
    let confirmando: Bool
    let aoConfirmar: () -> Void

    var body: some View {
        Section {
            ForEach(Array(contribuicao.itens.enumerated()), id: \.offset) { _, item in
                ItemContribuidoLinha(item: item)
            }
            rodape
        } header: {
            Text("Enviado \(contribuicao.enviadaEm.formatted(.relative(presentation: .named).locale(.ptBR)))")
        }
    }

    @ViewBuilder
    private var rodape: some View {
        if contribuicao.status == .confirmada {
            Label("Confirmado! Os horários com destino reconhecido entram na busca.", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
        } else if contribuicao.minha {
            Label("Você enviou. Faltam \(faltam) \(faltam == 1 ? "confirmação" : "confirmações") de outros passageiros.",
                  systemImage: "person.crop.circle")
                .foregroundStyle(.secondary)
        } else if contribuicao.jaConfirmei {
            Label("Você já confirmou. \(progresso)", systemImage: "checkmark.circle")
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(progresso)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button(action: aoConfirmar) {
                    Group {
                        if confirmando {
                            ProgressView()
                        } else {
                            Label("Vi esses horários no quadro", systemImage: "hand.thumbsup")
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .disabled(confirmando)
            }
            .padding(.vertical, 4)
        }
    }

    private var faltam: Int { max(contribuicao.confirmacoesNecessarias - contribuicao.confirmacoes, 0) }

    private var progresso: String {
        "\(contribuicao.confirmacoes) de \(contribuicao.confirmacoesNecessarias) confirmações"
    }
}

private struct ItemContribuidoLinha: View {
    let item: ItemContribuido

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(item.horaSaida.description)
                .font(.title3.monospacedDigit().weight(.semibold))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.destino?.nome ?? item.destinoTexto)
                    .font(.headline)
                Text([item.diasSemana.descricao, item.embarcacaoTexto, item.precoCentavos.map { Formatos.preco(centavos: $0) }]
                    .compactMap(\.self).joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if item.destino == nil {
                    Label("Destino ainda não cadastrado: este horário não aparece na busca por enquanto.", systemImage: "questionmark.circle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        ConfirmarHorariosView(terminalInicial: DadosDeExemplo.belem)
    }
    .environment(\.locale, .ptBR)
}
