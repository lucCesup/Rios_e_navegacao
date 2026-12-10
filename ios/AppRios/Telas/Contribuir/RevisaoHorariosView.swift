import SwiftUI

struct RevisaoHorariosView: View {
    let pendente: RevisaoPendente
    let aoConcluir: () -> Void

    @Environment(\.horarios) private var horarios
    @Environment(MinhasContribuicoes.self) private var minhas: MinhasContribuicoes?
    @State private var itens: [HorarioExtraido]
    @State private var origens: [Terminal] = []
    @State private var destinosConhecidos: [Terminal] = []
    @State private var origemID: Terminal.ID?
    @State private var editandoID: HorarioExtraido.ID?
    /// Itens que a API recusou (422), pelo id local.
    @State private var recusadosPelaAPI: Set<HorarioExtraido.ID> = []
    @State private var confirmado = false
    @State private var enviando = false
    @State private var enviada: Contribuicao?
    @State private var erro: String?

    init(pendente: RevisaoPendente, aoConcluir: @escaping () -> Void) {
        self.pendente = pendente
        self.aoConcluir = aoConcluir
        _itens = State(initialValue: pendente.resultado.itens)
    }

    private var comProblema: Int { RevisaoDeHorarios.quantidadeComProblema(itens) }
    private var podeEnviar: Bool { origemID != nil && !itens.isEmpty && comProblema == 0 && !enviando }

    var body: some View {
        if let enviada {
            EnviadoView(enviada: enviada, aoConcluir: aoConcluir)
        } else {
            formulario
        }
    }

    private var formulario: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                cartaoDaOrigem

                DisclosureGroup("Ver a foto") {
                    if let dados = pendente.imagem, let imagem = UIImage(data: dados) {
                        Image(uiImage: imagem)
                            .resizable()
                            .scaledToFit()
                            .clipShape(.rect(cornerRadius: 12))
                    } else {
                        QuadroDeExemploView()
                    }
                }
                .font(.system(size: 13))
                .foregroundStyle(Color.muted)

