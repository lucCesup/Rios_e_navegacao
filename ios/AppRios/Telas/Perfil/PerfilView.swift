import SwiftUI

/// Aba "Perfil": o que o usuário já contribuiu e os ajustes do app.
/// Sem conta: os números e as contribuições são as deste aparelho (`MinhasContribuicoes`).
struct PerfilView: View {
    @Environment(Favoritos.self) private var favoritos: Favoritos?
    @Environment(MinhasContribuicoes.self) private var minhas: MinhasContribuicoes?
    @Environment(\.horarios) private var horarios
    /// Status buscados na API nesta abertura; sem rede vale o último status guardado.
    @State private var statusAtuais: [Int: StatusDaContribuicao] = [:]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    cabecalho

                    HStack(alignment: .top, spacing: 8) {
                        numero(minhas?.quadrosEnviados ?? 0, "quadros enviados")
                        numero(minhas?.horariosEnviados ?? 0, "horários enviados")
                        numero(minhas?.confirmacoesFeitas ?? 0, "confirmações feitas")
                    }

                    Text("Últimas contribuições")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.ink)
                        .accessibilityAddTraits(.isHeader)

                    let ultimas = minhas?.ultimas ?? []
                    if ultimas.isEmpty {
                        Text("Você ainda não enviou horários. Fotografe um quadro na aba Enviar.")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.muted)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.surface, in: .rect(cornerRadius: 16))
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(ultimas.enumerated()), id: \.element.id) { indice, envio in
                                if indice > 0 { divisoria }
                                linha(envio)
                            }
                        }
                        .padding(.horizontal, 14)
                        .background(Color.surface, in: .rect(cornerRadius: 16))
                    }

                    Text("Ajustes")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.ink)
                        .accessibilityAddTraits(.isHeader)

                    VStack(spacing: 0) {
                        HStack {
                            Text("Dados salvos para uso offline")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color.ink)
                            Spacer()
                            Text(Self.tamanhoDoCache)
                                .font(.system(size: 14))
                                .foregroundStyle(Color.muted)
                        }
                        .padding(.vertical, 14)
                        .accessibilityElement(children: .combine)

                        divisoria

                        NavigationLink {
                            CondicoesDoDiaView(terminais: terminaisDasFontes)
                        } label: {
                            HStack {
                                Text("Sobre as fontes dos dados")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color.ink)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.muted)
                            }
                            .padding(.vertical, 14)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .background(Color.surface, in: .rect(cornerRadius: 16))
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 20)
            }
            .background(Color.ground)
            .toolbar(.hidden, for: .navigationBar)
            .task(id: minhas?.ultimas.map(\.id)) { await atualizarStatus() }
        }
    }

    /// Busca o status atual das últimas contribuições; se a rede falhar, fica o que já se sabia.
    private func atualizarStatus() async {
        guard let minhas else { return }
        for envio in minhas.ultimas {
            guard let atual = try? await horarios.contribuicao(id: envio.id) else { continue }
            statusAtuais[envio.id] = atual.status
            minhas.atualizarStatus(atual.status, de: envio.id)
        }
    }

    private var divisoria: some View {
        Rectangle().fill(Color(hex: 0xEEF1F1)).frame(height: 1)
    }

    private func linha(_ envio: EnvioFeito) -> some View {
        let status = statusAtuais[envio.id] ?? envio.status
        let confirmada = status == .confirmada
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(envio.origem) → \(envio.destinos)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.ink)
                Text("\(envio.horarios == 1 ? "1 horário" : "\(envio.horarios) horários") · \(dataDoEnvio(envio.enviadoEm))")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.muted)
            }
            Spacer()
            Text(rotulo(status))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(confirmada ? Color.tranquila : Color.atencao)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    confirmada ? Color.tranquilaFundo : Color.atencaoFundo,
                    in: .rect(cornerRadius: 8)
                )
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func rotulo(_ status: StatusDaContribuicao) -> String {
        switch status {
        case .pendente: "Aguardando"
        case .confirmada: "Confirmado"
        case .rejeitada: "Recusado"
        }
    }

    private func dataDoEnvio(_ data: Date) -> String {
        Calendar.current.isDateInToday(data) ? "hoje" : data.formatted(.dateTime.day().month(.abbreviated).locale(.ptBR))
    }

    private var cabecalho: some View {
        HStack(spacing: 14) {
            Text("PV")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(Color.river, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text("Passageiro")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.ink)
                if let desde = minhas?.colaboradorDesde {
                    Text("Colaborador desde \(desde.formatted(.dateTime.month(.abbreviated).year().locale(.ptBR)))")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.muted)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func numero(_ valor: Int, _ rotulo: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(valor.formatted())
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Color.river)
            Text(rotulo)
                .font(.system(size: 12))
                .foregroundStyle(Color.muted)
                .multilineTextAlignment(.leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    /// Tamanho, no disco, do banco local onde ficam as respostas salvas (SwiftData guarda em Application Support).
    private static var tamanhoDoCache: String {
        let pasta = URL.applicationSupportDirectory
        let arquivos = (try? FileManager.default.contentsOfDirectory(at: pasta, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        let bytes = arquivos
            .filter { $0.lastPathComponent.hasPrefix("default.store") }
            .compactMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }
            .reduce(0, +)
        return Int64(bytes).formatted(.byteCount(style: .file))
    }

    /// As condições abrem nos terminais da primeira rota favorita, ou nos do exemplo.
    private var terminaisDasFontes: [Terminal] {
        guard let rota = favoritos?.rotas.first else { return [DadosDeExemplo.belem, DadosDeExemplo.camara] }
        return [rota.origem, rota.destino]
    }
}

#Preview {
    PerfilView()
        .environment(\.locale, .ptBR)
}
