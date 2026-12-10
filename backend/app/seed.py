"""Dados de exemplo para desenvolvimento: terminais e rotas reais de Belém e Manaus.

Os terminais e as rotas existem; coordenadas são aproximadas. Embarcações, operadores,
horários, preços, condições e contribuições são fictícios, apenas plausíveis.

    python -m app.seed               # grava se o banco estiver vazio
    python -m app.seed --reset       # apaga tudo e grava de novo
    python -m app.seed --condicoes   # só recalcula as condições para hoje e amanhã
"""

import argparse
from datetime import UTC, datetime, time, timedelta
from decimal import Decimal
from zoneinfo import ZoneInfo

from sqlalchemy import delete, func, select, text
from sqlalchemy.orm import Session

from app import consultas
from app.db import SessionLocal
from app.models import (
    Base,
    ClassificacaoCondicao,
    CondicaoDia,
    Confirmacao,
    Contribuicao,
    ContribuicaoItem,
    Embarcacao,
    FonteHorario,
    Horario,
    MetodoExtracao,
    Rota,
    StatusContribuicao,
    Terminal,
    TipoEmbarcacao,
    normalizar_dias,
)

BELEM = "America/Belem"
MANAUS = "America/Manaus"

TODOS_OS_DIAS = [1, 2, 3, 4, 5, 6, 7]
SEG_SEX = [1, 2, 3, 4, 5]
SEG_SAB = [1, 2, 3, 4, 5, 6]
SAB_DOM = [6, 7]

# chave: (nome, cidade, uf, latitude, longitude, fuso, endereço)
TERMINAIS = {
    "belem": ("Terminal Hidroviário de Belém", "Belém", "PA", "-1.449700", "-48.499500", BELEM,
              "Av. Marechal Hermes, s/n — Reduto"),
    "icoaraci": ("Terminal Hidroviário de Icoaraci", "Belém", "PA", "-1.298600", "-48.480600", BELEM,
                 "Orla de Icoaraci"),
    "camara": ("Porto de Camará", "Salvaterra", "PA", "-0.760000", "-48.515000", BELEM,
               "Vila de Camará, Ilha do Marajó"),
    "cotijuba": ("Trapiche de Cotijuba", "Belém", "PA", "-1.226500", "-48.546500", BELEM,
                 "Ilha de Cotijuba"),
    "arapari": ("Terminal do Arapari", "Barcarena", "PA", "-1.509500", "-48.617000", BELEM, None),
    "manaus": ("Porto de Manaus", "Manaus", "AM", "-3.138600", "-60.026200", MANAUS,
               "Rua Marquês de Santa Cruz — Centro"),
    "ceasa": ("Porto da Ceasa", "Manaus", "AM", "-3.143000", "-59.937000", MANAUS,
              "Av. Ministro Mário Andreazza — Distrito Industrial"),
    "careiro": ("Porto do Careiro", "Careiro da Várzea", "AM", "-3.175000", "-59.890000", MANAUS, None),
    "parintins": ("Porto de Parintins", "Parintins", "AM", "-2.628000", "-56.737000", MANAUS, None),
    "itacoatiara": ("Porto de Itacoatiara", "Itacoatiara", "AM", "-3.143000", "-58.444000", MANAUS, None),
}

# chave: (nome, tipo, operador, capacidade)
EMBARCACOES = {
    "marajo_express": ("Lancha Marajó Express", TipoEmbarcacao.LANCHA, "Marajó Express Navegação", 120),
    "soure_rapida": ("Lancha Soure Rápida", TipoEmbarcacao.LANCHA, "Rápido Soure Transportes", 90),
    "ferry_marajo": ("Ferry Ilha do Marajó", TipoEmbarcacao.FERRY_BALSA, "Travessia Marajó", 400),
    "cotijuba": ("Lancha Cotijuba", TipoEmbarcacao.LANCHA, "Cooperativa dos Barqueiros de Cotijuba", 60),
    "arapari": ("Lancha Arapari", TipoEmbarcacao.LANCHA, "Arapari Navegação", 150),
    "balsa_careiro": ("Balsa Careiro", TipoEmbarcacao.FERRY_BALSA, "Travessia Ceasa–Careiro", 300),
    "expresso_amazonas": ("Expresso Amazonas", TipoEmbarcacao.EXPRESSO, "Amazonas Expresso Fluvial", 140),
    "expresso_itacoatiara": ("Expresso Itacoatiara", TipoEmbarcacao.EXPRESSO, "Amazonas Expresso Fluvial", 100),
    "estrela_parintins": ("N/M Estrela de Parintins", TipoEmbarcacao.BARCO_RECREIO, "Navegação Baixo Amazonas", 350),
}

