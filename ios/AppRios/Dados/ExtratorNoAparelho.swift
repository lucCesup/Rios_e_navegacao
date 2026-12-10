import FoundationModels
import SwiftUI
import Vision

/// Lê o quadro no próprio aparelho: OCR com o Vision e, quando o iPhone tem Apple Intelligence,
/// estruturação com o Foundation Models. Sem o modelo, ou se ele falhar, a leitura é por regras.
nonisolated struct ExtratorNoAparelho: ExtratorDeHorarios {
    static let avisoSemModelo = "Foundation Models indisponível neste aparelho; os horários foram lidos por regras."
    static let avisoFalhaDoModelo = "O Foundation Models não conseguiu ler o quadro; os horários foram lidos por regras."

    func extrairHorarios(de imagem: Data?) async throws -> ResultadoDaExtracao {
        let dados: Data
        if let imagem {
            dados = imagem
        } else {
            // "Usar quadro de exemplo": a demonstração também passa pelo OCR de verdade.
            guard let desenho = await Self.imagemDoQuadroDeExemplo() else { throw ErroDeLeitura.semImagem }
            dados = desenho
        }

        let linhas = try await Self.reconhecerLinhas(em: dados)
        let texto = linhas.joined(separator: "\n")
        guard !texto.isEmpty else {
            // A tela de processamento mostra "Não encontramos horários…" para lista vazia.
            return ResultadoDaExtracao(metodo: .aparelho, textoOCR: "", itens: [])
        }

        var avisos: [String] = []
        var itens: [HorarioExtraido]?
        if SystemLanguageModel.default.availability == .available {
            do {
                itens = try await Self.estruturar(texto)
            } catch {
                avisos.append(Self.avisoFalhaDoModelo)
                #if DEBUG
                avisos.append("Detalhe: \(String(String(describing: error).prefix(160)))")
                #endif
            }
        } else {
            avisos.append(Self.avisoSemModelo)
        }
        let regras = LeituraPorRegras.extrair(texto)
        if let itens {
            let conferidos = ConferenciaDaLeitura.conferir(itens, com: regras.itens)
            return ResultadoDaExtracao(metodo: .aparelho, textoOCR: texto, itens: conferidos, avisos: avisos)
        }
        return ResultadoDaExtracao(metodo: .aparelho, textoOCR: texto, itens: regras.itens, avisos: avisos + regras.avisos)
    }

    enum ErroDeLeitura: Error { case semImagem }

    // MARK: - Quadro de exemplo

    @MainActor
    private static func imagemDoQuadroDeExemplo() -> Data? {
        let renderizador = ImageRenderer(
            content: QuadroDeExemploView()
                .frame(width: 360)
                .padding(12)
                .background(Color(hex: 0x20302A))
                .environment(\.locale, .ptBR)
        )
        renderizador.scale = 3
        return renderizador.uiImage?.pngData()
    }

    // MARK: - OCR

    private static func reconhecerLinhas(em dados: Data) async throws -> [String] {
        var pedido = RecognizeTextRequest()
        pedido.recognitionLevel = .accurate
        pedido.recognitionLanguages = [Locale.Language(identifier: "pt-BR")]
        pedido.usesLanguageCorrection = false
        let observacoes = try await pedido.perform(on: dados)
        let caixas = observacoes.compactMap { observacao -> (texto: String, caixa: CGRect)? in
            guard let candidato = observacao.topCandidates(1).first else { return nil }
            return (candidato.string, observacao.boundingBox.cgRect)
        }
        return linhas(de: caixas)
    }

    /// Junta as palavras do OCR em linhas: de cima para baixo e, na mesma linha, da esquerda
    /// para a direita. Coordenadas normalizadas do Vision (origem embaixo).
    static func linhas(de caixas: [(texto: String, caixa: CGRect)]) -> [String] {
        guard !caixas.isEmpty else { return [] }
        // Uma foto levemente girada desalinha o fim da linha: tolera quase a altura média de uma caixa.
        let tolerancia = caixas.map(\.caixa.height).reduce(0, +) / Double(caixas.count) * 0.9
        var grupos: [(centro: CGFloat, itens: [(texto: String, caixa: CGRect)])] = []
        for item in caixas.sorted(by: { $0.caixa.midY > $1.caixa.midY }) {
            if let ultimo = grupos.indices.last, abs(grupos[ultimo].centro - item.caixa.midY) <= tolerancia {
                grupos[ultimo].itens.append(item)
                let n = CGFloat(grupos[ultimo].itens.count)
                grupos[ultimo].centro += (item.caixa.midY - grupos[ultimo].centro) / n
            } else {
                grupos.append((item.caixa.midY, [item]))
            }
        }
        return grupos.map { grupo in
            grupo.itens.sorted { $0.caixa.minX < $1.caixa.minX }
                .map { $0.texto.trimmingCharacters(in: .whitespaces) }
                .joined(separator: "  ")
        }
    }

    // MARK: - Foundation Models

    private static let instrucoes = """
        Você organiza o texto lido (OCR) de um quadro de horários de barcos em português. \
        Cada linha do quadro com um horário vira um item. Um destino sozinho numa linha vale \
        para as linhas seguintes, e uma linha só com dias vale para os horários da linha anterior. \
        "Todos os dias", "diário" e "diariamente" viram os sete dias; "fim de semana" vira sáb e dom; \
        "seg a sáb" vira de segunda a sábado. Balsa, lancha, ferry e barco são a embarcação, não fazem \
        parte do destino. O OCR erra letras: copie o destino inteiro, sem cortar. Não invente valores: \
        deixe vazio o que não estiver no texto.
        """

    private static func estruturar(_ texto: String) async throws -> [HorarioExtraido] {
        let sessao = LanguageModelSession(instructions: instrucoes)
        let resposta = try await sessao.respond(to: "Texto do quadro:\n\(texto)", generating: QuadroLido.self,
                                               options: GenerationOptions(sampling: .greedy))
        return resposta.content.itens.map { item in
            HorarioExtraido(
                horario: item.horario,
                destino: item.destino,
                dias: Set(item.dias.compactMap(Self.dia)),
                embarcacao: item.embarcacao ?? "",
                preco: item.preco ?? ""
            )
        }
    }

    private static func dia(_ sigla: String) -> DiaDaSemana? {
        switch sigla.lowercased().folding(options: .diacriticInsensitive, locale: nil).prefix(3) {
        case "seg": .segunda
        case "ter": .terca
        case "qua": .quarta
        case "qui": .quinta
        case "sex": .sexta
        case "sab": .sabado
        case "dom": .domingo
        default: nil
        }
    }
}

@Generable
nonisolated struct QuadroLido {
    @Guide(description: "Um item por linha do quadro que tenha horário.")
    var itens: [ItemLido]
}

@Generable
nonisolated struct ItemLido {
    @Guide(description: "Destino da travessia, como escrito no quadro.")
    var destino: String
    @Guide(description: "Horário de saída no formato HH:MM, por exemplo 06:30.")
    var horario: String
    @Guide(description: "Dias da semana em que sai: seg, ter, qua, qui, sex, sab, dom. Todos os dias são os sete.",
           .element(.anyOf(["seg", "ter", "qua", "qui", "sex", "sab", "dom"])))
    var dias: [String]
    @Guide(description: "Nome da embarcação, se estiver escrito; senão vazio.")
    var embarcacao: String?
    @Guide(description: "Preço como no quadro, por exemplo R$ 45,00; senão vazio.")
    var preco: String?
}
