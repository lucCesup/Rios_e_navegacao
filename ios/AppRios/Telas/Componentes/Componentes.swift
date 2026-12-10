import MapKit
import SwiftUI

/// Estado de uma tela que carrega dados do repositório.
enum Carregamento<Valor> {
    case carregando
    case pronto(Valor)
    case falhou(String)
}

extension Terminal {
    var coordenada: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Nome enxuto para listas apertadas: "Terminal Hidroviário de Belém" vira "Belém".
    var nomeCurto: String {
        let prefixos = ["Terminal Hidroviário de ", "Terminal Hidroviário do ", "Terminal Hidroviário ",
                        "Terminal de ", "Terminal do ", "Terminal da ", "Terminal ",
                        "Porto de ", "Porto do ", "Porto da ", "Porto "]
        for prefixo in prefixos where nome.hasPrefix(prefixo) {
            return String(nome.dropFirst(prefixo.count))
        }
        return nome
    }
}

extension NivelDaCondicao {
    var cor: Color {
        switch self {
        case .tranquila: .tranquila
        case .atencao: .atencao
        case .agitada: .agitada
        }
    }

    /// Fundo suave da mesma cor, para selos e faixas.
    var corDeFundo: Color {
        switch self {
        case .tranquila: .tranquilaFundo
        case .atencao: .atencaoFundo
        case .agitada: .agitadaFundo
        }
    }
}

extension ErroDaAPI {
    /// Texto para a tela, escolhido pelo `codigo` do erro (o `mensagem` da API é técnico).
    var mensagemParaUsuario: String {
        switch self {
        case .semConexao: "Confira sua internet e tente de novo."
        case .requisicaoInvalida, .erroInterno: "Algo deu errado do nosso lado. Tente de novo daqui a pouco."
        case .naoEncontrado: "Não encontramos esse terminal ou rota. Ele pode ter sido removido."
        case .conflito: "Essa ação já foi feita."
        case .validacao: "Alguns dados não foram aceitos. Confira os itens marcados."
        case .indisponivel: "O serviço está fora do ar agora. Tente de novo mais tarde."
        }
    }
}

extension ErroDaAPI {
    var titulo: String {
        switch self {
        case .semConexao: "Sem conexão"
        case .naoEncontrado: "Não encontrado"
        case .indisponivel: "Serviço fora do ar"
        case .requisicaoInvalida, .conflito, .validacao, .erroInterno: "Algo deu errado"
        }
    }

    var simbolo: String {
        switch self {
        case .semConexao: "wifi.slash"
        case .naoEncontrado: "questionmark.folder"
        case .indisponivel: "clock.badge.exclamationmark"
        case .requisicaoInvalida, .conflito, .validacao, .erroInterno: "exclamationmark.triangle"
        }
    }

    /// Tentar de novo não resolve um recurso que não existe.
    var podeTentarDeNovo: Bool { self != .naoEncontrado }

    init(_ erro: any Error) {
        self = erro as? ErroDaAPI ?? .semConexao
    }
}

/// Estado de erro de tela inteira, com o texto escolhido pelo código do erro.
struct ErroView: View {
    let erro: ErroDaAPI
    let tentarDeNovo: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(erro.titulo, systemImage: erro.simbolo)
        } description: {
            Text(erro.mensagemParaUsuario)
        } actions: {
            if erro.podeTentarDeNovo {
                Button("Tentar de novo", action: tentarDeNovo)
                    .buttonStyle(.glassProminent)
            }
        }
    }
}

func mensagemDeErro(_ erro: any Error) -> String {
    (erro as? ErroDaAPI ?? .semConexao).mensagemParaUsuario
}

