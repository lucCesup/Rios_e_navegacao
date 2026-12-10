import Foundation
import SwiftData

/// Uma resposta da API guardada no aparelho, em JSON. Guardar as respostas inteiras (e não tabelas
/// de terminais, rotas e horários) mantém o cache igual ao que a API devolve, mesmo se o contrato crescer.
@Model
final class RespostaSalva {
    @Attribute(.unique) var chave: String
    var dados: Data
    var salvaEm: Date

    init(chave: String, dados: Data, salvaEm: Date) {
        self.chave = chave
        self.dados = dados
        self.salvaEm = salvaEm
    }
}

/// Acesso ao SwiftData fora da thread principal.
@ModelActor
actor CacheLocal {
    func salvar<Valor: Encodable & Sendable>(_ valor: Valor, chave: String, em data: Date) throws {
        let dados = try JSONEncoder().encode(valor)
        if let existente = try buscar(chave) {
            existente.dados = dados
            existente.salvaEm = data
        } else {
            modelContext.insert(RespostaSalva(chave: chave, dados: dados, salvaEm: data))
        }
        try modelContext.save()
    }

    /// O valor salvo e quando foi salvo, ou `nil` se não há nada com essa chave.
    func ler<Valor: Decodable & Sendable>(_ tipo: Valor.Type, chave: String) throws -> (valor: Valor, salvoEm: Date)? {
        guard let salva = try buscar(chave) else { return nil }
        return (try JSONDecoder().decode(tipo, from: salva.dados), salva.salvaEm)
    }

    func quantidade() throws -> Int {
        try modelContext.fetchCount(FetchDescriptor<RespostaSalva>())
    }

    private func buscar(_ chave: String) throws -> RespostaSalva? {
        var descritor = FetchDescriptor<RespostaSalva>(predicate: #Predicate { $0.chave == chave })
        descritor.fetchLimit = 1
        return try modelContext.fetch(descritor).first
    }
}

extension CacheLocal {
    /// O cache em disco do app. Se o disco falhar, segue com um cache em memória:
    /// o app funciona, só não guarda entre aberturas.
    static func doAparelho() -> CacheLocal {
        do {
            // Na primeira abertura a pasta ainda não existe, e o SwiftData registra um erro antes de criá-la.
            try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            return CacheLocal(modelContainer: try ModelContainer(for: RespostaSalva.self))
        } catch {
            return emMemoria()
        }
    }

    static func emMemoria() -> CacheLocal {
        // Um container em memória não falha na prática; se falhar, não há cache possível.
        let container = try! ModelContainer(for: RespostaSalva.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return CacheLocal(modelContainer: container)
    }
}

/// Chaves das respostas salvas, uma por endpoint e parâmetros.
nonisolated enum ChaveDoCache {
    static let terminais = "terminais"

    static func rotas(origemID: Terminal.ID?) -> String {
        "rotas?origem_id=\(origemID.map(String.init) ?? "")"
    }

    static func rota(_ id: Rota.ID) -> String {
        "rotas/\(id)"
    }

    static func saidas(_ consulta: ConsultaDeSaidas) -> String {
        "saidas?origem_id=\(consulta.origemID)&destino_id=\(consulta.destinoID.map(String.init) ?? "")"
            + "&data=\(dia(consulta.data))&a_partir_de=\(consulta.aPartirDe?.description ?? "")"
    }

    static func condicao(terminalID: Terminal.ID, data: Date) -> String {
        "condicoes?terminal_id=\(terminalID)&data=\(dia(data))"
    }

    /// A data no formato do contrato ("2026-10-21"). Na chave basta ser sempre o mesmo fuso.
    static func dia(_ data: Date, calendario: Calendar = .travessias) -> String {
        let c = calendario.dateComponents([.year, .month, .day], from: data)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
