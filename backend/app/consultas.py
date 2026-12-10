"""Consultas de horários, saídas e condições usadas pelos endpoints /v1."""

import unicodedata
from collections.abc import Iterable, Sequence
from datetime import UTC, date, datetime, time, timedelta
from zoneinfo import ZoneInfo

from sqlalchemy import any_, func, select
from sqlalchemy.orm import Session, joinedload

from app import models, schemas

# Da melhor para a pior; a condição de uma rota é a pior entre as duas pontas.
GRAVIDADE = [
    models.ClassificacaoCondicao.TRANQUILA,
    models.ClassificacaoCondicao.ATENCAO,
    models.ClassificacaoCondicao.AGITADA,
]


def sem_acento(texto: str) -> str:
    """'Camará' -> 'camara', para busca e ordenação sem diferenciar acento nem caixa."""
    decomposto = unicodedata.normalize("NFKD", texto)
    return "".join(c for c in decomposto if not unicodedata.combining(c)).casefold()


def ordenar_terminais(terminais: Iterable[models.Terminal]) -> list[models.Terminal]:
    return sorted(terminais, key=lambda t: (sem_acento(t.cidade), sem_acento(t.nome)))


def agora() -> datetime:
    """Relógio da API; os testes trocam esta função para fixar a hora."""
    return datetime.now(UTC)


def hoje_em(terminal: models.Terminal) -> date:
    return agora().astimezone(ZoneInfo(terminal.fuso_horario)).date()


def duracao_efetiva(horario: models.Horario) -> int | None:
    return horario.duracao_estimada_min or horario.rota.duracao_estimada_min


def _confirmacoes_por_contribuicao(
    session: Session, horarios: Sequence[models.Horario]
) -> dict[int, int]:
    ids = {h.contribuicao_id for h in horarios if h.contribuicao_id is not None}
    if not ids:
        return {}
    linhas = session.execute(
        select(models.Confirmacao.contribuicao_id, func.count())
        .where(models.Confirmacao.contribuicao_id.in_(ids))
        .group_by(models.Confirmacao.contribuicao_id)
    )
    return dict(linhas.all())


def _confirmacoes(horario: models.Horario, contagem: dict[int, int]) -> int | None:
    if horario.fonte is models.FonteHorario.OFICIAL:
        return None
    return contagem.get(horario.contribuicao_id, 0)


def horarios_da_rota(session: Session, rota: models.Rota) -> list[schemas.Horario]:
    horarios = session.scalars(
        select(models.Horario)
        .options(joinedload(models.Horario.embarcacao))
        .where(models.Horario.rota_id == rota.id, models.Horario.ativo)
        .order_by(models.Horario.hora_saida, models.Horario.id)
    ).all()
    contagem = _confirmacoes_por_contribuicao(session, horarios)
    return [
        schemas.Horario(
            id=h.id,
            hora_saida=h.hora_saida,
            dias_semana=h.dias_semana,
            duracao_estimada_min=duracao_efetiva(h),
            embarcacao=h.embarcacao,
            preco_centavos=h.preco_centavos,
            observacao=h.observacao,
            fonte=h.fonte,
            confirmacoes=_confirmacoes(h, contagem),
            atualizado_em=h.atualizado_em,
        )
        for h in horarios
    ]


def saidas(
    session: Session,
    origem: models.Terminal,
    destino: models.Terminal | None,
    data: date,
    a_partir_de: time | None,
) -> list[schemas.Saida]:
    """Horários ativos que acontecem em `data` (no fuso da origem), ordenados pela partida."""
    consulta = (
        select(models.Horario)
        .join(models.Horario.rota)
        .options(
            joinedload(models.Horario.embarcacao),
            joinedload(models.Horario.rota).joinedload(models.Rota.origem),
            joinedload(models.Horario.rota).joinedload(models.Rota.destino),
        )
        .where(
            models.Rota.origem_id == origem.id,
            models.Rota.ativa,
            models.Horario.ativo,
            any_(models.Horario.dias_semana) == data.isoweekday(),
        )
    )
    if destino is not None:
        consulta = consulta.where(models.Rota.destino_id == destino.id)
    if a_partir_de is not None:
        consulta = consulta.where(models.Horario.hora_saida >= a_partir_de)
    horarios = session.scalars(consulta).all()
    contagem = _confirmacoes_por_contribuicao(session, horarios)

    fuso_origem = ZoneInfo(origem.fuso_horario)
    resultado = []
    for h in horarios:
        partida = datetime.combine(data, h.hora_saida, tzinfo=fuso_origem)
        duracao = duracao_efetiva(h)
        chegada = (
            (partida + timedelta(minutes=duracao)).astimezone(
                ZoneInfo(h.rota.destino.fuso_horario)
            )
            if duracao
            else None
        )
        resultado.append(
            schemas.Saida(
                horario_id=h.id,
                rota=schemas.Rota.model_validate(h.rota),
                data=data,
                hora_saida=h.hora_saida,
                partida_em=partida,
                chegada_estimada_em=chegada,
                duracao_estimada_min=duracao,
                embarcacao=schemas.Embarcacao.model_validate(h.embarcacao) if h.embarcacao else None,
                preco_centavos=h.preco_centavos,
                observacao=h.observacao,
                fonte=h.fonte,
                confirmacoes=_confirmacoes(h, contagem),
                atualizado_em=h.atualizado_em,
            )
        )
    resultado.sort(
        key=lambda s: (
            s.partida_em,
            sem_acento(s.rota.destino.nome),
            sem_acento(s.embarcacao.nome) if s.embarcacao else "",
        )
    )
    return resultado


def condicao(session: Session, terminal_id: int, data: date) -> models.CondicaoDia | None:
    return session.scalar(select(models.CondicaoDia).filter_by(terminal_id=terminal_id, data=data))


def condicao_da_rota(session: Session, rota: models.Rota, data: date) -> schemas.CondicaoRota:
    origem = condicao(session, rota.origem_id, data)
    destino = condicao(session, rota.destino_id, data)
    calculadas = [c.classificacao for c in (origem, destino) if c is not None]
    return schemas.CondicaoRota(
        classificacao=max(calculadas, key=GRAVIDADE.index) if calculadas else None,
        origem=schemas.Condicao.model_validate(origem) if origem else None,
        destino=schemas.Condicao.model_validate(destino) if destino else None,
    )