/// Linha de uma saída: horário grande à esquerda, detalhes à direita.
struct SaidaLinha: View {
    let horaSaida: HorarioDoDia
    let embarcacao: Embarcacao?
    let duracaoMin: Int?
    let precoCentavos: Int?
    let fonte: FonteDoHorario
    let confirmacoes: Int?
    var observacao: String? = nil
    var destino: String? = nil
    var chegada: String? = nil
    var status: StatusDaSaida = .normal

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(horaSaida.description)
                    .font(.title2.monospacedDigit().weight(.semibold))
                    .strikethrough(status == .jaSaiu)
                switch status {
                case .proxima:
                    Text("Próxima")
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.tint, in: .capsule)
                        .foregroundStyle(.white)
                case .jaSaiu:
                    Text("Já saiu")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                case .normal:
                    EmptyView()
                }
            }
            .fixedSize()

            VStack(alignment: .leading, spacing: 3) {
                if let destino {
                    Text(destino)
                        .font(.headline)
                }
                if let embarcacao {
                    Text("\(Image(systemName: embarcacao.tipo.simbolo)) \(embarcacao.nome)")
                        .font(.subheadline)
                    Text(embarcacao.operador)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(Image(systemName: "ferry")) Embarcação não informada")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if !detalhes.isEmpty {
                    Text(detalhes)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let observacao {
                    Text("\(Image(systemName: "info.circle")) \(observacao)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                FonteSelo(fonte: fonte, confirmacoes: confirmacoes)
            }

            Spacer(minLength: 0)
        }
        .opacity(status == .jaSaiu ? 0.5 : 1)
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var detalhes: String {
        var partes: [String] = []
        if let embarcacao { partes.append(embarcacao.tipo.nome) }
        if let duracaoMin { partes.append(Formatos.duracao(minutos: duracaoMin)) }
        if let chegada { partes.append(chegada) }
        if let precoCentavos { partes.append(Formatos.preco(centavos: precoCentavos)) }
        return partes.joined(separator: " · ")
    }
}

extension SaidaLinha {
    init(saida: Saida, mostrarDestino: Bool, status: StatusDaSaida = .normal) {
        self.init(
            horaSaida: saida.horaSaida,
            embarcacao: saida.embarcacao,
            duracaoMin: saida.duracaoMin,
            precoCentavos: saida.precoCentavos,
            fonte: saida.fonte,
            confirmacoes: saida.confirmacoes,
            observacao: saida.observacao,
            destino: mostrarDestino ? saida.rota.destino.nome : nil,
            chegada: saida.chegadaEstimadaEm.map {
                Formatos.chegada($0, partida: saida.partidaEm, calendarioDoDestino: saida.rota.destino.calendario)
            },
            status: status
        )
    }

    init(horario: Horario, rota: Rota) {
        self.init(
            horaSaida: horario.horaSaida,
            embarcacao: horario.embarcacao,
            duracaoMin: horario.duracaoEstimadaMin ?? rota.duracaoEstimadaMin,
            precoCentavos: horario.precoCentavos,
            fonte: horario.fonte,
            confirmacoes: horario.confirmacoes,
            observacao: horario.observacao
        )
    }
}

/// Diz de onde veio o horário, para o passageiro saber quanto confiar nele (e no preço).
struct FonteSelo: View {
    let fonte: FonteDoHorario
    let confirmacoes: Int?

    var body: some View {
        switch fonte {
        case .oficial:
            Text("\(Image(systemName: "checkmark.seal")) Horário oficial")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .contribuicao:
            Text("\(Image(systemName: "person.2")) \(texto)")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private var texto: String {
        guard let confirmacoes else { return "Informado por passageiros" }
        return "Informado por passageiros · \(confirmacoes) \(confirmacoes == 1 ? "confirmação" : "confirmações")"
    }
}

struct RotaLinha: View {
    let rota: Rota

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(rota.destino.nome)
                .font(.headline)
            Text([rota.destino.cidade, rota.duracaoEstimadaMin.map { Formatos.duracao(minutos: $0) }]
                .compactMap(\.self).joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

/// Resumo de uma linha das condições do dia, usado na busca e no detalhe da rota.
struct CondicaoResumoView: View {
    let titulo: String
    let classificacao: NivelDaCondicao?
    let resumo: String?
    var carregando = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: classificacao?.simbolo ?? "cloud.sun")
                .font(.title2)
                .foregroundStyle(classificacao?.cor ?? .secondary)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(classificacao.map { "\(titulo): \($0.titulo)" } ?? titulo)
                    .font(.headline)
                Text(carregando ? "Carregando chuva, vento e maré…" : resumo ?? "Sem informação de condições para hoje.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Saídas") {
    let saidas = SimuladorDaAPI.saidas(
        horarios: DadosDeExemplo.horariosPorRota,
        rotas: DadosDeExemplo.rotas,
        consulta: ConsultaDeSaidas(origemID: DadosDeExemplo.manaus.id, destinoID: nil, data: .now)
    )
    List {
        ForEach(saidas) { SaidaLinha(saida: $0, mostrarDestino: true) }
        CondicaoResumoView(titulo: "Travessia hoje", classificacao: .atencao, resumo: "Pancadas de chuva à tarde.")
    }
}

/// Cartão de uma saída, no formato do protótipo: hora à esquerda, embarcação no meio, preço à direita.
struct SaidaCartao: View {
    let saida: Saida
    var mostrarDestino = false
    var status: StatusDaSaida = .normal

    private var chegada: String? {
        saida.chegadaEstimadaEm.map {
            Formatos.chegada($0, partida: saida.partidaEm, calendarioDoDestino: saida.rota.destino.calendario)
        }
    }

    private var tipoEDuracao: String {
        [saida.embarcacao?.tipo.nome, saida.duracaoMin.map { Formatos.duracao(minutos: $0) }]
            .compactMap(\.self)
            .joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(saida.horaSaida.description)
                    .font(.system(size: 22, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color.river)
                    .strikethrough(status == .jaSaiu)
                if let chegada {
                    Text(chegada)
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                }
                switch status {
                case .proxima:
                    Text("Próxima")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.river, in: .capsule)
                case .jaSaiu:
                    Text("Já saiu")
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                case .normal:
                    EmptyView()
                }
            }
            .frame(minWidth: 64, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                if mostrarDestino {
                    Text(saida.rota.destino.nomeCurto)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.ink)
                }
                Text(saida.embarcacao?.nome ?? "Embarcação não informada")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ink)
                if !tipoEDuracao.isEmpty {
                    Text(tipoEDuracao)
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                }
                SeloDeConfirmacao(fonte: saida.fonte, confirmacoes: saida.confirmacoes)
                if let observacao = saida.observacao {
                    Text(observacao)
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                }
            }

            Spacer(minLength: 0)

            if let preco = saida.precoCentavos {
                Text(Formatos.preco(centavos: preco))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.ink)
                    .fixedSize()
            }
        }
        .cartao()
        .opacity(status == .jaSaiu ? 0.55 : 1)
        .accessibilityElement(children: .combine)
    }
}

