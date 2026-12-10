import MapKit
import SwiftUI

/// Detalhe de uma rota: o trajeto no alto, a ficha da travessia, as condições,
/// o mapa e os horários do dia escolhido.
struct DetalheRotaView: View {
    let rota: Rota

    @Environment(\.horarios) private var horarios
    @Environment(\.relogio) private var relogio
    @Environment(\.dismiss) private var voltar
    @Environment(StatusDaConexao.self) private var conexao: StatusDaConexao?
    @Environment(Favoritos.self) private var favoritos: Favoritos?
    @Environment(Navegacao.self) private var navegacao: Navegacao?
    @State private var estado: Carregamento<DetalheDaRota> = .carregando
    @State private var dia: DiaDaSemana

    init(rota: Rota) {
        self.rota = rota
        _dia = State(initialValue: DiaDaSemana(data: .now, calendario: rota.origem.calendario))
    }

    private var favorita: Bool { favoritos?.contem(rota.id) ?? false }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                cabecalho

                VStack(alignment: .leading, spacing: 14) {
                    if conexao?.dadosSalvosEm != nil {
                        AvisoDeDadosSalvos()
                    }

                    ficha
                    cartaoDeCondicao
                    mapa
                    horariosDoDia
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .fundoDaTela()
        .ignoresSafeArea(edges: .top)
        .toolbar(.hidden, for: .navigationBar)
        .task(id: rota.id) { await carregar() }
    }

    // MARK: Cabeçalho

