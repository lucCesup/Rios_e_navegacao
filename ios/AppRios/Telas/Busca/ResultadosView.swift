import SwiftUI

struct ResultadosView: View {
    let pedido: PedidoDeBusca

    @Environment(\.horarios) private var horarios
    @Environment(\.relogio) private var relogio
    @Environment(\.dismiss) private var voltar
    @Environment(Navegacao.self) private var navegacao: Navegacao?
    @State private var data: Date
    @State private var janela: JanelaDaBusca
    @State private var destinoFiltrado: Terminal.ID?
    @State private var estado: Estado = .carregando
    @State private var agora = Date.now
    /// Saída para onde a lista rola ao carregar (a próxima, quando o dia inteiro aparece).
    @State private var alvoDaRolagem: Saida.ID?

    private enum Estado {
        case carregando
        case pronto([Saida], ConsultaDeSaidas)
        case falhou(ErroDaAPI)
    }

    /// O que dispara uma nova busca. A hora não entra: muda a cada minuto e só mexe nos selos.
    private struct Chave: Hashable {
        let data: Date
        let janela: JanelaDaBusca
    }

    init(pedido: PedidoDeBusca, janela: JanelaDaBusca = .aPartirDeAgora) {
        self.pedido = pedido
        _data = State(initialValue: pedido.consulta.data)
        _janela = State(initialValue: janela)
    }

    private var calendario: Calendar { pedido.origem.calendario }
    private var ehHoje: Bool { BuscaDeSaidas.ehHoje(data, origem: pedido.origem, agora: agora) }

    /// "Belém → Camará", ou "Saídas de Belém" quando o destino é qualquer um.
    private var titulo: String {
        if let destino = pedido.destino {
            "\(pedido.origem.nomeCurto) → \(destino.nomeCurto)"
        } else {
            "Saídas de \(pedido.origem.nomeCurto)"
        }
    }

    private var subtitulo: String {
        if let destino = pedido.destino {
            "\(pedido.origem.nome) → \(destino.nome)"
        } else {
            pedido.origem.nome
        }
    }

    /// Hoje e os quatro dias seguintes, como as fichas de dia do protótipo.
    private var diasOferecidos: [Date] {
        let hoje = calendario.startOfDay(for: agora)
        return (0..<5).compactMap { calendario.date(byAdding: .day, value: $0, to: hoje) }
    }

    var body: some View {
        conteudo
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .fundoDaTela()
            .safeAreaInset(edge: .top, spacing: 0) { controles }
            .toolbar(.hidden, for: .navigationBar)
            .task(id: Chave(data: data, janela: janela)) { await carregar() }
            .task { await atualizarHoraACadaMinuto() }
    }

    // MARK: Controles

