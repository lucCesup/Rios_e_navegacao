import SwiftUI

/// Condições de um ou mais terminais (no detalhe da rota, origem e destino).
struct CondicoesDoDiaView: View {
    let terminais: [Terminal]

    @Environment(\.horarios) private var horarios
    @Environment(\.relogio) private var relogio
    @Environment(\.dismiss) private var voltar
    @Environment(StatusDaConexao.self) private var conexao: StatusDaConexao?
    /// Dias a partir de hoje: 0 = hoje, 1 = amanhã, 2 = depois de amanhã.
    @State private var diasAFrente = 0
    @State private var estado: Carregamento<[Condicao?]> = .carregando

    private var calendario: Calendar { terminais.first?.calendario ?? .travessias }

    private func data(diasAFrente: Int) -> Date {
        calendario.date(byAdding: .day, value: diasAFrente, to: relogio.agora) ?? relogio.agora
    }

    private var subtitulo: String {
        if terminais.count > 1 {
            terminais.map(\.nomeCurto).joined(separator: " ↔ ")
        } else {
            terminais.first?.nome ?? ""
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if conexao?.dadosSalvosEm != nil {
                    AvisoDeDadosSalvos()
                }

                fichasDeDia

                switch estado {
                case .carregando:
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                case .falhou(let mensagem):
                    Label(mensagem, systemImage: "wifi.exclamationmark")
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                        .cartao()
                case .pronto(let condicoes):
                    ForEach(Array(zip(terminais, condicoes)), id: \.0.id) { terminal, condicao in
                        if let condicao {
                            CondicaoDoTerminal(terminal: terminal, condicao: condicao, mostrarNome: terminais.count > 1)
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                if terminais.count > 1 {
                                    Text(terminal.nome)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Color.ink)
                                }
                                Text("Ainda não há condição calculada para esse dia.")
                                    .font(.subheadline)
                                    .foregroundStyle(Color.muted)
                            }
                            .cartao()
                        }
                    }
                }

                rodape
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .fundoDaTela()
        .safeAreaInset(edge: .top, spacing: 0) { cabecalho }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: diasAFrente) { await carregar() }
    }

    private var cabecalho: some View {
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
                Text("Condições da travessia")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.ink)
                Text(subtitulo)
                    .font(.caption)
                    .foregroundStyle(Color.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .background(Color.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.linha).frame(height: 1)
        }
    }

    private var fichasDeDia: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { dias in
                let escolhido = dias == diasAFrente
                Button(Formatos.dataDeViagem(data(diasAFrente: dias), agora: relogio.agora, calendario: calendario)) {
                    diasAFrente = dias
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
        .padding(.top, 12)
    }

    private var rodape: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text("Indicação apenas informativa. Não substitui os avisos oficiais da Marinha e da Capitania dos Portos.")
            } icon: {
                Image(systemName: "info.circle")
            }
            // Exigido pela licença CC BY 4.0 do Open-Meteo (ver docs/F0-fontes-de-dados.md).
            Link("Dados de clima: Open-Meteo.com", destination: URL(string: "https://open-meteo.com")!)
            Text("Marés: Marinha do Brasil (previsão)")
        }
        .font(.footnote)
        .foregroundStyle(Color.muted)
        .padding(.top, 4)
    }

    private func carregar() async {
        estado = .carregando
        let data = data(diasAFrente: diasAFrente)
        do {
            var condicoes: [Condicao?] = []
            for terminal in terminais {
                condicoes.append(try await horarios.condicao(terminalID: terminal.id, data: data))
            }
            estado = .pronto(condicoes)
        } catch is CancellationError {
            return
        } catch {
            estado = .falhou(mensagemDeErro(error))
        }
    }
}

/// As condições de um terminal: situação do dia, os três números e a tábua de marés.
private struct CondicaoDoTerminal: View {
    let terminal: Terminal
    let condicao: Condicao
    let mostrarNome: Bool

    private let semDado = "—"

    private var mareAlta: Mare? {
        condicao.mares?.filter { $0.tipo == .alta }.max { $0.alturaM < $1.alturaM }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if mostrarNome {
                Text(terminal.nome)
                    .font(.tituloDeSecao)
                    .foregroundStyle(Color.ink)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Situação geral do dia")
                    .font(.caption)
                    .foregroundStyle(Color.muted)
                HStack(spacing: 10) {
                    Image(systemName: condicao.classificacao.simbolo)
                        .font(.title2)
                        .foregroundStyle(condicao.classificacao.cor)
                    Text(condicao.classificacao == .atencao
                         ? "Travessia pede atenção"
                         : "Travessia \(condicao.classificacao.titulo.lowercased())")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(condicao.classificacao.cor)
                }
                Text(condicao.resumo)
                    .font(.subheadline)
                    .foregroundStyle(Color.ink)
                Text("Calculado às \(HorarioDoDia(data: condicao.calculadoEm, calendario: terminal.calendario).description), hora local.")
                    .font(.caption)
                    .foregroundStyle(Color.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(condicao.classificacao.corDeFundo, in: .rect(cornerRadius: 16))
            .accessibilityElement(children: .combine)

            HStack(spacing: 10) {
                numero("Maré alta", "water.waves",
                       valor: mareAlta.map { "\(Formatos.numero($0.alturaM)) m" }
                            ?? condicao.mareMaxM.map { "\(Formatos.numero($0)) m" } ?? semDado,
                       detalhe: mareAlta.map { "às \($0.hora)" } ?? "sem estação perto")
                numero("Vento", "wind",
                       valor: condicao.ventoKmh.map { "\(Formatos.numero($0, casas: 0)) km/h" } ?? semDado,
                       detalhe: condicao.rajadaKmh.map { "rajadas \(Formatos.numero($0, casas: 0))" } ?? semDado)
                numero("Chuva", "cloud.rain",
                       valor: condicao.probabilidadeChuvaPct.map { "\($0)%" } ?? semDado,
                       detalhe: condicao.chuvaMm.map { "\(Formatos.numero($0)) mm" } ?? semDado)
            }

            mares
        }
    }

    private func numero(_ titulo: String, _ simbolo: String, valor: String, detalhe: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Image(systemName: simbolo)
                .font(.subheadline)
                .foregroundStyle(Color.river)
            Text(titulo)
                .font(.caption)
                .foregroundStyle(Color.muted)
            Text(valor)
                .font(.headline)
                .foregroundStyle(Color.ink)
            Text(detalhe)
                .font(.caption2)
                .foregroundStyle(Color.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.surface, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var mares: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Marés do dia")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ink)

            switch condicao.mares {
            case nil:
                Text("Sem dados de maré agora.")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
            case let mares? where mares.isEmpty:
                Text("Não há estação de maré perto deste terminal.")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
            case let mares?:
                ForEach(mares) { mare in
                    HStack(spacing: 10) {
                        Image(systemName: mare.tipo == .alta ? "arrow.up.to.line" : "arrow.down.to.line")
                            .font(.footnote)
                            .foregroundStyle(Color.river)
                        Text("\(mare.tipo == .alta ? "Maré alta" : "Maré baixa") · \(mare.hora.description)")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(Color.ink)
                        Spacer(minLength: 0)
                        Text("\(Formatos.numero(mare.alturaM)) m")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.ink)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let estacao = condicao.mareEstacao {
                    Text("Maré de referência: \(estacao).")
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                }
            }
        }
        .cartao()
    }
}

#Preview {
    NavigationStack {
        CondicoesDoDiaView(terminais: [DadosDeExemplo.belem, DadosDeExemplo.camara])
    }
    .environment(\.locale, .ptBR)
}
