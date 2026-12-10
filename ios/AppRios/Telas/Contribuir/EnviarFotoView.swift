import PhotosUI
import SwiftUI

/// Uma foto já lida, esperando a revisão do usuário.
struct RevisaoPendente: Identifiable, Hashable {
    let id = UUID()
    /// `nil` quando o usuário escolheu o quadro de exemplo.
    let imagem: Data?
    let resultado: ResultadoDaExtracao
}

/// Passos do fluxo de envio, empilhados na ordem em que o usuário os vê.
enum PassoDoEnvio: Hashable {
    case processando(Data?)
    case revisao(RevisaoPendente)
}

private extension Color {
    static let fundoCamera = Color(hex: 0x0B1418)
    static let visor = Color(hex: 0xF3B98E)
}

struct EnviarFotoView: View {
    @State private var itemDaGaleria: PhotosPickerItem?
    @State private var caminho: [PassoDoEnvio] = []
    @State private var erro: String?
    @Environment(Navegacao.self) private var navegacao: Navegacao?

    var body: some View {
        NavigationStack(path: $caminho) {
            VStack(spacing: 0) {
                topo
                Spacer(minLength: 0)
                VStack(spacing: 28) {
                    QuadroDeExemploView()
                        .rotationEffect(.degrees(-2))
                        .padding(24)
                        .overlay { CantosDoVisor() }
                    Text("Enquadre o quadro inteiro, de frente e sem reflexo. A leitura acontece no seu iPhone.")
                        .font(.system(size: 15))
                        .foregroundStyle(Color(hex: 0xE6ECEC))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                Spacer(minLength: 0)
                rodape
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.fundoCamera.ignoresSafeArea())
            .foregroundStyle(.white)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { navegacao?.cameraAberta = caminho.isEmpty }
            .onChange(of: caminho) { _, novo in navegacao?.cameraAberta = novo.isEmpty }
            .navigationDestination(for: PassoDoEnvio.self) { passo in
                switch passo {
                case .processando(let imagem):
                    ProcessandoView(imagem: imagem, caminho: $caminho)
                case .revisao(let pendente):
                    RevisaoHorariosView(pendente: pendente) {
                        caminho.removeAll()
                    }
                }
            }
            .onChange(of: itemDaGaleria) { _, item in
                guard let item else { return }
                Task {
                    let dados = try? await item.loadTransferable(type: Data.self)
                    itemDaGaleria = nil
                    if let dados {
                        caminho.append(.processando(dados))
                    } else {
                        erro = "Não foi possível abrir a foto escolhida."
                    }
                }
            }
            .alert("Não foi possível abrir a foto", isPresented: Binding(
                get: { erro != nil },
                set: { if !$0 { erro = nil } }
            )) {
                Button("OK") {}
            } message: {
                Text(erro ?? "")
            }
        }
    }

    private var topo: some View {
        HStack {
            Label("Enviar horários", systemImage: "camera")
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(.white.opacity(0.14), in: .capsule)
            Spacer()
            NavigationLink {
                ConfirmarHorariosView()
            } label: {
                Image(systemName: "person.2.badge.gearshape")
                    .font(.system(size: 17))
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.14), in: .circle)
            }
            .accessibilityLabel("Confirmar horários de outros passageiros")
        }
        .padding(16)
    }

    private var rodape: some View {
        HStack {
            PhotosPicker(selection: $itemDaGaleria, matching: .images) {
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 20))
                    .frame(width: 52, height: 52)
                    .background(Color(hex: 0x26363C), in: .rect(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.5), lineWidth: 1))
            }
            .accessibilityLabel("Escolher foto")
            Spacer()
            Button {
                caminho.append(.processando(nil))
            } label: {
                Circle()
                    .strokeBorder(.white, lineWidth: 4)
                    .frame(width: 78, height: 78)
                    .overlay { Circle().fill(.white).frame(width: 60, height: 60) }
            }
            .accessibilityLabel("Usar quadro de exemplo")
            Spacer()
            Color.clear.frame(width: 52, height: 52)
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 48)
    }
}

/// Quatro cantos de visor de câmera em volta do conteúdo.
private struct CantosDoVisor: View {
    var body: some View {
        ZStack {
            canto(.topLeading, graus: 0)
            canto(.topTrailing, graus: 90)
            canto(.bottomTrailing, graus: 180)
            canto(.bottomLeading, graus: 270)
        }
    }

    private func canto(_ alinhamento: Alignment, graus: Double) -> some View {
        Path { caminho in
            caminho.move(to: CGPoint(x: 0, y: 36))
            caminho.addArc(tangent1End: .zero, tangent2End: CGPoint(x: 36, y: 0), radius: 10)
            caminho.addLine(to: CGPoint(x: 36, y: 0))
        }
        .stroke(Color.visor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
        .frame(width: 36, height: 36)
        .rotationEffect(.degrees(graus))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alinhamento)
    }
}

/// Segunda tela do fluxo: a leitura do quadro, em três etapas.
struct ProcessandoView: View {
    let imagem: Data?
    @Binding var caminho: [PassoDoEnvio]

    @Environment(\.extrator) private var extrator
    @State private var resultado: ResultadoDaExtracao?
    @State private var etapa = 0
    @State private var linhaEmbaixo = false
    @State private var erro: String?

