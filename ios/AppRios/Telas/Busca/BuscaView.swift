import SwiftUI

/// O que a busca manda para a tela de resultados.
struct PedidoDeBusca: Hashable {
    let consulta: ConsultaDeSaidas
    let origem: Terminal
    let destino: Terminal?
}

/// Tela Início: a busca de travessias, as condições do dia, as rotas favoritas
/// e o convite para fotografar um quadro de horários.
struct BuscaView: View {
    @Environment(\.horarios) private var horarios
    @Environment(\.relogio) private var relogio
    @Environment(StatusDaConexao.self) private var conexao: StatusDaConexao?
    @Environment(Navegacao.self) private var navegacao: Navegacao?
    @Environment(Favoritos.self) private var favoritos: Favoritos?

    @State private var rotas: [Rota] = []
    @State private var condicao: Carregamento<Condicao?> = .carregando
    @State private var origemID: Terminal.ID?
    @State private var destinoID: Terminal.ID?
    @State private var data = Date.now
    @State private var pedido: PedidoDeBusca?
    @State private var erro: String?
    @State private var proximaSaida: [Rota.ID: Saida] = [:]
    @State private var escolhendoData = false

    private var origens: [Terminal] { BuscaDeSaidas.origens(rotas: rotas) }
    private var origem: Terminal? { origens.first { $0.id == origemID } }

    private var destinos: [Terminal] {
        guard let origemID else { return [] }
        return BuscaDeSaidas.destinos(partindoDe: origemID, rotas: rotas)
    }

    private var destino: Terminal? { destinos.first { $0.id == destinoID } }

    private var podeInverter: Bool {
        guard let origemID, let destinoID else { return false }
        return rotas.contains { $0.origem.id == destinoID && $0.destino.id == origemID }
    }

    /// Na Início cabem duas favoritas; o resto fica na aba Favoritos.
    private var favoritasEmDestaque: [Rota] { Array(favoritos?.rotas.prefix(2) ?? []) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if conexao?.dadosSalvosEm != nil {
                        AvisoDeDadosSalvos()
                    }

                    saudacao
                    trajeto
                    campoDeData

                    Button(action: buscar) {
                        Text("Buscar saídas")
                    }
                    .buttonStyle(BotaoPrincipal())
                    .disabled(origemID == nil)

                    cartaoDeCondicao

                    if !favoritasEmDestaque.isEmpty {
                        favoritasDoInicio
                    }

                    conviteParaFotografar
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .fundoDaTela()
            .scrollBounceBehavior(.basedOnSize)
            .navigationDestination(item: $pedido) { pedido in
                ResultadosView(pedido: pedido)
            }
            .navigationDestination(for: Rota.self) { rota in
                DetalheRotaView(rota: rota)
            }
            .toolbar(.hidden, for: .navigationBar)
            .overlay {
                if let erro {
                    ContentUnavailableView {
                        Label("Não foi possível carregar", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(erro)
                    } actions: {
                        Button("Tentar de novo") { Task { await carregarRotas() } }
                    }
                    .background(Color.ground)
                }
            }
            .onChange(of: origemID) {
                if let destinoID, !destinos.contains(where: { $0.id == destinoID }) {
                    self.destinoID = nil
                }
            }
            .onChange(of: navegacao?.origemPedida, initial: true) {
                guard let pedida = navegacao?.origemPedida else { return }
                origemID = pedida
                destinoID = nil
                navegacao?.origemPedida = nil
            }
            .task {
                // Com `-agora` fixado (Debug), a data inicial acompanha a hora fixa.
                if relogio.fixo != nil { data = relogio.agora }
                await carregarRotas()
            }
            .task(id: origemID) { await carregarCondicao() }
            .task(id: favoritasEmDestaque.map(\.id)) { await carregarProximasSaidas() }
        }
    }

