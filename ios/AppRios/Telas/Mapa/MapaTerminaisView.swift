import MapKit
import SwiftUI

struct MapaTerminaisView: View {
    @Environment(\.horarios) private var horarios
    @Environment(\.openURL) private var openURL
    @Environment(\.relogio) private var relogio
    @Environment(Navegacao.self) private var navegacao: Navegacao?

    @State private var terminais: [Terminal] = []
    @State private var rotas: [Rota] = []
    @State private var selecionadoID: Terminal.ID?
    @State private var regiao: Regiao = .belem
    @State private var posicao: MapCameraPosition = Regiao.belem.posicao
    @State private var localizacao = LocalizacaoDoUsuario.doLancamento
    @State private var texto = ""
    /// Números do painel do terminal selecionado; `nil` enquanto carrega ou se falhar.
    @State private var resumo: ResumoDoTerminal?

    struct ResumoDoTerminal: Equatable {
        let saidasHoje: Int
        let proxima: String
    }

    /// Os terminais ficam em duas regiões distantes; o mapa abre numa delas.
    enum Regiao: String, CaseIterable, Identifiable {
        case belem = "Belém"
        case manaus = "Manaus"

        var id: String { rawValue }

        var uf: String {
            switch self {
            case .belem: "PA"
            case .manaus: "AM"
            }
        }

        init?(uf: String) {
            guard let regiao = Self.allCases.first(where: { $0.uf == uf }) else { return nil }
            self = regiao
        }