# (origem, destino, duração em min; None = sem duração cadastrada)
ROTAS = [
    ("belem", "camara", 180),
    ("camara", "belem", 180),
    ("icoaraci", "camara", 210),
    ("camara", "icoaraci", 210),
    ("icoaraci", "cotijuba", 50),
    ("cotijuba", "icoaraci", 50),
    ("belem", "arapari", 60),
    ("arapari", "belem", 60),
    ("ceasa", "careiro", 30),
    ("careiro", "ceasa", 30),
    # Descendo o Amazonas é mais rápido que subindo. Duração da rota = barco de recreio;
    # o expresso tem a dele no próprio horário.
    ("manaus", "parintins", 1200),
    ("parintins", "manaus", 1500),
    ("manaus", "itacoatiara", 240),
    ("itacoatiara", "manaus", None),  # de propósito sem duração: chegada_estimada_em = null
]

# (origem, destino, embarcação, horas, dias, preço em centavos, duração própria, observação)
HORARIOS = [
    # Duas empresas às 06:30 na mesma rota: caso do índice único com embarcação na chave.
    ("belem", "camara", "marajo_express", ["06:30", "14:00"], SEG_SAB, 4500, None, "Embarque até 15 min antes"),
    ("belem", "camara", "soure_rapida", ["06:30"], SEG_SAB, 4200, None, None),
    ("belem", "camara", "marajo_express", ["08:00"], [7], 4500, None, "Só aos domingos"),
    ("camara", "belem", "marajo_express", ["10:00", "16:00"], SEG_SAB, 4500, None, None),
    ("camara", "belem", "soure_rapida", ["15:30"], TODOS_OS_DIAS, 4200, None, None),
    ("icoaraci", "camara", "ferry_marajo", ["06:00", "12:00", "16:00"], TODOS_OS_DIAS, 2200, None,
     "Leva veículos; preço de passageiro a pé"),
    ("camara", "icoaraci", "ferry_marajo", ["06:30", "11:00", "16:30"], TODOS_OS_DIAS, 2200, None, None),
    ("icoaraci", "cotijuba", "cotijuba", ["08:00", "10:00", "12:00", "15:00", "17:00"], TODOS_OS_DIAS, 600, None, None),
    ("cotijuba", "icoaraci", "cotijuba", ["07:00", "09:00", "11:00", "14:00", "16:00", "18:00"], TODOS_OS_DIAS, 600, None, None),
    ("belem", "arapari", "arapari", ["07:00", "09:00", "12:00", "15:00", "17:30"], SEG_SEX, 1800, None, None),
    ("belem", "arapari", "arapari", ["08:00", "14:00"], SAB_DOM, 1800, None, None),
    ("arapari", "belem", "arapari", ["06:00", "08:00", "11:00", "14:00", "18:30"], SEG_SEX, 1800, None, None),
    ("arapari", "belem", "arapari", ["09:00", "16:00"], SAB_DOM, 1800, None, None),
    ("ceasa", "careiro", "balsa_careiro", [f"{h:02d}:00" for h in range(6, 19)], TODOS_OS_DIAS, 500, None,
     "Pedestre; veículos pagam à parte"),
    ("careiro", "ceasa", "balsa_careiro", [f"{h:02d}:30" for h in range(6, 19)], TODOS_OS_DIAS, 500, None, None),
    ("manaus", "parintins", "estrela_parintins", ["18:00"], [2, 5], 18000, None, "Rede; camarote sob consulta"),
    ("manaus", "parintins", "expresso_amazonas", ["06:00"], [1, 3, 5], 32000, 600, None),
    # Saída de domingo à noite: pertence ao domingo, chega na segunda.
    ("parintins", "manaus", "estrela_parintins", ["20:00"], [4, 7], 18000, None, "Rede; camarote sob consulta"),
    ("parintins", "manaus", "expresso_amazonas", ["06:00"], [2, 4, 6], 32000, 660, None),
    ("manaus", "itacoatiara", "expresso_itacoatiara", ["06:00", "14:00"], SEG_SAB, 9000, None, None),
    ("itacoatiara", "manaus", "expresso_itacoatiara", ["07:00", "15:00"], SEG_SAB, 9000, None, None),
]

