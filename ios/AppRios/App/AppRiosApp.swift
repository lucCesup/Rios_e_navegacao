import SwiftUI

@main
struct AppRiosApp: App {
    @State private var horarios: any HorariosRepository
    @State private var extrator: any ExtratorDeHorarios = ExtratorNoAparelho()
    @State private var conexao: StatusDaConexao
    @State private var favoritos = Favoritos()
    @State private var minhasContribuicoes = MinhasContribuicoes()
    /// Só a primeira abertura mostra a boas-vindas. Para rever: `-viuBoasVindas NO`.
    @AppStorage("viuBoasVindas") private var viuBoasVindas = false

    init() {
        let conexao = StatusDaConexao()
        // O remoto é a API real (endereço: `-urlDaAPI` ou `EnderecoDaAPI.padrao`), com o cache offline por cima.
        // Em Debug, `-dadosDeExemplo` volta ao mock (os testes de interface dependem dos dados fixos dele)
        // e `-offline` simula o aparelho sem sinal sobre o mock.
        let remoto: any HorariosRepository
        #if DEBUG
        let argumentos = ProcessInfo.processInfo.arguments
        if argumentos.contains("-dadosDeExemplo") || argumentos.contains("-offline") {
            remoto = MockHorariosRepository(offline: argumentos.contains("-offline"))
        } else {
            remoto = RepositorioDaAPI()
        }
        #else
        remoto = RepositorioDaAPI()
        #endif
        let cache = CacheLocal.doAparelho()
        // Em Debug, `-extratorDeExemplo` usa o resultado fixo do mock (os testes de interface dependem dele).
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-extratorDeExemplo") {
            _extrator = State(initialValue: MockExtratorDeHorarios())
        }
        #endif
        _conexao = State(initialValue: conexao)
        _horarios = State(initialValue: RepositorioComCache(remoto: remoto, cache: cache, status: conexao, relogio: .doLancamento))
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if let vitrine = Vitrine.pedida {
                    vitrine.tela
                        .preferredColorScheme(vitrine.escura ? .dark : .light)
                } else {
                    inicio
                }
                #else
                inicio
                #endif
            }
                .environment(\.horarios, horarios)
                .environment(\.extrator, extrator)
                .environment(\.relogio, .doLancamento)
                .environment(conexao)
                .environment(favoritos)
                .environment(minhasContribuicoes)
                .environment(\.locale, .ptBR)
        }
    }
}

extension AppRiosApp {
    @ViewBuilder
    private var inicio: some View {
        // O protótipo é uma referência clara; o app segue o mesmo visual. O esquema só vira
        // escuro onde a tela tem fundo escuro, para a barra de status ficar legível; cada
        // ramo decide em um único lugar (o RootView decide pela aba da câmera).
        if viuBoasVindas {
            RootView()
        } else {
            BoasVindasView { withAnimation { viuBoasVindas = true } }
                .preferredColorScheme(.dark)
        }
    }
}

extension EnvironmentValues {
    @Entry var horarios: any HorariosRepository = MockHorariosRepository()
    @Entry var extrator: any ExtratorDeHorarios = MockExtratorDeHorarios()
}