                if !pendente.resultado.avisos.isEmpty {
                    Label(pendente.resultado.avisos.joined(separator: "\n"), systemImage: "text.badge.xmark")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.muted)
                }

                if comProblema > 0 {
                    Label(
                        comProblema == 1 ? "1 horário precisa de correção. Toque nele para editar."
                            : "\(comProblema) horários precisam de correção. Toque neles para editar.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.atencao)
                }

                ForEach(itens) { item in
                    cartaoDoHorario(item)
                }

                Button {
                    let novo = HorarioExtraido()
                    itens.append(novo)
                    editandoID = novo.id
                } label: {
                    Label("Adicionar horário", systemImage: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.river)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(Color.river, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                        )
                }
                .disabled(itens.count >= RevisaoDeHorarios.maximoDeItens)
            }
            .padding(16)
        }
        .fundoDaTela()
        .navigationTitle("Revise os horários")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) { rodape }
        .sheet(isPresented: Binding(
            get: { editandoID != nil },
            set: { if !$0 { editandoID = nil } }
        )) {
            if let indice = itens.firstIndex(where: { $0.id == editandoID }) {
                EditarHorarioView(item: $itens[indice])
                    .onDisappear {
                        recusadosPelaAPI.remove(itens[indice].id)
                        itens[indice].duvidas = []
                    }
            }
        }
        .alert("Não foi possível enviar", isPresented: Binding(
            get: { erro != nil },
            set: { if !$0 { erro = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text(erro ?? "")
        }
        .task { await carregarOrigens() }
        .task(id: origemID) { await carregarDestinos() }
    }

    private var cartaoDaOrigem: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Corrija o que a IA leu errado antes de enviar")
                .font(.system(size: 13))
                .foregroundStyle(Color.muted)
            VStack(alignment: .leading, spacing: 6) {
                Text("Saindo de")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.muted)
                Picker("Terminal", selection: $origemID) {
                    Text("Escolha").tag(Terminal.ID?.none)
                    ForEach(origens) { terminal in
                        Text(terminal.nome).tag(Optional(terminal.id))
                    }
                }
                .labelsHidden()
                .tint(Color.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.linha, lineWidth: 1))
            }
        }
        .cartao(12)
    }

    private func cartaoDoHorario(_ item: HorarioExtraido) -> some View {
        let comAviso = !RevisaoDeHorarios.problemas(em: item).isEmpty || recusadosPelaAPI.contains(item.id)
            || !item.duvidas.isEmpty
        return HStack(alignment: .top, spacing: 8) {
            Button {
                editandoID = item.id
            } label: {
                HorarioExtraidoLinha(
                    item: item,
                    destinoReconhecido: RevisaoDeHorarios.reconhecerDestino(item.destino, entre: destinosConhecidos),
                    origemEscolhida: origemID != nil,
                    recusadoPelaAPI: recusadosPelaAPI.contains(item.id)
                )
            }
            .buttonStyle(.plain)

            Button {
                itens.removeAll { $0.id == item.id }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.muted)
                    .frame(width: 36, height: 36)
                    .background(Color.ground, in: .rect(cornerRadius: 10))
            }
            .accessibilityLabel("Remover este horário")
        }
        .padding(12)
        .background(comAviso ? Color.atencaoFundo : Color.surface, in: .rect(cornerRadius: 14))
        .overlay {
            if comAviso {
                RoundedRectangle(cornerRadius: 14).strokeBorder(Color.atencao, lineWidth: 1.5)
            }
        }
    }

    private var rodape: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                confirmado.toggle()
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: confirmado ? "checkmark.square.fill" : "square")
                        .font(.system(size: 22))
                        .foregroundStyle(Color.river)
                    Text("Confirmo que os horários conferem com o quadro fotografado hoje")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.muted)
                        .multilineTextAlignment(.leading)
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(confirmado ? .isSelected : [])

            Button {
                Task { await enviar() }
            } label: {
                Text(enviando ? "Enviando…"
                     : itens.count == 1 ? "Enviar 1 horário" : "Enviar \(itens.count) horários")
            }
            .buttonStyle(BotaoPrincipal())
            .opacity(podeEnviar && confirmado ? 1 : 0.45)
            .disabled(!podeEnviar || !confirmado)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.surface)
        .overlay(alignment: .top) { Color.linha.frame(height: 1) }
    }

    private func carregarOrigens() async {
        guard origens.isEmpty, let rotas = try? await horarios.rotas(origemID: nil) else { return }
        origens = BuscaDeSaidas.origens(rotas: rotas)
    }

    /// Qualquer terminal cadastrado conta como destino reconhecido: a API cria a rota se ela não existir.
    private func carregarDestinos() async {
        guard let origemID, let terminais = try? await horarios.terminais() else {
            destinosConhecidos = []
            return
        }
        destinosConhecidos = terminais.filter { $0.id != origemID }
    }

    private func enviar() async {
        guard let origemID else { return }
        enviando = true
        defer { enviando = false }
        do {
            let contribuicao = try RevisaoDeHorarios.montarContribuicao(
                terminalID: origemID,
                itens: itens,
                metodo: pendente.resultado.metodo,
                textoOCR: pendente.resultado.textoOCR,
                destinosConhecidos: destinosConhecidos
            )
            let nova = try await horarios.enviarContribuicao(contribuicao)
            minhas?.registrarEnvio(nova)
            enviada = nova
        } catch let erroDaAPI as ErroDaAPI {
            recusadosPelaAPI = Set(erroDaAPI.itensComErro.compactMap { itens.indices.contains($0) ? itens[$0].id : nil })
            erro = erroDaAPI.mensagemParaUsuario + " Seus horários continuam aqui."
        } catch {
            erro = "Confira os horários marcados e tente de novo."
        }
    }
}

/// Conteúdo de um cartão de horário (o cartão em si é desenhado pela revisão).
struct HorarioExtraidoLinha: View {
    let item: HorarioExtraido
    let destinoReconhecido: Terminal?
    let origemEscolhida: Bool
    var recusadoPelaAPI = false

