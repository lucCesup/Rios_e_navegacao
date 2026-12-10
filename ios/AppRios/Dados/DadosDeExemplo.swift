import Foundation

/// Dados de exemplo iguais ao seed do backend (`backend/app/seed.py`): mesmos ids, horários e casos,
/// para a troca do mock pela API não mudar o que aparece na tela. Terminais e rotas existem de verdade;
/// embarcações, horários, preços, condições e contribuições são fictícios.
nonisolated enum DadosDeExemplo {
    // MARK: Terminais (ids 1 a 10, na ordem do seed)

    static let belem = Terminal(
        id: 1, nome: "Terminal Hidroviário de Belém", cidade: "Belém", uf: "PA",
        latitude: -1.4497, longitude: -48.4995, fusoHorario: "America/Belem",
        endereco: "Av. Marechal Hermes, s/n — Reduto"
    )
    static let icoaraci = Terminal(
        id: 2, nome: "Terminal Hidroviário de Icoaraci", cidade: "Belém", uf: "PA",
        latitude: -1.2986, longitude: -48.4806, fusoHorario: "America/Belem", endereco: "Orla de Icoaraci"
    )
    static let camara = Terminal(
        id: 3, nome: "Porto de Camará", cidade: "Salvaterra", uf: "PA",
        latitude: -0.7600, longitude: -48.5150, fusoHorario: "America/Belem", endereco: "Vila de Camará, Ilha do Marajó"
    )
    static let cotijuba = Terminal(
        id: 4, nome: "Trapiche de Cotijuba", cidade: "Belém", uf: "PA",
        latitude: -1.2265, longitude: -48.5465, fusoHorario: "America/Belem", endereco: "Ilha de Cotijuba"
    )
    static let arapari = Terminal(
        id: 5, nome: "Terminal do Arapari", cidade: "Barcarena", uf: "PA",
        latitude: -1.5095, longitude: -48.6170, fusoHorario: "America/Belem"
    )
    static let manaus = Terminal(
        id: 6, nome: "Porto de Manaus", cidade: "Manaus", uf: "AM",
        latitude: -3.1386, longitude: -60.0262, fusoHorario: "America/Manaus", endereco: "Rua Marquês de Santa Cruz — Centro"
    )
    static let ceasa = Terminal(
        id: 7, nome: "Porto da Ceasa", cidade: "Manaus", uf: "AM",
        latitude: -3.1430, longitude: -59.9370, fusoHorario: "America/Manaus",
        endereco: "Av. Ministro Mário Andreazza — Distrito Industrial"
    )
    static let careiro = Terminal(
        id: 8, nome: "Porto do Careiro", cidade: "Careiro da Várzea", uf: "AM",
        latitude: -3.1750, longitude: -59.8900, fusoHorario: "America/Manaus"
    )
    static let parintins = Terminal(
        id: 9, nome: "Porto de Parintins", cidade: "Parintins", uf: "AM",
        latitude: -2.6280, longitude: -56.7370, fusoHorario: "America/Manaus"
    )
    static let itacoatiara = Terminal(
        id: 10, nome: "Porto de Itacoatiara", cidade: "Itacoatiara", uf: "AM",
        latitude: -3.1430, longitude: -58.4440, fusoHorario: "America/Manaus"
    )

    static let terminais = [belem, icoaraci, camara, cotijuba, arapari, manaus, ceasa, careiro, parintins, itacoatiara]

    static func terminal(_ id: Terminal.ID) -> Terminal? {
        terminais.first { $0.id == id }
    }

    // MARK: Embarcações (ids 1 a 9)

    private static let marajoExpress = Embarcacao(id: 1, nome: "Lancha Marajó Express", tipo: .lancha, operador: "Marajó Express Navegação")
    private static let soureRapida = Embarcacao(id: 2, nome: "Lancha Soure Rápida", tipo: .lancha, operador: "Rápido Soure Transportes")
    private static let ferryMarajo = Embarcacao(id: 3, nome: "Ferry Ilha do Marajó", tipo: .ferryBalsa, operador: "Travessia Marajó")
    private static let lanchaCotijuba = Embarcacao(id: 4, nome: "Lancha Cotijuba", tipo: .lancha, operador: "Cooperativa dos Barqueiros de Cotijuba")
    private static let lanchaArapari = Embarcacao(id: 5, nome: "Lancha Arapari", tipo: .lancha, operador: "Arapari Navegação")
    private static let balsaCareiro = Embarcacao(id: 6, nome: "Balsa Careiro", tipo: .ferryBalsa, operador: "Travessia Ceasa–Careiro")
    private static let expressoAmazonas = Embarcacao(id: 7, nome: "Expresso Amazonas", tipo: .expresso, operador: "Amazonas Expresso Fluvial")
    private static let expressoItacoatiara = Embarcacao(id: 8, nome: "Expresso Itacoatiara", tipo: .expresso, operador: "Amazonas Expresso Fluvial")
    private static let estrelaParintins = Embarcacao(id: 9, nome: "N/M Estrela de Parintins", tipo: .barcoRecreio, operador: "Navegação Baixo Amazonas")

    // MARK: Rotas (ids 1 a 14)

    static let rotas: [Rota] = [
        (belem, camara, 180), (camara, belem, 180),
        (icoaraci, camara, 210), (camara, icoaraci, 210),
        (icoaraci, cotijuba, 50), (cotijuba, icoaraci, 50),
        (belem, arapari, 60), (arapari, belem, 60),
        (ceasa, careiro, 30), (careiro, ceasa, 30),
        // Descendo o Amazonas é mais rápido que subindo; o expresso tem a duração no próprio horário.
        (manaus, parintins, 1200), (parintins, manaus, 1500),
        (manaus, itacoatiara, 240),
        (itacoatiara, manaus, nil),  // de propósito sem duração: chegada estimada nula
    ].enumerated().map { indice, rota in
        Rota(id: indice + 1, origem: rota.0, destino: rota.1, duracaoEstimadaMin: rota.2)
    }

    static func rota(de origem: Terminal, para destino: Terminal) -> Rota {
        rotas.first { $0.origem == origem && $0.destino == destino }!
    }

    // MARK: Horários (ids na ordem do seed)

    private static let todosOsDias = DiaDaSemana.todos
    private static let segSex = DiaDaSemana.uteis
    private static let segSab = DiaDaSemana.uteis.union([.sabado])
    private static let sabDom = DiaDaSemana.fimDeSemana

    private typealias LinhaDoSeed = (
        origem: Terminal, destino: Terminal, embarcacao: Embarcacao, horas: [String],
        dias: Set<DiaDaSemana>, preco: Int, duracao: Int?, observacao: String?
    )

    private static let linhasDoSeed: [LinhaDoSeed] = [
        // Duas empresas às 06:30 na mesma rota.
        (belem, camara, marajoExpress, ["06:30", "14:00"], segSab, 4500, nil, "Embarque até 15 min antes"),
        (belem, camara, soureRapida, ["06:30"], segSab, 4200, nil, nil),
        (belem, camara, marajoExpress, ["08:00"], [.domingo], 4500, nil, "Só aos domingos"),
        (camara, belem, marajoExpress, ["10:00", "16:00"], segSab, 4500, nil, nil),
        (camara, belem, soureRapida, ["15:30"], todosOsDias, 4200, nil, nil),
        (icoaraci, camara, ferryMarajo, ["06:00", "12:00", "16:00"], todosOsDias, 2200, nil, "Leva veículos; preço de passageiro a pé"),
        (camara, icoaraci, ferryMarajo, ["06:30", "11:00", "16:30"], todosOsDias, 2200, nil, nil),
        (icoaraci, cotijuba, lanchaCotijuba, ["08:00", "10:00", "12:00", "15:00", "17:00"], todosOsDias, 600, nil, nil),
        (cotijuba, icoaraci, lanchaCotijuba, ["07:00", "09:00", "11:00", "14:00", "16:00", "18:00"], todosOsDias, 600, nil, nil),
        (belem, arapari, lanchaArapari, ["07:00", "09:00", "12:00", "15:00", "17:30"], segSex, 1800, nil, nil),
        (belem, arapari, lanchaArapari, ["08:00", "14:00"], sabDom, 1800, nil, nil),
        (arapari, belem, lanchaArapari, ["06:00", "08:00", "11:00", "14:00", "18:30"], segSex, 1800, nil, nil),
        (arapari, belem, lanchaArapari, ["09:00", "16:00"], sabDom, 1800, nil, nil),
        (ceasa, careiro, balsaCareiro, (6...18).map { "\($0):00" }, todosOsDias, 500, nil, "Pedestre; veículos pagam à parte"),
        (careiro, ceasa, balsaCareiro, (6...18).map { "\($0):30" }, todosOsDias, 500, nil, nil),
        (manaus, parintins, estrelaParintins, ["18:00"], [.terca, .sexta], 18000, nil, "Rede; camarote sob consulta"),
        (manaus, parintins, expressoAmazonas, ["06:00"], [.segunda, .quarta, .sexta], 32000, 600, nil),
        // Saída de domingo à noite: pertence ao domingo, chega na segunda.
        (parintins, manaus, estrelaParintins, ["20:00"], [.quinta, .domingo], 18000, nil, "Rede; camarote sob consulta"),
        (parintins, manaus, expressoAmazonas, ["06:00"], [.terca, .quinta, .sabado], 32000, 660, nil),
        (manaus, itacoatiara, expressoItacoatiara, ["06:00", "14:00"], segSab, 9000, nil, nil),
        (itacoatiara, manaus, expressoItacoatiara, ["07:00", "15:00"], segSab, 9000, nil, nil),
    ]

    static let horariosPorRota: [Rota.ID: [Horario]] = {
        var proximoID = 1
        var porRota: [Rota.ID: [Horario]] = [:]
        func adicionar(_ horario: Horario, em rota: Rota) {
            porRota[rota.id, default: []].append(horario)
            proximoID += 1
        }
        for linha in linhasDoSeed {
            for hora in linha.horas {
                adicionar(
                    Horario(
                        id: proximoID, horaSaida: HorarioDoDia(texto: hora)!, diasSemana: linha.dias,
                        embarcacao: linha.embarcacao, precoCentavos: linha.preco, observacao: linha.observacao,
                        fonte: .oficial, confirmacoes: nil, duracaoEstimadaMin: linha.duracao, atualizadoEm: atualizacao
                    ),
                    em: rota(de: linha.origem, para: linha.destino)
                )
            }
        }
        // Veio da contribuição já confirmada: o app mostra "informado por passageiros".
        adicionar(
            Horario(
                id: proximoID, horaSaida: HorarioDoDia(19, 0), diasSemana: [.sexta], embarcacao: nil,
                precoCentavos: 700, observacao: nil, fonte: .contribuicao, confirmacoes: 2,
                duracaoEstimadaMin: nil, atualizadoEm: atualizacao
            ),
            em: rota(de: icoaraci, para: cotijuba)
        )
        return porRota
    }()

    private static let atualizacao = Calendar.travessias.date(from: DateComponents(year: 2026, month: 10, day: 21, hour: 9))!

    // MARK: Condições (hoje e amanhã, como o seed)

    private typealias Perfil = (NivelDaCondicao, Double, Int, Double, Double, String)

    /// Arapari, Careiro e Itacoatiara ficam sem condição, como no seed.
    private static let perfis: [Terminal.ID: [Perfil]] = [
        belem.id: [
            (.atencao, 12.5, 70, 18, 32, "Chuva moderada à tarde e maré alta perto das 14h."),
            (.tranquila, 2, 30, 10, 18, "Tempo firme pela manhã."),
        ],
        icoaraci.id: [
            (.atencao, 10, 65, 20, 35, "Vento moderado na baía do Guajará."),
            (.tranquila, 1.5, 25, 12, 20, "Sem alertas."),
        ],
        camara.id: [
            (.agitada, 28, 90, 30, 52, "Temporal previsto na baía do Marajó à tarde."),
            (.atencao, 8, 60, 22, 38, "Rajadas no início da tarde."),
        ],
        cotijuba.id: [
            (.tranquila, 3, 40, 12, 20, "Sem alertas."),
            (.tranquila, 0.5, 15, 9, 15, "Sem alertas."),
        ],
        manaus.id: [
            (.tranquila, 4, 45, 8, 15, "Calor e pancadas isoladas no fim da tarde."),
            (.atencao, 15, 75, 14, 30, "Chuva forte à tarde."),
        ],
        ceasa.id: [
            (.tranquila, 4, 45, 9, 16, "Encontro das águas calmo."),
            (.atencao, 15, 75, 16, 32, "Chuva forte à tarde."),
        ],
        parintins.id: [
            (.atencao, 18, 80, 15, 28, "Chuva forte à noite."),
            (.tranquila, 2, 20, 8, 14, "Sem alertas."),
        ],
    ]

    /// Deslocamento da maré em relação a Belém, em minutos. Os outros terminais ficam em rio, sem maré.
    private static let deslocamentoDaMare: [Terminal.ID: Int] = [belem.id: 0, icoaraci.id: -10, camara.id: -45, cotijuba.id: -15]

    /// Estação da tábua de marés de cada terminal com maré. O Camará usa Mosqueiro, uma aproximação (ver docs/F0).
    private static let estacaoDaMare: [Terminal.ID: String] = [
        belem.id: "Porto de Belém", icoaraci.id: "Porto de Belém", cotijuba.id: "Porto de Belém", camara.id: "Ilha do Mosqueiro",
    ]

    static func condicao(terminal: Terminal, data: Date, agora: Date = .now) -> Condicao? {
        let calendario = terminal.calendario
        let dias = calendario.dateComponents([.day], from: calendario.startOfDay(for: agora), to: calendario.startOfDay(for: data)).day ?? -1
        guard let perfis = perfis[terminal.id], perfis.indices.contains(dias) else { return nil }
        let (nivel, chuva, probabilidade, vento, rajada, resumo) = perfis[dias]

        let mares: [Mare] = deslocamentoDaMare[terminal.id].map { deslocamento in
            // A maré atrasa cerca de 50 min por dia.
            [(Mare.Tipo.baixa, 7 * 60 + 42, 0.3), (.alta, 13 * 60 + 58, 3.4), (.baixa, 20 * 60 + 5, 0.5)].map { tipo, minutos, altura in
                let total = (minutos + deslocamento + 50 * dias + 24 * 60) % (24 * 60)
                return Mare(tipo: tipo, hora: HorarioDoDia(total / 60, total % 60), alturaM: altura)
            }
        } ?? []

        return Condicao(
            terminalID: terminal.id, data: data, classificacao: nivel,
            chuvaMm: chuva, probabilidadeChuvaPct: probabilidade, ventoKmh: vento, rajadaKmh: rajada,
            mareMaxM: mares.map(\.alturaM).max(), mareMinM: mares.map(\.alturaM).min(), mares: mares,
            mareEstacao: estacaoDaMare[terminal.id], resumo: resumo, calculadoEm: calendario.date(bySettingHour: 6, minute: 0, second: 0, of: agora) ?? agora
        )
    }

    // MARK: Contribuições

    /// As duas contribuições pendentes do seed, vistas por um aparelho novo (não é autor nem confirmou).
    static func contribuicoesPendentes(agora: Date) -> [Contribuicao] {
        [
            Contribuicao(
                id: 2, terminal: belem, metodoExtracao: .aparelho, status: .pendente,
                enviadaEm: agora.addingTimeInterval(-2 * 3600), confirmacoes: 1, confirmacoesNecessarias: 2,
                minha: false, jaConfirmei: false,
                itens: [
                    ItemContribuido(destinoTexto: "CAMARÁ", destino: camara, horaSaida: HorarioDoDia(11, 0),
                                    diasSemana: [.sabado], embarcacaoTexto: "LANCHA MARAJÓ EXPRESS", precoCentavos: 4500),
                    ItemContribuido(destinoTexto: "ARAPARI", destino: arapari, horaSaida: HorarioDoDia(19, 0),
                                    diasSemana: DiaDaSemana.uteis, embarcacaoTexto: nil, precoCentavos: nil),
                ]
            ),
            Contribuicao(
                id: 3, terminal: manaus, metodoExtracao: .manual, status: .pendente,
                enviadaEm: agora.addingTimeInterval(-26 * 3600), confirmacoes: 0, confirmacoesNecessarias: 2,
                minha: false, jaConfirmei: false,
                itens: [
                    ItemContribuido(destinoTexto: "MAUÉS", destino: nil, horaSaida: HorarioDoDia(17, 0),
                                    diasSemana: [.quarta, .sabado], embarcacaoTexto: "N/M Comandante Silva", precoCentavos: nil),
                ]
            ),
        ]
    }

    // MARK: Foto de quadro

    /// O que o mock do OCR "lê" no quadro de exemplo. Dois itens vêm com erro de propósito,
    /// para a tela de revisão mostrar como o usuário corrige.
    static func horariosExtraidos() -> [HorarioExtraido] {
        [
            HorarioExtraido(horario: "06:30", destino: "Camará", dias: DiaDaSemana.todos,
                            embarcacao: "N/M Marajó I", preco: "R$ 32,00"),
            HorarioExtraido(horario: "10h", destino: "Camará", dias: DiaDaSemana.uteis,
                            embarcacao: "Lancha Rio Paracauari", preco: "45,00"),
            HorarioExtraido(horario: "14:3O", destino: "Camará", dias: DiaDaSemana.todos,
                            embarcacao: "N/M Marajó I", preco: "R$ 32,00"),
            HorarioExtraido(horario: "07:00", destino: "", dias: [.segunda, .quarta, .sexta],
                            embarcacao: "", preco: "R$ 30,00"),
        ]
    }

    /// Linhas desenhadas no quadro de exemplo, iguais ao que o mock "lê".
    static let linhasDoQuadro: [(horario: String, destino: String, dias: String, preco: String)] = [
        ("06:30", "CAMARÁ", "TODOS OS DIAS", "R$ 32"),
        ("10:00", "CAMARÁ", "SEG A SEX", "R$ 45"),
        ("14:30", "CAMARÁ", "TODOS OS DIAS", "R$ 32"),
        ("07:00", "P. DE PEDRAS", "SEG QUA SEX", "R$ 30"),
    ]

    static var textoDoQuadro: String {
        linhasDoQuadro.map { "\($0.destino) \($0.horario) \($0.dias) \($0.preco)" }.joined(separator: "\n")
    }
}
