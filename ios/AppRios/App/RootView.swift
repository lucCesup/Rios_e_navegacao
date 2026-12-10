import SwiftUI

/// Navegação entre abas, para uma tela mandar o usuário para outra (ex.: "Ver saídas" no mapa).
@Observable
final class Navegacao {
    enum Aba: Hashable {
        case buscar, mapa, enviar, favoritos, perfil
    }

    var aba: Aba = .buscar
    /// A raiz da aba de envio (a câmera, de fundo escuro) está na tela.
    var cameraAberta = false
    /// Origem pedida por outra aba; a busca aplica e limpa.
    var origemPedida: Terminal.ID?

    func buscarSaidas(de terminal: Terminal) {
        origemPedida = terminal.id
        aba = .buscar
    }
}

struct RootView: View {
    @State private var navegacao = Navegacao()

    private var naCamera: Bool { navegacao.aba == .enviar && navegacao.cameraAberta }

    var body: some View {
        TabView(selection: $navegacao.aba) {
            Tab("Buscar", systemImage: "magnifyingglass", value: .buscar) {
                BuscaView()
            }
            Tab("Mapa", systemImage: "map", value: .mapa) {
                MapaTerminaisView()
            }
            Tab("Enviar horários", systemImage: "camera", value: .enviar) {
                EnviarFotoView()
            }
            Tab("Favoritos", systemImage: "star", value: .favoritos) {
                FavoritosView()
            }
            Tab("Perfil", systemImage: "person.crop.circle", value: .perfil) {
                PerfilView()
            }
        }
        .preferredColorScheme(naCamera ? .dark : .light)
        // Na câmera a barra de abas fica escura; o item selecionado usa o laranja do visor.
        .tint(naCamera ? Color(hex: 0xF3B98E) : Color.accentColor)
        .environment(navegacao)
    }
}

#Preview {
    RootView()
        .environment(Favoritos())
        .environment(\.locale, .ptBR)
}