    private var cabecalho: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(action: { voltar() }) {
                    Image(systemName: "chevron.left")
                        .font(.headline.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Voltar")

                Spacer()

                Button {
                    favoritos?.alternar(rota)
                } label: {
                    Image(systemName: favorita ? "star.fill" : "star")
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.14), in: .circle)
                }
                .accessibilityLabel(favorita ? "Remover dos favoritos" : "Favoritar")
                .accessibilityAddTraits(favorita ? .isSelected : [])
            }
            .foregroundStyle(.white)
            .buttonStyle(.plain)

            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Saindo de")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                    Text(rota.origem.nomeCurto)
                        .font(.system(size: 28, weight: .bold))
                }

                VStack(spacing: 4) {
                    if let duracao = rota.duracaoEstimadaMin {
                        Text(Formatos.duracao(minutos: duracao))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    Rectangle()
                        .fill(.white.opacity(0.45))
                        .frame(height: 1)
                }
                .padding(.bottom, 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text("Chegando em")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                    Text(rota.destino.nomeCurto)
                        .font(.system(size: 28, weight: .bold))
                }
            }
            .foregroundStyle(.white)

            Text(dataPorExtenso)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.75))
        }
        .padding(.horizontal, 16)
        .padding(.top, 56)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.river)
    }

    /// "Hoje, quarta-feira 21 de outubro".
    private var dataPorExtenso: String {
        let calendario = rota.origem.calendario
        let estilo = Date.FormatStyle(locale: calendario.locale ?? .ptBR, calendar: calendario,
                                      timeZone: calendario.timeZone)
            .weekday(.wide)
            .day()
            .month(.wide)
        return "Hoje, \(relogio.agora.formatted(estilo))"
    }

    // MARK: Blocos

    private var ficha: some View {
        VStack(spacing: 0) {
            linhaDaFicha("Embarque", rota.origem.nome)
            Divider().padding(.vertical, 8)
            linhaDaFicha("Desembarque", rota.destino.nome)
            if let duracao = rota.duracaoEstimadaMin {
                Divider().padding(.vertical, 8)
                linhaDaFicha("Duração", Formatos.duracao(minutos: duracao))
            }
            if case .pronto(let detalhe) = estado, !operadores(detalhe).isEmpty {
                Divider().padding(.vertical, 8)
                linhaDaFicha("Operadores", operadores(detalhe).joined(separator: ", "))
            }
        }
        .cartao()
    }

    private func linhaDaFicha(_ rotulo: String, _ valor: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(rotulo)
                .font(.subheadline)
                .foregroundStyle(Color.muted)
            Spacer(minLength: 0)
            Text(valor)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private var cartaoDeCondicao: some View {
        NavigationLink {
            CondicoesDoDiaView(terminais: [rota.origem, rota.destino])
        } label: {
            HStack(spacing: 12) {
                Image(systemName: nivel?.simbolo ?? "water.waves")
                    .font(.title3)
                    .foregroundStyle(nivel?.cor ?? Color.muted)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tituloDaCondicao)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(nivel?.cor ?? Color.ink)
                    Text(resumoDaCondicao)
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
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

    private var mapa: some View {
        VStack(spacing: 10) {
            MapaDaRota(rota: rota)
                .frame(height: 170)
                .clipShape(.rect(cornerRadius: 16))

            Button {
                navegacao?.aba = .mapa
                voltar()
            } label: {
                Label("Como chegar ao terminal", systemImage: "mappin.and.ellipse")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.river)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.river, lineWidth: 1.5))
            }
            .buttonStyle(.plain)
        }
    }

    private var horariosDoDia: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Horários · \(dia.nome)")
                .font(.tituloDeSecao)
                .foregroundStyle(Color.ink)

            Picker("Dia da semana", selection: $dia) {
                ForEach(DiaDaSemana.allCases) { dia in
                    Text(dia.abreviacao).tag(dia)
                }
            }
            .pickerStyle(.segmented)

            switch estado {
            case .carregando:
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            case .falhou(let mensagem):
                Label(mensagem, systemImage: "wifi.exclamationmark")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
                    .cartao()
            case .pronto(let detalhe):
                let doDia = BuscaDeSaidas.horarios(detalhe.horarios, noDia: dia)
                if doDia.isEmpty {
                    Text("Sem saídas nesse dia.")
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                        .cartao()
                } else {
                    ForEach(doDia) { horario in
                        HorarioCartao(horario: horario, rota: rota)
                    }
                }
            }

            Text("Na hora local de \(rota.origem.cidade).")
                .font(.caption)
                .foregroundStyle(Color.muted)
        }
    }

    // MARK: Dados

    private var nivel: NivelDaCondicao? {
        if case .pronto(let detalhe) = estado { return detalhe.condicao.classificacao }
        return nil
    }

    private var tituloDaCondicao: String {
        nivel.map { "Travessia \($0.titulo.lowercased())" } ?? "Condições da travessia"
    }

    private var resumoDaCondicao: String {
        switch estado {
        case .carregando: "Carregando chuva, vento e maré…"
        case .falhou: "Não foi possível carregar as condições."
        case .pronto(let detalhe):
            [detalhe.condicao.origem, detalhe.condicao.destino]
                .compactMap(\.self)
                .max { $0.classificacao < $1.classificacao }?
                .resumo ?? "Sem informação de condições para hoje."
        }
    }

    private func operadores(_ detalhe: DetalheDaRota) -> [String] {
        var vistos = Set<String>()
        return detalhe.horarios.compactMap(\.embarcacao?.operador).filter { vistos.insert($0).inserted }
    }

    private func carregar() async {
        do {
            estado = .pronto(try await horarios.detalheDaRota(rota.id, data: relogio.agora))
        } catch is CancellationError {
            return
        } catch {
            estado = .falhou(mensagemDeErro(error))
        }
    }
}

/// Mapa pequeno com os dois terminais e a linha da travessia.
struct MapaDaRota: View {
    let rota: Rota

    var body: some View {
        Map(initialPosition: .automatic) {
            Marker(rota.origem.nome, systemImage: "ferry.fill", coordinate: rota.origem.coordenada)
                .tint(.gray)
            Marker(rota.destino.nome, systemImage: "mappin", coordinate: rota.destino.coordenada)
                .tint(Color.accentColor)
            MapPolyline(coordinates: [rota.origem.coordenada, rota.destino.coordenada])
                .stroke(Color("AccentColor"), style: StrokeStyle(lineWidth: 3, dash: [6, 4]))
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .allowsHitTesting(false)
        .accessibilityLabel("Mapa da travessia de \(rota.origem.nome) até \(rota.destino.nome)")
    }
}

#Preview {
    NavigationStack {
        DetalheRotaView(rota: DadosDeExemplo.rotas[0])
    }
    .environment(Favoritos.deExemplo())
    .environment(\.locale, .ptBR)
}