    private var controles: some View {
        VStack(alignment: .leading, spacing: 12) {
            AvisoDeDadosSalvos()

            HStack(spacing: 8) {
                Button(action: { voltar() }) {
                    Image(systemName: "chevron.left")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(Color.ink)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Voltar")

                VStack(alignment: .leading, spacing: 1) {
                    Text(titulo)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(Color.ink)
                    Text(subtitulo)
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                }
            }

            fichasDeDia

            if ehHoje {
                Picker("Mostrar", selection: $janela) {
                    Text("A partir de agora").tag(JanelaDaBusca.aPartirDeAgora)
                    Text("Dia inteiro").tag(JanelaDaBusca.diaInteiro)
                }
                .pickerStyle(.segmented)
            }

            if pedido.destino == nil, case .pronto(let saidas, _) = estado, BuscaDeSaidas.destinos(em: saidas).count > 1 {
                filtroDeDestino(BuscaDeSaidas.destinos(em: saidas))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .background(Color.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.linha).frame(height: 1)
        }
    }

    /// Fichas de dia: hoje e os quatro seguintes. Não há dia anterior — o protótipo
    /// começa em hoje, e saídas que já passaram aparecem com "Dia inteiro".
    private var fichasDeDia: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(diasOferecidos, id: \.self) { dia in
                    let escolhido = calendario.isDate(dia, inSameDayAs: data)
                    Button(rotuloDoDia(dia)) {
                        withAnimation { data = dia }
                        destinoFiltrado = nil
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(escolhido ? .white : Color.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(escolhido ? Color.river : Color.surface, in: .capsule)
                    .overlay(Capsule().stroke(escolhido ? Color.river : Color.linha, lineWidth: 1))
                    .accessibilityAddTraits(escolhido ? .isSelected : [])
                }
            }
            .padding(.horizontal, 1)
        }
        .scrollIndicators(.hidden)
    }

    /// "Hoje 21", "Qui 22".
    private func rotuloDoDia(_ dia: Date) -> String {
        let numero = calendario.component(.day, from: dia)
        if calendario.isDate(dia, inSameDayAs: agora) { return "Hoje \(numero)" }
        let estilo = Date.FormatStyle(locale: calendario.locale ?? .ptBR, calendar: calendario,
                                      timeZone: calendario.timeZone).weekday(.abbreviated)
        let semana = dia.formatted(estilo).replacingOccurrences(of: ".", with: "").capitalized
        return "\(semana) \(numero)"
    }

    private func filtroDeDestino(_ destinos: [Terminal]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip("Todos os destinos", selecionado: destinoFiltrado == nil) { destinoFiltrado = nil }
                ForEach(destinos) { destino in
                    chip(destino.nome, selecionado: destinoFiltrado == destino.id) { destinoFiltrado = destino.id }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ titulo: String, selecionado: Bool, acao: @escaping () -> Void) -> some View {
        Button(titulo, action: acao)
            .font(.subheadline)
            .foregroundStyle(selecionado ? .white : Color.ink)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(selecionado ? Color.river : Color.river50, in: .capsule)
            .buttonStyle(.plain)
            .accessibilityAddTraits(selecionado ? .isSelected : [])
    }

    // MARK: Conteúdo

    @ViewBuilder
    private var conteudo: some View {
        switch estado {
        case .carregando:
            ProgressView("Buscando saídas…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .falhou(let erro):
            ErroView(erro: erro) { Task { await carregar() } }
        case .pronto(let saidas, let consulta) where saidas.isEmpty:
            vazio(BuscaDeSaidas.motivoDoVazio(consulta))
        case .pronto(let saidas, _):
            lista(BuscaDeSaidas.filtrar(saidas, destinoID: destinoFiltrado))
        }
    }

    private func lista(_ saidas: [Saida]) -> some View {
        let proximaID = BuscaDeSaidas.proximaSaida(em: saidas, agora: agora)

        return ScrollViewReader { leitor in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 5) {
                        Image(systemName: "clock")
                            .font(.footnote)
                        Text(saidas.count == 1 ? "1 saída" : "\(saidas.count) saídas")
                        // A ressalva só cabe quando algum horário veio de passageiro.
                        if saidas.contains(where: { $0.fonte == .contribuicao }) {
                            Text("· horários enviados pela comunidade")
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(Color.muted)
                    .padding(.top, 12)

                    ForEach(saidas) { saida in
                        // Destino direto: o link por valor (`NavigationLink(value:)`) não abria o detalhe a partir desta tela.
                        NavigationLink {
                            DetalheRotaView(rota: saida.rota)
                        } label: {
                            SaidaCartao(
                                saida: saida,
                                mostrarDestino: pedido.destino == nil,
                                status: BuscaDeSaidas.status(de: saida, proximaID: proximaID, agora: agora)
                            )
                        }
                        .buttonStyle(.plain)
                        .id(saida.id)
                    }

                    Button {
                        navegacao?.aba = .enviar
                    } label: {
                        Label("Algum horário mudou? Enviar foto", systemImage: "camera")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.river)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.river, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)

                    Text("Horários na hora local de \(pedido.origem.cidade). Eles podem mudar sem aviso; na dúvida, confirme no terminal.")
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .refreshable { await carregar() }
            .onChange(of: alvoDaRolagem, initial: true) {
                guard let alvoDaRolagem else { return }
                leitor.scrollTo(alvoDaRolagem, anchor: .top)
                self.alvoDaRolagem = nil
            }
        }
    }

    @ViewBuilder
    private func vazio(_ motivo: MotivoDoVazio) -> some View {
        switch motivo {
        case .nenhumaNoRestoDoDia:
            ContentUnavailableView {
                Label("Nenhuma saída pelo resto do dia", systemImage: "moon.zzz")
            } description: {
                Text("As saídas de hoje daqui já partiram.")
            } actions: {
                Button("Ver amanhã") { mudarDia(1) }
                    .buttonStyle(.glassProminent)
                Button("Ver o dia inteiro") { janela = .diaInteiro }
            }
        case .nenhumaNoDia:
            ContentUnavailableView {
                Label("Nenhuma saída nesse dia", systemImage: "ferry")
            } description: {
                Text("Se você viu um quadro de horários com saídas nesse dia, envie uma foto na aba Enviar horários.")
            } actions: {
                Button("Ver o dia seguinte") { mudarDia(1) }
                    .buttonStyle(.glassProminent)
            }
        }
    }

    // MARK: Ações

    private func mudarDia(_ dias: Int) {
        guard let vizinho = BuscaDeSaidas.diaVizinho(de: data, dias: dias, agora: agora, calendario: calendario) else { return }
        withAnimation { data = vizinho }
        destinoFiltrado = nil
    }

    private func carregar() async {
        agora = relogio.agora
        let consulta = BuscaDeSaidas.consulta(
            origem: pedido.origem, destinoID: pedido.consulta.destinoID, data: data, janela: janela, agora: agora
        )
        if case .pronto = estado {} else { estado = .carregando }
        do {
            let saidas = try await horarios.buscarSaidas(consulta)
            estado = .pronto(saidas, consulta)
            if !BuscaDeSaidas.destinos(em: saidas).contains(where: { $0.id == destinoFiltrado }) {
                destinoFiltrado = nil
            }
            // Com o dia inteiro, a lista começa perto da próxima saída, não nas que já partiram.
            if consulta.aPartirDe == nil {
                alvoDaRolagem = BuscaDeSaidas.alvoDaRolagem(em: saidas, agora: agora)
            }
        } catch is CancellationError {
            return
        } catch {
            estado = .falhou(ErroDaAPI(error))
        }
    }

    private func atualizarHoraACadaMinuto() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(60))
            agora = relogio.agora
        }
    }
}

#Preview {
    NavigationStack {
        ResultadosView(pedido: PedidoDeBusca(
            consulta: ConsultaDeSaidas(origemID: DadosDeExemplo.belem.id, destinoID: nil, data: .now),
            origem: DadosDeExemplo.belem,
            destino: nil
        ))
    }
    .environment(\.locale, .ptBR)
}
