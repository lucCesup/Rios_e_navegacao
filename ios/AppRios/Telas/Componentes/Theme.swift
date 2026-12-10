import SwiftUI

// Cores e fontes do protótipo visual (docs/prototipo/README.md).
// O protótipo é uma referência clara e as telas usam estes tons fixos,
// para ficarem iguais à referência na apresentação.

extension Color {
    /// Texto principal.
    static let ink = Color(hex: 0x10262E)
    /// Texto secundário.
    static let muted = Color(hex: 0x4A5F66)
    /// Cor principal: botões, cabeçalhos.
    static let river = Color(hex: 0x0D5363)
    /// Fundo suave da cor principal.
    static let river50 = Color(hex: 0xE4F0F1)
    /// Fundo das telas.
    static let ground = Color(hex: 0xF5F3EE)
    /// Cartões.
    static let surface = Color(hex: 0xFFFFFF)
    /// Bordas e divisórias.
    static let linha = Color(hex: 0xDCE3E3)
    /// Aba "Enviar", favoritos, pino selecionado.
    static let destaque = Color(hex: 0xB04E19)

    static let tranquila = Color(hex: 0x2B7044)
    static let tranquilaFundo = Color(hex: 0xE3F2E8)
    static let atencao = Color(hex: 0x8A5604)
    static let atencaoFundo = Color(hex: 0xFBEFD6)
    static let agitada = Color(hex: 0xA8382A)
    static let agitadaFundo = Color(hex: 0xFBE7E3)

    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension Font {
    /// Título de tela, como no protótipo (30 pt).
    static let tituloDeTela = Font.system(size: 30, weight: .bold)
    /// Título de seção dentro da tela.
    static let tituloDeSecao = Font.system(size: 17, weight: .semibold)
}

extension View {
    /// Cartão branco de cantos redondos, a caixa padrão do protótipo.
    func cartao(_ espaco: CGFloat = 14) -> some View {
        padding(espaco)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: .rect(cornerRadius: 16))
    }

    /// Fundo bege das telas, por baixo de tudo.
    func fundoDaTela() -> some View {
        background(Color.ground)
    }
}

/// Botão principal: largo, na cor do rio, como o "Buscar saídas" do protótipo.
struct BotaoPrincipal: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.river.opacity(configuration.isPressed ? 0.85 : 1), in: .rect(cornerRadius: 14))
    }
}
