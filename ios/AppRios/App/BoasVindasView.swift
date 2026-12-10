import SwiftUI

/// Tela de boas-vindas, mostrada só na primeira abertura (protótipo: Main.dc.html).
struct BoasVindasView: View {
    let aoComecar: () -> Void

    var body: some View {
        GeometryReader { geo in
            // Se não couber com a ilustração inteira, achata a ilustração; em último caso, rola.
            ViewThatFits(in: .vertical) {
                ForEach([1.0, 0.8, 0.65, 0.5], id: \.self) { fator in
                    conteudo(largura: geo.size.width, alturaDaIlustracao: geo.size.width * 360 / 390 * fator, altura: geo.size.height)
                }
                ScrollView {
                    conteudo(largura: geo.size.width, alturaDaIlustracao: geo.size.width * 0.5, altura: geo.size.height)
                }
            }
        }
        .foregroundStyle(.white)
        .background(Color.river.ignoresSafeArea())
    }

    private func conteudo(largura: CGFloat, alturaDaIlustracao: CGFloat, altura: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            IlustracaoDoRio()
                .frame(height: alturaDaIlustracao)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                Text("Rios e Navegação")
                    .font(.system(size: 40, weight: .bold))
                    .tracking(-0.5)
                    .lineSpacing(-4)
                    .accessibilityAddTraits(.isHeader)
                Text("Horários de barcos e condições do rio, num só lugar.")
                    .font(.system(size: 18))
                    .foregroundStyle(Color(hex: 0xC9DCDF))
            }
            .padding(.horizontal, 28)
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 18) {
                item("magnifyingglass", "Busque saídas por origem, destino e data")
                item("camera", "Envie horários com uma foto do quadro do terminal")
                item("water.waves", "Veja maré, chuva e vento antes da travessia")
            }
            .padding(.horizontal, 28)
            .padding(.top, 28)

            Spacer(minLength: 24)

            VStack(spacing: 14) {
                Button(action: aoComecar) {
                    Text("Começar")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.river)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(.white, in: .rect(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                Text("Horários já consultados ficam salvos para usar sem internet.")
                    .font(.system(size: 13))
                    .foregroundStyle(Color(hex: 0xC9DCDF))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 40)
        }
        .frame(width: largura, alignment: .leading)
        .frame(minHeight: altura, alignment: .top)
    }

    private func item(_ simbolo: String, _ texto: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: simbolo)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color(hex: 0xF3B98E))
                .frame(width: 44, height: 44)
                .background(Color(hex: 0x16323B), in: .rect(cornerRadius: 12))
            Text(texto)
                .font(.system(size: 16))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private extension UInt32 {
    /// Cor sRGB a partir de 0xRRGGBB (o `Canvas` desenha fora do ator principal).
    nonisolated var cor: Color {
        Color(.sRGB, red: Double((self >> 16) & 0xFF) / 255, green: Double((self >> 8) & 0xFF) / 255, blue: Double(self & 0xFF) / 255)
    }
}