# Identificadores de aparelho fixos, para o app conseguir simular "outro passageiro".
DISPOSITIVO_AUTOR = "11111111-1111-4111-8111-111111111111"
DISPOSITIVO_CONFIRMOU_1 = "22222222-2222-4222-8222-222222222222"
DISPOSITIVO_CONFIRMOU_2 = "33333333-3333-4333-8333-333333333333"


def _hora(hhmm: str) -> time:
    h, m = hhmm.split(":")
    return time(int(h), int(m))


def _mares_belem(deslocamento_min: int) -> list[dict]:
    # Belém tem maré semidiurna com cerca de 3 m de amplitude; Camará é parecido.
    base = [("baixa", 7 * 60 + 42, 0.3), ("alta", 13 * 60 + 58, 3.4), ("baixa", 20 * 60 + 5, 0.5)]
    return [
        {
            "tipo": tipo,
            "hora": f"{(m + deslocamento_min) // 60 % 24:02d}:{(m + deslocamento_min) % 60:02d}",
            "altura_m": altura,
        }
        for tipo, m, altura in base
    ]


def _condicoes(terminais: dict[str, Terminal]) -> list[CondicaoDia]:
    """Condição de hoje e de amanhã para cada terminal, no fuso de cada um."""
    agora = consultas.agora()  # o relógio da API, que os testes fixam
    # (classificação, chuva mm, probabilidade %, vento, rajada, resumo); hoje e amanhã
    perfis = {
        "belem": [
            (ClassificacaoCondicao.ATENCAO, "12.5", 70, "18.0", "32.0", "Chuva moderada à tarde e maré alta perto das 14h."),
            (ClassificacaoCondicao.TRANQUILA, "2.0", 30, "10.0", "18.0", "Tempo firme pela manhã."),
        ],
        "icoaraci": [
            (ClassificacaoCondicao.ATENCAO, "10.0", 65, "20.0", "35.0", "Vento moderado na baía do Guajará."),
            (ClassificacaoCondicao.TRANQUILA, "1.5", 25, "12.0", "20.0", "Sem alertas."),
        ],
        "camara": [
            (ClassificacaoCondicao.AGITADA, "28.0", 90, "30.0", "52.0", "Temporal previsto na baía do Marajó à tarde."),
            (ClassificacaoCondicao.ATENCAO, "8.0", 60, "22.0", "38.0", "Rajadas no início da tarde."),
        ],
        "cotijuba": [
            (ClassificacaoCondicao.TRANQUILA, "3.0", 40, "12.0", "20.0", "Sem alertas."),
            (ClassificacaoCondicao.TRANQUILA, "0.5", 15, "9.0", "15.0", "Sem alertas."),
        ],
        # arapari fica sem condição: testa CondicaoRota com só uma ponta.
        "manaus": [
            (ClassificacaoCondicao.TRANQUILA, "4.0", 45, "8.0", "15.0", "Calor e pancadas isoladas no fim da tarde."),
            (ClassificacaoCondicao.ATENCAO, "15.0", 75, "14.0", "30.0", "Chuva forte à tarde."),
        ],
        "ceasa": [
            (ClassificacaoCondicao.TRANQUILA, "4.0", 45, "9.0", "16.0", "Encontro das águas calmo."),
            (ClassificacaoCondicao.ATENCAO, "15.0", 75, "16.0", "32.0", "Chuva forte à tarde."),
        ],
        "parintins": [
            (ClassificacaoCondicao.ATENCAO, "18.0", 80, "15.0", "28.0", "Chuva forte à noite."),
            (ClassificacaoCondicao.TRANQUILA, "2.0", 20, "8.0", "14.0", "Sem alertas."),
        ],
    }
    # chave: (atraso da maré em minutos, estação de referência; ver docs/F0-fontes-de-dados.md)
    com_mare = {
        "belem": (0, "Porto de Belém"),
        "icoaraci": (-10, "Porto de Belém"),
        "camara": (-45, "Ilha do Mosqueiro"),
        "cotijuba": (-15, "Porto de Belém"),
    }
    condicoes = []
    for chave, dias in perfis.items():
        terminal = terminais[chave]
        hoje = agora.astimezone(ZoneInfo(terminal.fuso_horario)).date()
        for offset, (classif, chuva, prob, vento, rajada, resumo) in enumerate(dias):
            if chave in com_mare:
                # A maré atrasa cerca de 50 min por dia.
                atraso, estacao = com_mare[chave]
                mares = _mares_belem(atraso + 50 * offset)
                mare_max = Decimal(str(max(m["altura_m"] for m in mares)))
                mare_min = Decimal(str(min(m["altura_m"] for m in mares)))
            else:
                mares, mare_max, mare_min, estacao = [], None, None, None  # rio, sem maré
            condicoes.append(
                CondicaoDia(
                    terminal=terminal,
                    data=hoje + timedelta(days=offset),
                    classificacao=classif,
                    chuva_mm=Decimal(chuva),
                    probabilidade_chuva_pct=prob,
                    vento_kmh=Decimal(vento),
                    rajada_kmh=Decimal(rajada),
                    mare_max_m=mare_max,
                    mare_min_m=mare_min,
                    mares=mares,
                    mare_estacao=estacao,
                    resumo=resumo,
                )
            )
    return condicoes