        var posicao: MapCameraPosition {
            switch self {
            case .belem: .region(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: -1.15, longitude: -48.55),
                span: MKCoordinateSpan(latitudeDelta: 1.1, longitudeDelta: 1.1)))
            case .manaus: .region(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: -2.95, longitude: -58.4),
                span: MKCoordinateSpan(latitudeDelta: 2.2, longitudeDelta: 4.2)))
            }
        }
    }

    private var posicaoDoUsuario: CLLocationCoordinate2D? {
        guard case .encontrada(let latitude, let longitude) = localizacao.estado else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// O seletor só aparece quando os terminais carregados são de mais de uma UF.
    private var temVariasRegioes: Bool { Set(terminais.map(\.uf)).count > 1 }

    private var terminaisDaFaixa: [Terminal] {
        texto.trimmingCharacters(in: .whitespaces).isEmpty
            ? terminais.filter { $0.uf == regiao.uf }
            : ListaDeTerminais.filtrar(terminais, texto: texto)
    }

    /// Terminais da região (ou da busca) na faixa: por distância quando a posição é conhecida, senão por nome.
    private var faixa: [TerminalProximo] {
        let lista = terminaisDaFaixa
        if let posicaoDoUsuario {
            return Proximidade.ordenarPorDistancia(lista, latitude: posicaoDoUsuario.latitude, longitude: posicaoDoUsuario.longitude)
        }
        return lista
            .sorted { $0.nome.localizedStandardCompare($1.nome) == .orderedAscending }
            .map { TerminalProximo(terminal: $0, distanciaKm: .nan) }
    }

    private var terminalSelecionado: Terminal? {
        terminais.first { $0.id == selecionadoID }
    }

    var body: some View {
        NavigationStack {
            Map(position: $posicao) {
                ForEach(BuscaDeSaidas.trechos(rotas: rotas)) { trecho in
                    // Com um terminal escolhido, as rotas dele ficam em destaque e as outras esmaecem.
                    let destacado = selecionadoID == nil || [trecho.a.id, trecho.b.id].contains(selecionadoID)
                    MapPolyline(coordinates: [trecho.a.coordenada, trecho.b.coordenada])
                        .stroke(
                            Color.river.opacity(destacado ? 0.85 : 0.2),
                            style: StrokeStyle(lineWidth: destacado && selecionadoID != nil ? 5 : 3, dash: [6, 4])
                        )
                }
                ForEach(terminais) { terminal in
                    Annotation("", coordinate: terminal.coordenada, anchor: .center) {
                        pino(terminal)
                    }
                }
                if let posicaoDoUsuario {
                    Annotation("Você", coordinate: posicaoDoUsuario) {
                        Circle()
                            .fill(.blue)
                            .stroke(.white, lineWidth: 3)
                            .frame(width: 18, height: 18)
                            .shadow(radius: 2)
                    }
                }
            }
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .mapControls {
                MapCompass()
                MapScaleView()
            }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top) { topo }
            // Perto de Belém os rótulos do mapa se sobrepõem e somem; a faixa garante todos os nomes.
            .safeAreaInset(edge: .bottom) { painel }
            .onChange(of: regiao) {
                withAnimation { posicao = regiao.posicao }
                garantirSelecao()
            }
            .onChange(of: localizacao.estado) { mostrarPertoDoUsuario() }
            .task { await carregar() }
            .task(id: selecionadoID) { await carregarResumo() }
        }
    }

    private var topo: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.muted)
                TextField("Buscar terminal ou cidade", text: $texto)
                    .font(.system(size: 15))
                    .foregroundStyle(Color.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(Color.surface, in: .rect(cornerRadius: 14))
            .shadow(color: Color.ink.opacity(0.12), radius: 14, y: 4)

            HStack {
                if temVariasRegioes {
                    Picker("Região", selection: $regiao) {
                        ForEach(Regiao.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                    .padding(2)
                    .background(Color.surface, in: .rect(cornerRadius: 10))
                    .shadow(color: Color.ink.opacity(0.12), radius: 8, y: 2)
                }
                Spacer()
                Button {
                    Task { await localizacao.localizar() }
                } label: {
                    Image(systemName: posicaoDoUsuario == nil ? "location" : "location.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.river)
                        .frame(width: 44, height: 44)
                        .background(Color.surface, in: .circle)
                        .shadow(color: Color.ink.opacity(0.12), radius: 8, y: 2)
                }
                .accessibilityLabel("Perto de mim")
                .disabled(localizacao.estado == .buscando)
            }
        }
        .padding(.horizontal, 16)
    }

    private func pino(_ terminal: Terminal) -> some View {
        let selecionado = terminal.id == selecionadoID
        return Button {
            selecionadoID = terminal.id
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(selecionado ? Color.destaque : Color.river)
                    .frame(width: selecionado ? 22 : 16, height: selecionado ? 22 : 16)
                    .overlay(Circle().stroke(.white, lineWidth: 3))
                    .shadow(color: Color.ink.opacity(0.3), radius: 3, y: 1)
                Text(Formatos.rotuloCurto(terminal.nome))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.ink)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.surface, in: .rect(cornerRadius: 6))
            }
        }
        .buttonStyle(.plain)
        // A faixa já tem um botão com o nome completo de cada terminal; o do pino leva outro
        // nome para não haver dois botões iguais (o MapKit expõe o pino mesmo se for ocultado).
        .accessibilityHidden(true)
        .accessibilityLabel("Pino de \(Formatos.rotuloCurto(terminal.nome))")
    }

    private var painel: some View {
        VStack(spacing: 10) {
            Capsule()
                .fill(Color.linha)
                .frame(width: 40, height: 5)
            avisoDeLocalizacao
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(faixa) { item in
                        let selecionado = item.terminal.id == selecionadoID
                        Button(rotulo(item), systemImage: "ferry.fill") {
                            selecionar(item.terminal)
                        }
                        .buttonStyle(.plain)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selecionado ? Color.white : Color.river)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(selecionado ? Color.river : Color.river50, in: .capsule)
                        .accessibilityLabel(item.terminal.nome)
                        .accessibilityValue(item.distanciaKm.isNaN ? "" : "a \(Formatos.distancia(km: item.distanciaKm))")
                    }
                }
            }
            .scrollIndicators(.hidden)

            if let terminal = terminalSelecionado {
                detalhes(terminal)
            }
        }
        .padding(.top, 10)
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24)
                .fill(Color.surface)
                .shadow(color: Color.ink.opacity(0.10), radius: 20, y: -6)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func detalhes(_ terminal: Terminal) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(terminal.nome)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.ink)
                Text("\(terminal.cidade), \(terminal.uf)")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            HStack(spacing: 8) {
                numero(resumo.map { String($0.saidasHoje) } ?? "—", "saídas hoje")
                numero(resumo?.proxima ?? "—", "próxima saída")
                numero(resumo == nil ? "—" : String(BuscaDeSaidas.destinos(partindoDe: terminal.id, rotas: rotas).count), "destinos")
            }

            // Ver saídas ocupa 2/3 da linha e Condições 1/3.
            GeometryReader { geometria in
                let largura = (geometria.size.width - 8) / 3
                HStack(spacing: 8) {
                    Button {
                        navegacao?.buscarSaidas(de: terminal)
                    } label: {
                        Text("Ver saídas")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.river, in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .frame(width: largura * 2)

                    NavigationLink {
                        CondicoesDoDiaView(terminais: [terminal])
                    } label: {
                        Text("Condições")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.ink)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.linha, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .frame(width: largura)
                }
            }
            .frame(height: 48)
        }
    }

    private func numero(_ valor: String, _ legenda: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(valor)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color.river)
            Text(legenda)
                .font(.system(size: 12))
                .foregroundStyle(Color.muted)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.river50, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    /// Seleciona o terminal; se ele é de outra região (busca), o mapa vai para lá.
    private func selecionar(_ terminal: Terminal) {
        selecionadoID = terminal.id
        if let regiaoDoTerminal = Regiao(uf: terminal.uf), regiaoDoTerminal != regiao {
            regiao = regiaoDoTerminal
        }
    }

    /// Sempre há um terminal selecionado: se o atual não é da região, vale o primeiro da faixa.
    private func garantirSelecao() {
        guard terminalSelecionado?.uf != regiao.uf else { return }
        let daRegiao = terminais.filter { $0.uf == regiao.uf }
        let primeiro: Terminal?
        if let posicaoDoUsuario {
            primeiro = Proximidade.ordenarPorDistancia(daRegiao, latitude: posicaoDoUsuario.latitude, longitude: posicaoDoUsuario.longitude).first?.terminal
        } else {
            primeiro = daRegiao.min { $0.nome.localizedStandardCompare($1.nome) == .orderedAscending }
        }
        selecionadoID = primeiro?.id
    }

    @ViewBuilder
    private var avisoDeLocalizacao: some View {
        switch localizacao.estado {
        case .buscando:
            Label("Procurando sua localização…", systemImage: "location")
                .font(.footnote)
                .foregroundStyle(Color.river)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.river50, in: .capsule)
        case .negada:
            Button {
                if let ajustes = URL(string: UIApplication.openSettingsURLString) { openURL(ajustes) }
            } label: {
                Label("Permita a localização nos Ajustes para ver os terminais perto de você.", systemImage: "location.slash")
                    .font(.footnote)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.river)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.river50, in: .rect(cornerRadius: 12))
        case .indisponivel:
            Label("Não conseguimos sua localização agora.", systemImage: "location.slash")
                .font(.footnote)
                .foregroundStyle(Color.river)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.river50, in: .capsule)
        case .desconhecida, .encontrada:
            EmptyView()
        }
    }

    private func rotulo(_ item: TerminalProximo) -> String {
        item.distanciaKm.isNaN ? item.terminal.nome : "\(item.terminal.nome) · \(Formatos.distancia(km: item.distanciaKm))"
    }

    /// Vai para a região do terminal mais perto e enquadra o usuário junto com ele.
    private func mostrarPertoDoUsuario() {
        guard let posicaoDoUsuario,
              let maisPerto = Proximidade.ordenarPorDistancia(
                  terminais, latitude: posicaoDoUsuario.latitude, longitude: posicaoDoUsuario.longitude
              ).first
        else { return }
        if let regiaoDoTerminal = Regiao(uf: maisPerto.terminal.uf) {
            regiao = regiaoDoTerminal
        }
        let pontos = [posicaoDoUsuario, maisPerto.terminal.coordenada]
        let centro = CLLocationCoordinate2D(
            latitude: pontos.map(\.latitude).reduce(0, +) / 2,
            longitude: pontos.map(\.longitude).reduce(0, +) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max(abs(pontos[0].latitude - pontos[1].latitude) * 2.2, 0.05),
            longitudeDelta: max(abs(pontos[0].longitude - pontos[1].longitude) * 2.2, 0.05)
        )
        withAnimation { posicao = .region(MKCoordinateRegion(center: centro, span: span)) }
    }

    private func carregar() async {
        async let terminaisCarregados = horarios.terminais()
        async let rotasCarregadas = horarios.rotas(origemID: nil)
        terminais = (try? await terminaisCarregados) ?? []
        rotas = (try? await rotasCarregadas) ?? []
        // Com uma só UF, a região é a dos terminais.
        if !temVariasRegioes, let uf = terminais.first?.uf, let unica = Regiao(uf: uf), unica != regiao {
            regiao = unica
        }
        garantirSelecao()
    }

    private func carregarResumo() async {
        resumo = nil
        guard let id = selecionadoID else { return }
        let agora = relogio.agora
        do {
            let saidas = try await horarios.buscarSaidas(ConsultaDeSaidas(origemID: id, destinoID: nil, data: agora))
            let proxima = BuscaDeSaidas.proximaSaida(em: saidas, agora: agora)
                .flatMap { proximaID in saidas.first { $0.id == proximaID } }
            resumo = ResumoDoTerminal(saidasHoje: saidas.count, proxima: proxima?.horaSaida.description ?? "—")
        } catch {
            // Cancelamento (troca de terminal) ou falha: os números ficam "—".
        }
    }
}

#Preview {
    MapaTerminaisView()
        .environment(\.locale, .ptBR)
}