/// Ilustração do protótipo (viewBox 390×360), esticada para caber no espaço dado.
private struct IlustracaoDoRio: View {
    var body: some View {
        Canvas { contexto, tamanho in
            // Morros e água esticam com o espaço; sol e barco mantêm a proporção.
            let sx = tamanho.width / 390, sy = tamanho.height / 360, u = min(sx, sy)
            let escala = CGAffineTransform(scaleX: sx, y: sy)
            func uniforme(_ cx: CGFloat, _ cy: CGFloat) -> CGAffineTransform {
                CGAffineTransform(translationX: cx * sx, y: cy * sy).scaledBy(x: u, y: u).translatedBy(x: -cx, y: -cy)
            }
            func preencher(_ caminho: Path, _ cor: UInt32, _ t: CGAffineTransform? = nil) {
                contexto.fill(caminho.applying(t ?? escala), with: .color(cor.cor))
            }
            func linha(_ caminho: Path, _ cor: UInt32) {
                contexto.stroke(caminho.applying(escala), with: .color(cor.cor),
                                style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }

            preencher(Path(ellipseIn: CGRect(x: 256, y: 52, width: 88, height: 88)), 0xF3B98E, uniforme(300, 96))

            preencher(Path { p in
                p.move(to: CGPoint(x: 0, y: 210))
                p.addCurve(to: CGPoint(x: 195, y: 212), control1: CGPoint(x: 60, y: 190), control2: CGPoint(x: 120, y: 230))
                p.addCurve(to: CGPoint(x: 390, y: 206), control1: CGPoint(x: 260, y: 194), control2: CGPoint(x: 330, y: 190))
                p.addLine(to: CGPoint(x: 390, y: 360)); p.addLine(to: CGPoint(x: 0, y: 360)); p.closeSubpath()
            }, 0x0A4553)

            preencher(Path { p in
                p.move(to: CGPoint(x: 0, y: 250))
                p.addCurve(to: CGPoint(x: 200, y: 252), control1: CGPoint(x: 70, y: 232), control2: CGPoint(x: 130, y: 268))
                p.addCurve(to: CGPoint(x: 390, y: 246), control1: CGPoint(x: 270, y: 236), control2: CGPoint(x: 330, y: 232))
                p.addLine(to: CGPoint(x: 390, y: 360)); p.addLine(to: CGPoint(x: 0, y: 360)); p.closeSubpath()
            }, 0x083A46)

            preencher(Path { p in
                p.move(to: CGPoint(x: 0, y: 150))
                for (x, y) in [(40, 132), (70, 144), (110, 120), (150, 140), (190, 126), (230, 146),
                               (260, 134), (300, 150), (340, 136), (390, 152), (390, 214)] {
                    p.addLine(to: CGPoint(x: x, y: y))
                }
                p.addCurve(to: CGPoint(x: 195, y: 212), control1: CGPoint(x: 330, y: 196), control2: CGPoint(x: 260, y: 226))
                p.addCurve(to: CGPoint(x: 0, y: 212), control1: CGPoint(x: 130, y: 198), control2: CGPoint(x: 60, y: 192))
                p.closeSubpath()
            }, 0x11695A)

            // Barco.
            let barco = uniforme(197, 238)
            preencher(Path { p in
                p.move(to: CGPoint(x: 132, y: 238)); p.addLine(to: CGPoint(x: 262, y: 238))
                p.addLine(to: CGPoint(x: 246, y: 262)); p.addLine(to: CGPoint(x: 148, y: 262)); p.closeSubpath()
            }, 0xFFFFFF, barco)
            preencher(Path(roundedRect: CGRect(x: 166, y: 214, width: 58, height: 24), cornerRadius: 4), 0xFFFFFF, barco)
            for x in [174, 190, 206] {
                preencher(Path(roundedRect: CGRect(x: x, y: 220, width: 10, height: 9), cornerRadius: 2), 0x0D5363, barco)
            }
            preencher(Path(CGRect(x: 192, y: 198, width: 6, height: 16)), 0xB04E19, barco)

            linha(Path { p in
                p.move(to: CGPoint(x: 110, y: 286))
                p.addCurve(to: CGPoint(x: 200, y: 286), control1: CGPoint(x: 140, y: 278), control2: CGPoint(x: 170, y: 294))
                p.addCurve(to: CGPoint(x: 290, y: 286), control1: CGPoint(x: 230, y: 278), control2: CGPoint(x: 260, y: 278))
            }, 0x5E98A4)
            linha(Path { p in
                p.move(to: CGPoint(x: 60, y: 314))
                p.addCurve(to: CGPoint(x: 150, y: 314), control1: CGPoint(x: 90, y: 306), control2: CGPoint(x: 120, y: 322))
                p.addCurve(to: CGPoint(x: 240, y: 314), control1: CGPoint(x: 180, y: 306), control2: CGPoint(x: 210, y: 306))
            }, 0x3F7F8C)
        }
    }
}

#Preview {
    BoasVindasView(aoComecar: {})
}