    private var etapas: [(titulo: String, subtitulo: String)] {
        let avisos = resultado?.avisos ?? []
        let porRegras = avisos.contains(ExtratorNoAparelho.avisoSemModelo)
            || avisos.contains(ExtratorNoAparelho.avisoFalhaDoModelo)
        return [
            ("Lendo o texto da foto", "Reconhecimento de texto com o Vision"),
            ("Organizando os horários com IA",
             porRegras ? "Leitura por regras no aparelho (Foundation Models não disponível)"
                 : "Foundation Models separa destino, dia, horário, embarcação e preço"),
            ("Preparando a revisão", "Itens com pouca certeza ficam marcados para você conferir"),
        ]
    }

    /// A extração acabou e a animação já chegou na última etapa.
    private var concluido: Bool { resultado != nil && etapa >= 2 }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button("Cancelar") { caminho.removeAll() }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.river)
                Spacer()
                Text("Etapa \(min(etapa + 1, 3)) de 3")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.muted)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Lendo o quadro de horários")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(Color.ink)
                Text("Tudo acontece no seu iPhone. Nada é enviado antes da sua revisão.")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.muted)
            }

            foto

            VStack(spacing: 10) {
                ForEach(etapas.indices, id: \.self) { indice in
                    cartaoDaEtapa(indice)
                }
            }

            Spacer(minLength: 0)
            rodape
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fundoDaTela()
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden()
        .task { await extrair() }
        .task { await avancarEtapas() }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                linhaEmbaixo = true
            }
        }
        .alert("Não foi possível ler a foto", isPresented: Binding(
            get: { erro != nil },
            set: { if !$0 { erro = nil } }
        )) {
            Button("OK") { caminho.removeAll() }
        } message: {
            Text(erro ?? "")
        }
    }

    private var foto: some View {
        Group {
            if let imagem, let uiImage = UIImage(data: imagem) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 210)
                    .clipShape(.rect(cornerRadius: 16))
            } else {
                QuadroDeExemploView(compacto: true)
                    .frame(height: 210)
                    .clipShape(.rect(cornerRadius: 16))
            }
        }
        .overlay {
            if !concluido {
                GeometryReader { proxy in
                    Rectangle()
                        .fill(Color.visor)
                        .frame(height: 3)
                        .shadow(color: Color.visor, radius: 6)
                        .offset(y: linhaEmbaixo ? proxy.size.height - 3 : 0)
                }
                .clipShape(.rect(cornerRadius: 16))
                .accessibilityHidden(true)
            }
        }
    }

    private func cartaoDaEtapa(_ indice: Int) -> some View {
        let feita = indice < etapa || (indice == 2 && concluido)
        let ativa = !feita && indice == etapa
        return HStack(spacing: 12) {
            ZStack {
                if feita {
                    Circle().fill(Color.tranquila)
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                } else if ativa {
                    ProgressView().tint(Color.river)
                } else {
                    Circle().strokeBorder(Color.linha, lineWidth: 2)
                }
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text(etapas[indice].titulo)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(feita || ativa ? Color.ink : Color.muted)
                Text(etapas[indice].subtitulo)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(Color.surface, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var rodape: some View {
        if concluido, let resultado {
            Button {
                caminho.append(.revisao(RevisaoPendente(imagem: imagem, resultado: resultado)))
            } label: {
                Text(resultado.itens.count == 1 ? "Revisar 1 horário encontrado"
                     : "Revisar \(resultado.itens.count) horários encontrados")
            }
            .buttonStyle(BotaoPrincipal())
            .frame(height: 54)
        } else {
            Text("Aguarde alguns segundos…")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.river)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Color.river50, in: .rect(cornerRadius: 16))
        }
    }

    private func extrair() async {
        do {
            let lido = try await extrator.extrairHorarios(de: imagem)
            if lido.itens.isEmpty {
                erro = "Não encontramos horários nessa foto. Tente uma foto mais próxima e sem reflexo."
            } else {
                resultado = lido
            }
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { erro = "Tente de novo com outra foto." }
        }
    }

    private func avancarEtapas() async {
        for proxima in 1...2 {
            try? await Task.sleep(for: .milliseconds(800))
            if Task.isCancelled { return }
            etapa = proxima
        }
    }
}

/// Desenho de um quadro de horários, usado quando não há foto de verdade.
struct QuadroDeExemploView: View {
    var compacto = false

    private let papel = Color(hex: 0xF2E7B6)
    private let divisoria = Color(hex: 0x6F7E6A)

    var body: some View {
        VStack(spacing: compacto ? 5 : 10) {
            Text("HORÁRIOS DE SAÍDA")
                .font(.system(size: compacto ? 10 : 13, weight: .bold, design: .monospaced))
                .frame(maxWidth: .infinity)
            Rectangle().fill(divisoria).frame(height: 1)
            ForEach(DadosDeExemplo.linhasDoQuadro, id: \.horario) { linha in
                HStack(spacing: 6) {
                    Text(linha.horario)
                    Text(linha.destino)
                    Spacer(minLength: 0)
                    Text(linha.dias)
                        .font(.system(size: compacto ? 7 : 9, design: .monospaced))
                    Text(linha.preco)
                }
                .font(.system(size: compacto ? 9 : 11, design: .monospaced))
                Rectangle().fill(divisoria).frame(height: 1)
            }
        }
        .foregroundStyle(papel)
        .padding(compacto ? 14 : 18)
        .frame(maxWidth: .infinity)
        .background(Color(hex: 0x20302A), in: .rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: 0x5B3A22), lineWidth: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Quadro de horários de exemplo")
    }
}

#Preview {
    EnviarFotoView()
        .environment(\.locale, .ptBR)
}

#Preview("Quadro") {
    QuadroDeExemploView()
        .padding()
}