def popular(session: Session) -> None:
    terminais = {
        chave: Terminal(
            nome=nome, cidade=cidade, uf=uf, latitude=Decimal(lat), longitude=Decimal(lon),
            fuso_horario=fuso, endereco=endereco,
        )
        for chave, (nome, cidade, uf, lat, lon, fuso, endereco) in TERMINAIS.items()
    }
    embarcacoes = {
        chave: Embarcacao(nome=nome, tipo=tipo, operador=operador, capacidade_passageiros=cap)
        for chave, (nome, tipo, operador, cap) in EMBARCACOES.items()
    }
    # Grava em etapas para os ids seguirem a ordem acima (Belém = 1 ... Itacoatiara = 10).
    # As rotas só são criadas depois: elas entrariam na sessão em cascata pelos terminais.
    for grupo in (terminais, embarcacoes):
        session.add_all(grupo.values())
        session.flush()
    rotas = {
        (o, d): Rota(origem=terminais[o], destino=terminais[d], duracao_estimada_min=dur)
        for o, d, dur in ROTAS
    }
    session.add_all(rotas.values())
    session.flush()

    for o, d, emb, horas, dias, preco, duracao, obs in HORARIOS:
        for hhmm in horas:
            session.add(
                Horario(
                    rota=rotas[(o, d)],
                    embarcacao=embarcacoes[emb],
                    hora_saida=_hora(hhmm),
                    dias_semana=normalizar_dias(dias),
                    duracao_estimada_min=duracao,
                    preco_centavos=preco,
                    observacao=obs,
                    fonte=FonteHorario.OFICIAL,
                )
            )

    # Contribuição já confirmada, que virou horário: o app mostra "informado por passageiros".
    confirmada = Contribuicao(
        terminal=terminais["icoaraci"],
        dispositivo_id=DISPOSITIVO_AUTOR,
        metodo_extracao=MetodoExtracao.APARELHO,
        texto_ocr="COTIJUBA  19:00  SEXTA  R$ 7,00",
        status=StatusContribuicao.CONFIRMADA,
        revisada_em=datetime.now(UTC),
        itens=[
            ContribuicaoItem(
                destino_texto="COTIJUBA", destino=terminais["cotijuba"], hora_saida=time(19, 0),
                dias_semana=[5], preco_centavos=700,
            )
        ],
        confirmacoes=[
            Confirmacao(dispositivo_id=DISPOSITIVO_CONFIRMOU_1),
            Confirmacao(dispositivo_id=DISPOSITIVO_CONFIRMOU_2),
        ],
    )
    session.add(
        Horario(
            rota=rotas[("icoaraci", "cotijuba")],
            hora_saida=time(19, 0),
            dias_semana=[5],
            preco_centavos=700,
            fonte=FonteHorario.CONTRIBUICAO,
            contribuicao=confirmada,
        )
    )

    # Contribuição pendente com 1 confirmação: falta 1 para virar horário.
    session.add(
        Contribuicao(
            terminal=terminais["belem"],
            dispositivo_id=DISPOSITIVO_AUTOR,
            metodo_extracao=MetodoExtracao.APARELHO,
            texto_ocr="CAMARÁ  11:00  SÁBADO  LANCHA MARAJÓ EXPRESS  R$ 45,00\nARAPARI 19:00 SEG A SEX",
            itens=[
                ContribuicaoItem(
                    destino_texto="CAMARÁ", destino=terminais["camara"], hora_saida=time(11, 0),
                    dias_semana=[6], embarcacao_texto="LANCHA MARAJÓ EXPRESS", preco_centavos=4500,
                ),
                ContribuicaoItem(
                    destino_texto="ARAPARI", destino=terminais["arapari"], hora_saida=time(19, 0),
                    dias_semana=SEG_SEX,
                ),
            ],
            confirmacoes=[Confirmacao(dispositivo_id=DISPOSITIVO_CONFIRMOU_1)],
        )
    )

    # Contribuição pendente sem confirmações, com destino que o backend não reconheceu.
    session.add(
        Contribuicao(
            terminal=terminais["manaus"],
            dispositivo_id=DISPOSITIVO_CONFIRMOU_2,
            metodo_extracao=MetodoExtracao.MANUAL,
            itens=[
                ContribuicaoItem(
                    destino_texto="MAUÉS", hora_saida=time(17, 0), dias_semana=[3, 6],
                    embarcacao_texto="N/M Comandante Silva",
                ),
            ],
        )
    )

    session.add_all(_condicoes(terminais))