/// Selo de quem garante o horário: oficial, confirmado por passageiros ou ainda sem confirmação.
struct SeloDeConfirmacao: View {
    let fonte: FonteDoHorario
    let confirmacoes: Int?

    var body: some View {
        Text(texto)
            .font(.caption.weight(.semibold))
            .foregroundStyle(cor)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(fundo, in: .rect(cornerRadius: 8))
    }

    private var texto: String {
        switch fonte {
        case .oficial: "Horário oficial"
        case .contribuicao:
            if let confirmacoes, confirmacoes > 0 {
                "Confirmado por \(confirmacoes) \(confirmacoes == 1 ? "pessoa" : "pessoas")"
            } else {
                "Aguardando confirmação"
            }
        }
    }

    private var cor: Color {
        switch fonte {
        case .oficial: .river
        case .contribuicao: (confirmacoes ?? 0) > 0 ? .tranquila : .atencao
        }
    }

    private var fundo: Color {
        switch fonte {
        case .oficial: .river50
        case .contribuicao: (confirmacoes ?? 0) > 0 ? .tranquilaFundo : .atencaoFundo
        }
    }
}

/// Cartão de um horário regular da rota (sem data), para a tela de detalhe.
struct HorarioCartao: View {
    let horario: Horario
    let rota: Rota

    private var tipoEDuracao: String {
        [horario.embarcacao?.tipo.nome,
         (horario.duracaoEstimadaMin ?? rota.duracaoEstimadaMin).map { Formatos.duracao(minutos: $0) }]
            .compactMap(\.self)
            .joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(horario.horaSaida.description)
                .font(.system(size: 22, weight: .bold).monospacedDigit())
                .foregroundStyle(Color.river)
                .frame(minWidth: 64, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text(horario.embarcacao?.nome ?? "Embarcação não informada")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ink)
                if !tipoEDuracao.isEmpty {
                    Text(tipoEDuracao)
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                }
                SeloDeConfirmacao(fonte: horario.fonte, confirmacoes: horario.confirmacoes)
                if let observacao = horario.observacao {
                    Text(observacao)
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                }
            }

            Spacer(minLength: 0)

            if let preco = horario.precoCentavos {
                Text(Formatos.preco(centavos: preco))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.ink)
                    .fixedSize()
            }
        }
        .cartao()
        .accessibilityElement(children: .combine)
    }
}
