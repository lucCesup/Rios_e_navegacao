import SwiftUI

/// Faixa que aparece quando a tela está mostrando dados salvos no aparelho, sem conexão.
struct AvisoDeDadosSalvos: View {
    @Environment(StatusDaConexao.self) private var conexao: StatusDaConexao?
    @Environment(\.relogio) private var relogio

    var body: some View {
        if let salvosEm = conexao?.dadosSalvosEm {
            Label {
                Text("Sem conexão. Mostrando dados salvos \(Formatos.momento(salvosEm, agora: relogio.agora)).")
            } icon: {
                Image(systemName: "wifi.slash")
            }
            .font(.footnote)
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.orange.opacity(0.18), in: .rect(cornerRadius: 12))
            .accessibilityElement(children: .combine)
        }
    }
}