    private var saudacao: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Olá, viajante")
                .font(.subheadline)
                .foregroundStyle(Color.muted)
            Text("Para onde vamos?")
                .font(.tituloDeTela)
                .foregroundStyle(Color.ink)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var trajeto: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                NavigationLink {
                    EscolherTerminalView(titulo: "Saindo de", terminais: origens, selecao: $origemID)
                } label: {
                    CampoDeTerminal(rotulo: "Origem", simbolo: "circle", terminal: origem, vazio: "Escolha o terminal")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Divider()
                    .padding(.vertical, 10)
                NavigationLink {
                    EscolherTerminalView(titulo: "Indo para", terminais: destinos, selecao: $destinoID,
                                         opcaoVazia: "Qualquer destino")
                } label: {
                    CampoDeTerminal(rotulo: "Destino", simbolo: "mappin.circle.fill", terminal: destino,
                                    vazio: "Qualquer destino")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .disabled(origemID == nil)
            }
            .buttonStyle(.plain)

            Button(action: inverter) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.headline)
                    .foregroundStyle(podeInverter ? Color.river : Color.muted.opacity(0.5))
                    .frame(width: 44, height: 44)
                    .background(Color.river50, in: .circle)
            }
            .buttonStyle(.plain)
            .disabled(!podeInverter)
            .accessibilityLabel("Inverter origem e destino")
        }
        .cartao()
    }

    private var campoDeData: some View {
        Button {
            escolhendoData = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "calendar")
                    .foregroundStyle(Color.muted)
                Text("Data")
                    .foregroundStyle(Color.muted)
                Spacer()
                Text(Formatos.dataComDiaDaSemana(data, agora: relogio.agora, calendario: calendarioDaOrigem))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ink)
            }
            .cartao()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Data da viagem")
        .accessibilityValue(Formatos.dataComDiaDaSemana(data, agora: relogio.agora, calendario: calendarioDaOrigem))
        .sheet(isPresented: $escolhendoData) {
            NavigationStack {
                DatePicker(
                    "Data da viagem",
                    selection: $data,
                    in: calendarioDaOrigem.startOfDay(for: relogio.agora)...,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .labelsHidden()
                .padding(.horizontal)
                .navigationTitle("Data da viagem")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Pronto") { escolhendoData = false }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private var calendarioDaOrigem: Calendar { origem?.calendario ?? .travessias }

    @ViewBuilder
    private var cartaoDeCondicao: some View {
        if let origem {
            NavigationLink {
                CondicoesDoDiaView(terminais: [origem])
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: nivel?.simbolo ?? "water.waves")
                        .font(.title2)
                        .foregroundStyle(nivel?.cor ?? Color.muted)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Condições hoje · \(origem.nomeCurto)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.ink)
                        Text(resumoDaCondicao)
                            .font(.footnote)
                            .foregroundStyle(nivel?.cor ?? Color.muted)
                        if let detalhes = detalhesDaCondicao {
                            Text(detalhes)
                                .font(.caption)
                                .foregroundStyle(Color.muted)
                        }
                    }

                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.muted)
                }
                .cartao()
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }

    private var nivel: NivelDaCondicao? {
        if case .pronto(let condicao) = condicao { return condicao?.classificacao }
        return nil
    }

    private var resumoDaCondicao: String {
        switch condicao {
        case .carregando: "Carregando chuva, vento e maré…"
        case .falhou: "Não foi possível carregar as condições."
        case .pronto(let condicao): condicao?.resumo ?? "Sem informação de condições para hoje."
        }
    }

    private var detalhesDaCondicao: String? {
        guard case .pronto(let condicao) = condicao, let condicao else { return nil }
        return Formatos.detalhesDaCondicao(condicao)
    }

    private var favoritasDoInicio: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Suas rotas favoritas")
                    .font(.tituloDeSecao)
                    .foregroundStyle(Color.ink)
                Spacer()
                Button("Ver todas") { navegacao?.aba = .favoritos }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.river)
            }

            ForEach(favoritasEmDestaque) { rota in
                NavigationLink(value: rota) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(rota.origem.nomeCurto) → \(rota.destino.nomeCurto)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.ink)
                            Text(descricaoDaProxima(rota))
                                .font(.footnote)
                                .foregroundStyle(Color.muted)
                        }
                        Spacer(minLength: 0)
                        if let saida = proximaSaida[rota.id] {
                            Text(saida.horaSaida.description)
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(Color.river)
                        }
                    }
                    .cartao()
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 4)
    }

    private var conviteParaFotografar: some View {
        Button {
            navegacao?.aba = .enviar
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "camera")
                    .font(.title3)
                    .foregroundStyle(Color.river)
                Text("Viu um quadro de horários? Fotografe e ajude outros passageiros")
                    .font(.subheadline)
                    .foregroundStyle(Color.ink)
                    .multilineTextAlignment(.leading)
            }
            .cartao()
        }
        .buttonStyle(.plain)
    }

    private func descricaoDaProxima(_ rota: Rota) -> String {
        guard let saida = proximaSaida[rota.id] else { return "Sem saídas pelo resto do dia" }
        guard let tipo = saida.embarcacao?.tipo.nome else { return "Próxima saída \(saida.horaSaida)" }
        return "Próxima saída \(saida.horaSaida) · \(tipo)"
    }

    private func carregarRotas() async {
        do {
            erro = nil
            rotas = try await horarios.rotas(origemID: nil)
            if origemID == nil {
                origemID = origens.first { $0.id == DadosDeExemplo.belem.id }?.id ?? origens.first?.id
            }
        } catch {
            erro = mensagemDeErro(error)
        }
    }

    private func carregarCondicao() async {
        guard let origemID else { return }
        condicao = .carregando
        do {
            condicao = .pronto(try await horarios.condicao(terminalID: origemID, data: relogio.agora))
        } catch is CancellationError {
            return
        } catch {
            condicao = .falhou(mensagemDeErro(error))
        }
    }

    /// A próxima saída de hoje de cada favorita em destaque, para a linha "Próxima saída 10:00 · Lancha".
    private func carregarProximasSaidas() async {
        for rota in favoritasEmDestaque {
            let agora = relogio.agora
            let consulta = ConsultaDeSaidas(
                origemID: rota.origem.id,
                destinoID: rota.destino.id,
                data: agora,
                aPartirDe: HorarioDoDia(data: agora, calendario: rota.origem.calendario)
            )
            guard let saida = try? await horarios.buscarSaidas(consulta).first else { continue }
            proximaSaida[rota.id] = saida
        }
    }

    private func inverter() {
        (origemID, destinoID) = (destinoID, origemID)
    }

    private func buscar() {
        guard let origem else { return }
        pedido = PedidoDeBusca(
            consulta: ConsultaDeSaidas(origemID: origem.id, destinoID: destinoID, data: data),
            origem: origem,
            destino: destino
        )
    }
}

#Preview {
    BuscaView()
        .environment(Favoritos.deExemplo())
        .environment(\.locale, .ptBR)
}
