import Foundation

/// Um envio feito por este aparelho, guardado para o Perfil listar sem rede.
nonisolated struct EnvioFeito: Identifiable, Hashable, Sendable, Codable {
    /// O id que a API devolveu; serve para buscar o status atual.
    let id: Int
    /// Nome curto do terminal de origem, ex.: "Belém".
    let origem: String
    /// Ex.: "Camará" ou "3 destinos".
    let destinos: String
    let horarios: Int
    let enviadoEm: Date
    /// O último status que o app viu.
    var status: StatusDaContribuicao = .pendente
}

/// O que este aparelho já contribuiu (sem conta), guardado em UserDefaults.
@MainActor @Observable
final class MinhasContribuicoes {
    private static let chave = "minhas-contribuicoes"
    private let defaults: UserDefaults

    private struct Salvo: Codable {
        var envios: [EnvioFeito] = []
        var confirmacoes = 0
        var primeiraConfirmacaoEm: Date?
    }

    private var salvo = Salvo()

    /// O mais recente primeiro.
    var envios: [EnvioFeito] { salvo.envios }
    var ultimas: [EnvioFeito] { Array(salvo.envios.prefix(3)) }
    var quadrosEnviados: Int { salvo.envios.count }
    var horariosEnviados: Int { salvo.envios.reduce(0) { $0 + $1.horarios } }
    var confirmacoesFeitas: Int { salvo.confirmacoes }

    /// A data do primeiro envio ou da primeira confirmação; `nil` se ainda não fez nada.
    var colaboradorDesde: Date? {
        [salvo.envios.last?.enviadoEm, salvo.primeiraConfirmacaoEm].compactMap { $0 }.min()
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let dados = defaults.data(forKey: Self.chave),
           let lido = try? JSONDecoder().decode(Salvo.self, from: dados) {
            salvo = lido
        }
    }

    func registrarEnvio(_ contribuicao: Contribuicao) {
        guard !salvo.envios.contains(where: { $0.id == contribuicao.id }) else { return }
        let destinos = Set(contribuicao.itens.map { $0.destino?.nome ?? $0.destinoTexto })
        let resumo = destinos.count == 1
            ? Formatos.rotuloCurto(destinos.first ?? "")
            : "\(destinos.count) destinos"
        salvo.envios.insert(
            EnvioFeito(
                id: contribuicao.id,
                origem: Formatos.rotuloCurto(contribuicao.terminal.nome),
                destinos: resumo,
                horarios: contribuicao.itens.count,
                enviadoEm: contribuicao.enviadaEm,
                status: contribuicao.status
            ),
            at: 0
        )
        guardar()
    }

    func registrarConfirmacao(em data: Date = .now) {
        salvo.confirmacoes += 1
        salvo.primeiraConfirmacaoEm = salvo.primeiraConfirmacaoEm ?? data
        guardar()
    }

    func atualizarStatus(_ status: StatusDaContribuicao, de id: Int) {
        guard let indice = salvo.envios.firstIndex(where: { $0.id == id }), salvo.envios[indice].status != status else { return }
        salvo.envios[indice].status = status
        guardar()
    }

    fileprivate func substituir(envios: [EnvioFeito], confirmacoes: Int, primeiraConfirmacaoEm: Date?) {
        salvo = Salvo(envios: envios, confirmacoes: confirmacoes, primeiraConfirmacaoEm: primeiraConfirmacaoEm)
    }

    private func guardar() {
        guard let dados = try? JSONEncoder().encode(salvo) else { return }
        defaults.set(dados, forKey: Self.chave)
    }
}

#if DEBUG
extension MinhasContribuicoes {
    /// Números de exemplo, num armazenamento descartável, para a vitrine e as capturas.
    static func deExemplo() -> MinhasContribuicoes {
        let minhas = MinhasContribuicoes(defaults: UserDefaults(suiteName: "vitrine-minhas-contribuicoes")!)
        let dia: TimeInterval = 86_400
        minhas.substituir(
            envios: [
                EnvioFeito(id: 1, origem: "Belém", destinos: "Camará", horarios: 5, enviadoEm: .now, status: .pendente),
                EnvioFeito(id: 2, origem: "Icoaraci", destinos: "Cotijuba", horarios: 4, enviadoEm: .now - 5 * dia, status: .confirmada),
                EnvioFeito(id: 3, origem: "Camará", destinos: "Belém", horarios: 5, enviadoEm: .now - 12 * dia, status: .confirmada)
            ],
            confirmacoes: 9,
            primeiraConfirmacaoEm: .now - 30 * dia
        )
        return minhas
    }
}
#endif
