from typing import Annotated

from fastapi import APIRouter, Query
from sqlalchemy import select

from app import models, schemas
from app.consultas import ordenar_terminais, sem_acento
from app.deps import SessaoDep
from app.erros import nao_encontrado

router = APIRouter(prefix="/terminais", tags=["terminais"])


def buscar_terminal(session: SessaoDep, terminal_id: int) -> models.Terminal:
    terminal = session.get(models.Terminal, terminal_id)
    if terminal is None:
        raise nao_encontrado(f"Terminal {terminal_id} não existe.")
    return terminal


@router.get("")
def listar_terminais(
    session: SessaoDep,
    q: Annotated[str | None, Query(description="Parte do nome ou da cidade, sem diferenciar acento")] = None,
    cidade: Annotated[str | None, Query(description="Cidade exata")] = None,
) -> list[schemas.Terminal]:
    consulta = select(models.Terminal)
    if cidade is not None:
        consulta = consulta.where(models.Terminal.cidade == cidade)
    terminais = session.scalars(consulta).all()
    if q:
        # Poucos terminais: filtrar em Python evita depender da extensão unaccent.
        termo = sem_acento(q.strip())
        terminais = [t for t in terminais if termo in sem_acento(f"{t.nome} {t.cidade}")]
    return ordenar_terminais(terminais)


@router.get("/{terminal_id}")
def obter_terminal(session: SessaoDep, terminal_id: int) -> schemas.Terminal:
    return buscar_terminal(session, terminal_id)


@router.get("/{terminal_id}/destinos")
def listar_destinos(session: SessaoDep, terminal_id: int) -> list[schemas.TerminalResumo]:
    buscar_terminal(session, terminal_id)
    destinos = session.scalars(
        select(models.Terminal)
        .join(models.Rota, models.Rota.destino_id == models.Terminal.id)
        .where(models.Rota.origem_id == terminal_id, models.Rota.ativa)
    ).all()
    return ordenar_terminais(destinos)