def recalcular_condicoes(session: Session) -> int:
    """Troca as condições do seed pelas de hoje e amanhã, sem mexer no resto."""
    terminais = {}
    for chave, (nome, cidade, *_resto) in TERMINAIS.items():
        terminal = session.scalar(select(Terminal).filter_by(nome=nome, cidade=cidade))
        if terminal is None:
            raise SystemExit(f"Terminal {nome!r} não existe; rode primeiro: python -m app.seed")
        terminais[chave] = terminal
    session.execute(delete(CondicaoDia).where(CondicaoDia.terminal_id.in_(t.id for t in terminais.values())))
    condicoes = _condicoes(terminais)
    session.add_all(condicoes)
    return len(condicoes)


def apagar_tudo(session: Session) -> None:
    tabelas = ", ".join(t.name for t in Base.metadata.sorted_tables)
    session.execute(text(f"TRUNCATE {tabelas} RESTART IDENTITY CASCADE"))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    modo = parser.add_mutually_exclusive_group()
    modo.add_argument("--reset", action="store_true", help="apaga todos os dados antes de gravar")
    modo.add_argument(
        "--condicoes", action="store_true", help="só recalcula as condições para hoje e amanhã"
    )
    args = parser.parse_args()

    if args.condicoes:
        with SessionLocal.begin() as session:
            n = recalcular_condicoes(session)
        print(f"Condições recalculadas: {n} (hoje e amanhã).")
        return

    with SessionLocal.begin() as session:
        if args.reset:
            apagar_tudo(session)
        elif session.scalar(select(func.count()).select_from(Terminal)):
            print("O banco já tem dados; nada foi gravado. Use --reset para recriar.")
            return
        popular(session)

    with SessionLocal() as session:
        contagem = {
            m.__tablename__: session.scalar(select(func.count()).select_from(m))
            for m in (Terminal, Embarcacao, Rota, Horario, Contribuicao, CondicaoDia)
        }
    print("Dados de exemplo gravados:", ", ".join(f"{n} {t}" for t, n in contagem.items()))


if __name__ == "__main__":
    main()