    var body: some View {
        let problemas = RevisaoDeHorarios.problemas(em: item)

        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(item.horario.isEmpty ? "--:--" : item.horario)
                .font(.system(size: 16, weight: .bold).monospacedDigit())
                .foregroundStyle(problemas.contains(.horarioInvalido) ? Color.atencao : Color.river)
                .frame(minWidth: 52, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.destino.isEmpty ? "Destino não lido" : item.destino)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(item.destino.isEmpty ? Color.atencao : Color.ink)
                if !resumo.isEmpty {
                    Text(resumo)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.muted)
                }
                if let preco = precoFormatado {
                    Text("Passagem \(preco)")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.muted)
                }
                if let destinoReconhecido {
                    Label(destinoReconhecido.nome, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.tranquila)
                } else if origemEscolhida && !item.destino.isEmpty {
                    Label("Destino ainda não cadastrado: este horário não aparece na busca por enquanto.", systemImage: "questionmark.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.muted)
                }
                ForEach(problemas, id: \.self) { problema in
                    Label(problema.mensagem, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.atencao)
                }
                ForEach(item.duvidas, id: \.self) { duvida in
                    Label(duvida.mensagem, systemImage: "eye.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.atencao)
                }
                if recusadoPelaAPI && problemas.isEmpty {
                    Label("O servidor não aceitou este horário. Confira os campos.", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.agitada)
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Toque para editar")
    }

    private var precoFormatado: String? {
        switch EntradaDePreco(texto: item.preco) {
        case .vazio: nil
        case .valor(let centavos): Formatos.preco(centavos: centavos)
        case .invalido: item.preco
        }
    }

    private var resumo: String {
        [item.dias.descricao, item.embarcacao]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}

/// Tela final do fluxo: agradece e leva o usuário de volta ao app.
struct EnviadoView: View {
    let enviada: Contribuicao
    let aoConcluir: () -> Void

    @Environment(Navegacao.self) private var navegacao: Navegacao?

    private var quantidade: Int { enviada.itens.count }

    private var mensagem: AttributedString {
        let aguardando = "aguardando confirmação"
        let texto = quantidade == 1
            ? "Seu horário foi enviado. Ele aparece como \(aguardando) até que \(enviada.confirmacoesNecessarias) outros passageiros confirmem."
            : "Seus \(quantidade) horários foram enviados. Eles aparecem como \(aguardando) até que \(enviada.confirmacoesNecessarias) outros passageiros confirmem."
        var atribuido = AttributedString(texto)
        if let faixa = atribuido.range(of: aguardando) {
            atribuido[faixa].font = .system(size: 16, weight: .bold)
            atribuido[faixa].foregroundColor = Color.atencao
        }
        return atribuido
    }

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 0)
            Image(systemName: "checkmark")
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(Color.tranquila)
                .frame(width: 104, height: 104)
                .background(Color.tranquilaFundo, in: .circle)
            Text("Obrigado pela ajuda!")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(Color.ink)
            Text(mensagem)
                .font(.system(size: 16))
                .foregroundStyle(Color.muted)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)

            Button("Ver horários da rota") {
                navegacao?.buscarSaidas(de: enviada.terminal)
                aoConcluir()
            }
            .buttonStyle(BotaoPrincipal())

            Button("Concluir", action: aoConcluir)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.river)
                .frame(minHeight: 44)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fundoDaTela()
        .navigationBarBackButtonHidden()
    }
}

struct EditarHorarioView: View {
    @Binding var item: HorarioExtraido
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let problemas = RevisaoDeHorarios.problemas(em: item)

        NavigationStack {
            Form {
                Section {
                    TextField("07:30", text: $item.horario)
                        .keyboardType(.numbersAndPunctuation)
                        .font(.title3.monospacedDigit())
                } header: {
                    Text("Horário de saída")
                } footer: {
                    aviso(.horarioInvalido, em: problemas)
                }

                Section {
                    TextField("Ex.: Camará", text: $item.destino)
                        .textInputAutocapitalization(.words)
                } header: {
                    Text("Destino")
                } footer: {
                    aviso(.destinoVazio, em: problemas)
                }

                Section {
                    HStack {
                        atalhoDeDias("Todos", DiaDaSemana.todos)
                        atalhoDeDias("Seg a Sex", DiaDaSemana.uteis)
                        atalhoDeDias("Sáb e Dom", DiaDaSemana.fimDeSemana)
                    }
                    ForEach(DiaDaSemana.allCases) { dia in
                        Toggle(dia.nome, isOn: Binding(
                            get: { item.dias.contains(dia) },
                            set: { marcado in
                                if marcado { item.dias.insert(dia) } else { item.dias.remove(dia) }
                            }
                        ))
                    }
                } header: {
                    Text("Dias")
                } footer: {
                    aviso(.semDias, em: problemas)
                }

                Section("Embarcação (opcional)") {
                    TextField("Nome da embarcação", text: $item.embarcacao)
                }

                Section {
                    TextField("R$ 0,00", text: $item.preco)
                        .keyboardType(.decimalPad)
                } header: {
                    Text("Preço da passagem (opcional)")
                } footer: {
                    aviso(.precoInvalido, em: problemas)
                }
            }
            .navigationTitle("Editar horário")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func aviso(_ problema: ProblemaNoHorario, em problemas: [ProblemaNoHorario]) -> some View {
        if problemas.contains(problema) {
            Label(problema.mensagem, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
    }

    private func atalhoDeDias(_ titulo: String, _ dias: Set<DiaDaSemana>) -> some View {
        Button(titulo) { item.dias = dias }
            .buttonStyle(.bordered)
            .tint(item.dias == dias ? .accentColor : .secondary)
            .font(.subheadline)
    }
}

#Preview {
    NavigationStack {
        RevisaoHorariosView(
            pendente: RevisaoPendente(
                imagem: nil,
                resultado: ResultadoDaExtracao(metodo: .aparelho, textoOCR: nil, itens: DadosDeExemplo.horariosExtraidos(),
                                               avisos: ["Linha 5 ilegível, ignorada."])
            ),
            aoConcluir: {}
        )
    }
    .environment(\.locale, .ptBR)
}
