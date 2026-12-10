import Foundation

/// Endereço da API. Ordem: `-urlDaAPI http://IP:8000` no lançamento (ou a chave `urlDaAPI` do UserDefaults),
/// senão o padrão abaixo.
nonisolated enum EnderecoDaAPI {
    /// Nome Bonjour do Mac do projeto (`scutil --get LocalHostName` + ".local"): o iPhone na mesma rede Wi-Fi
    /// o encontra sem saber o IP. Se o nome do Mac mudar, passe `-urlDaAPI` ou grave a chave `urlDaAPI`.
    static let padrao = "http://MacBook-Air-de-Lucas.local:8000"

    static var atual: URL {
        let texto = UserDefaults.standard.string(forKey: "urlDaAPI") ?? padrao
        return URL(string: texto) ?? URL(string: padrao)!
    }
}

/// Fala com a API real (`docs/api-contract.md`). Os erros lançados são `ErroDaAPI`.
nonisolated struct RepositorioDaAPI: HorariosRepository {
    let base: URL
    let sessao: URLSession
    /// UUID deste aparelho, enviado em `X-Dispositivo-Id`.
    let dispositivoID: String

    init(base: URL = EnderecoDaAPI.atual, sessao: URLSession = .comTimeoutCurto, dispositivoID: String = Self.dispositivoDoAparelho()) {
        self.base = base
        self.sessao = sessao
        self.dispositivoID = dispositivoID
    }

    /// O contrato pede Keychain; para o projeto de faculdade basta o UserDefaults (some se o app for apagado).
    static func dispositivoDoAparelho() -> String {
        let chave = "dispositivoID"
        if let salvo = UserDefaults.standard.string(forKey: chave), UUID(uuidString: salvo) != nil { return salvo }
        let novo = UUID().uuidString
        UserDefaults.standard.set(novo, forKey: chave)
        return novo
    }

    func terminais() async throws -> [Terminal] {
        try await buscar("terminais")
    }

    func rotas(origemID: Terminal.ID?) async throws -> [Rota] {
        try await buscar("rotas", consulta: ["origem_id": origemID.map(String.init)])
    }

    func detalheDaRota(_ id: Rota.ID, data: Date) async throws -> DetalheDaRota {
        try await buscar("rotas/\(id)", consulta: ["data": ChaveDoCache.dia(data)])
    }

    func buscarSaidas(_ consulta: ConsultaDeSaidas) async throws -> [Saida] {
        try await buscar("saidas", consulta: [
            "origem_id": String(consulta.origemID),
            "destino_id": consulta.destinoID.map(String.init),
            "data": ChaveDoCache.dia(consulta.data),
            "a_partir_de": consulta.aPartirDe?.description,
        ])
    }

    func condicao(terminalID: Terminal.ID, data: Date) async throws -> Condicao? {
        let condicoes: [Condicao] = try await buscar("condicoes", consulta: [
            "terminal_id": String(terminalID), "data": ChaveDoCache.dia(data),
        ])
        return condicoes.first
    }

    func enviarContribuicao(_ nova: NovaContribuicao) async throws -> Contribuicao {
        try await enviar("contribuicoes", corpo: CorpoDeContribuicao(nova))
    }

    func contribuicoesPendentes(terminalID: Terminal.ID) async throws -> [Contribuicao] {
        try await buscar("contribuicoes", consulta: ["terminal_id": String(terminalID), "status": "pendente"])
    }

    func contribuicao(id: Contribuicao.ID) async throws -> Contribuicao {
        try await buscar("contribuicoes/\(id)")
    }

    func confirmar(contribuicaoID: Contribuicao.ID) async throws -> Contribuicao {
        try await enviar("contribuicoes/\(contribuicaoID)/confirmacoes", corpo: Optional<CorpoDeContribuicao>.none)
    }

    // MARK: - HTTP

    private func buscar<T: Decodable>(_ caminho: String, consulta: [String: String?] = [:]) async throws -> T {
        try await executar(requisicao(caminho, consulta: consulta, metodo: "GET", corpo: nil))
    }

    private func enviar<T: Decodable, Corpo: Encodable>(_ caminho: String, corpo: Corpo?) async throws -> T {
        let dados = try corpo.map { try JSONEncoder().encode($0) }
        return try await executar(requisicao(caminho, consulta: [:], metodo: "POST", corpo: dados))
    }

    private func requisicao(_ caminho: String, consulta: [String: String?], metodo: String, corpo: Data?) -> URLRequest {
        var componentes = URLComponents(url: base.appending(path: "v1/\(caminho)"), resolvingAgainstBaseURL: false)!
        let itens = consulta.compactMap { chave, valor in valor.map { URLQueryItem(name: chave, value: $0) } }
        if !itens.isEmpty { componentes.queryItems = itens.sorted { $0.name < $1.name } }
        var pedido = URLRequest(url: componentes.url!)
        pedido.httpMethod = metodo
        pedido.setValue("application/json", forHTTPHeaderField: "Accept")
        pedido.setValue(dispositivoID, forHTTPHeaderField: "X-Dispositivo-Id")
        if let corpo {
            pedido.httpBody = corpo
            pedido.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return pedido
    }

    private func executar<T: Decodable>(_ pedido: URLRequest) async throws -> T {
        let dados: Data
        let resposta: URLResponse
        do {
            (dados, resposta) = try await sessao.data(for: pedido)
        } catch is CancellationError {
            throw CancellationError()
        } catch let erro as URLError where erro.code == .cancelled {
            throw CancellationError()
        } catch {
            throw ErroDaAPI.semConexao
        }
        guard let http = resposta as? HTTPURLResponse else { throw ErroDaAPI.erroInterno }
        guard (200..<300).contains(http.statusCode) else { throw Self.erro(status: http.statusCode, corpo: dados) }
        do {
            return try JSONDecoder.daAPI.decode(T.self, from: dados)
        } catch {
            throw ErroDaAPI.erroInterno
        }
    }

    /// Traduz o envelope de erro do contrato (`erro.codigo`, `erro.detalhes[].campo`). Sem envelope, vale o status HTTP.
    static func erro(status: Int, corpo: Data) -> ErroDaAPI {
        struct Envelope: Decodable {
            struct Erro: Decodable {
                struct Detalhe: Decodable { let campo: String }
                let codigo: String
                let detalhes: [Detalhe]?
            }
            let erro: Erro
        }
        let envelope = try? JSONDecoder().decode(Envelope.self, from: corpo)
        switch envelope?.erro.codigo {
        case "requisicao_invalida": return .requisicaoInvalida
        case "nao_encontrado": return .naoEncontrado
        case "conflito": return .conflito
        case "validacao": return .validacao(campos: envelope?.erro.detalhes?.map(\.campo) ?? [])
        case "indisponivel": return .indisponivel
        case "erro_interno": return .erroInterno
        default:
            switch status {
            case 400, 405: return .requisicaoInvalida
            case 404: return .naoEncontrado
            case 409: return .conflito
            case 422: return .validacao(campos: [])
            case 503: return .indisponivel
            default: return .erroInterno
            }
        }
    }
}

extension URLSession {
    /// Sem rede ou com o servidor desligado o app deve falhar logo (e cair no cache), não esperar 60 s.
    nonisolated static let comTimeoutCurto: URLSession = {
        let configuracao = URLSessionConfiguration.ephemeral
        configuracao.timeoutIntervalForRequest = 10
        configuracao.timeoutIntervalForResource = 20
        configuracao.waitsForConnectivity = false
        return URLSession(configuration: configuracao)
    }()
}

extension JSONDecoder {
    /// Decodificador do contrato: `snake_case`, datas ISO 8601 (com fuso) e datas simples `"2026-10-21"`.
    nonisolated static var daAPI: JSONDecoder {
        let decodificador = JSONDecoder()
        // "terminal_id" vira "terminalID" (como nos modelos), não "terminalId".
        decodificador.keyDecodingStrategy = .custom { chaves in
            let chave = chaves.last!.stringValue
            guard chave.contains("_") else { return chaves.last! }
            var partes = chave.split(separator: "_").map(String.init)
            partes = partes.enumerated().map { indice, parte in
                indice == 0 ? parte : (parte == "id" ? "ID" : parte.capitalized)
            }
            return AnyKey(stringValue: partes.joined())
        }
        decodificador.dateDecodingStrategy = .custom { decoder in
            let texto = try decoder.singleValueContainer().decode(String.self)
            if let data = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(texto) { return data }
            if let data = try? Date.ISO8601FormatStyle().parse(texto) { return data }
            // Data sem hora: meio-dia UTC cai no mesmo dia em qualquer fuso do Brasil.
            if let data = try? Date.ISO8601FormatStyle().year().month().day().parse(texto) {
                return data.addingTimeInterval(12 * 3600)
            }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Data inválida: \(texto)"))
        }
        return decodificador
    }
}

private struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

/// Corpo de `POST /v1/contribuicoes`.
nonisolated private struct CorpoDeContribuicao: Encodable {
    struct Item: Encodable {
        let destinoTexto: String
        let destinoID: Int?
        let horaSaida: String
        let diasSemana: [Int]
        let embarcacaoTexto: String?
        let precoCentavos: Int?

        enum CodingKeys: String, CodingKey {
            case destinoTexto = "destino_texto", destinoID = "destino_id", horaSaida = "hora_saida"
            case diasSemana = "dias_semana", embarcacaoTexto = "embarcacao_texto", precoCentavos = "preco_centavos"
        }
    }

    let terminalID: Int
    let metodoExtracao: String
    let textoOCR: String?
    let itens: [Item]

    enum CodingKeys: String, CodingKey {
        case terminalID = "terminal_id", metodoExtracao = "metodo_extracao", textoOCR = "texto_ocr", itens
    }

    init(_ nova: NovaContribuicao) {
        terminalID = nova.terminalID
        metodoExtracao = nova.metodoExtracao.rawValue
        textoOCR = nova.textoOCR
        itens = nova.itens.map {
            Item(destinoTexto: $0.destinoTexto, destinoID: $0.destinoID, horaSaida: $0.horaSaida.description,
                 diasSemana: $0.diasSemana.map(\.rawValue).sorted(), embarcacaoTexto: $0.embarcacaoTexto,
                 precoCentavos: $0.precoCentavos)
        }
    }
}
