import SwiftUI

/// Campo de terminal num formulário: rótulo pequeno em cima e o nome inteiro embaixo,
/// porque os nomes são longos ("Terminal Hidroviário de Icoaraci").
struct CampoDeTerminal: View {
    let rotulo: String
    let simbolo: String
    let terminal: Terminal?
    let vazio: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: simbolo)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(rotulo)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(terminal?.nome ?? vazio)
                    .foregroundStyle(terminal == nil ? .secondary : .primary)
                if let terminal {
                    Text("\(terminal.cidade) – \(terminal.uf)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Lista de terminais agrupada por cidade, com busca sem acento.
struct EscolherTerminalView: View {
    let titulo: String
    let terminais: [Terminal]
    @Binding var selecao: Terminal.ID?
    /// Primeira opção da lista que deixa a seleção vazia (ex.: "Qualquer destino").
    var opcaoVazia: String? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var texto = ""

    private var grupos: [GrupoDeTerminais] {
        ListaDeTerminais.agrupadosPorCidade(ListaDeTerminais.filtrar(terminais, texto: texto))
    }

    var body: some View {
        List {
            if let opcaoVazia, texto.isEmpty {
                Section {
                    linha(opcaoVazia, detalhe: nil, marcado: selecao == nil) {
                        selecao = nil
                    }
                }
            }
            ForEach(grupos) { grupo in
                Section("\(grupo.cidade) – \(grupo.uf)") {
                    ForEach(grupo.terminais) { terminal in
                        linha(terminal.nome, detalhe: terminal.endereco, marcado: selecao == terminal.id) {
                            selecao = terminal.id
                        }
                    }
                }
            }
        }
        .overlay {
            if grupos.isEmpty {
                ContentUnavailableView.search(text: texto)
            }
        }
        .searchable(text: $texto, prompt: "Nome ou cidade")
        .navigationTitle(titulo)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func linha(_ nome: String, detalhe: String?, marcado: Bool, acao: @escaping () -> Void) -> some View {
        Button {
            acao()
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(nome)
                        .foregroundStyle(.primary)
                    if let detalhe {
                        Text(detalhe)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if marcado {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .tint(.primary)
        .accessibilityAddTraits(marcado ? .isSelected : [])
    }
}

#Preview {
    @Previewable @State var selecao: Terminal.ID? = 1
    NavigationStack {
        EscolherTerminalView(titulo: "Saindo de", terminais: DadosDeExemplo.terminais, selecao: $selecao)
    }
}
