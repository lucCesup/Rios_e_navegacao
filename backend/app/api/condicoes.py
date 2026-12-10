from datetime import date
from typing import Annotated

from fastapi import APIRouter, Query
from sqlalchemy import select

from app import models, schemas
from app.consultas import condicao, hoje_em, ordenar_terminais
from app.deps import SessaoDep
from app.erros import nao_encontrado

router = APIRouter(prefix="/condicoes", tags=["condições"])


@router.get("")
def listar_condicoes(
    session: SessaoDep,
    terminal_id: int | None = None,
    data: Annotated[date | None, Query(description="Padrão: hoje no fuso de cada terminal")] = None,
) -> list[schemas.Condicao]:
    if terminal_id is not None:
        terminal = session.get(models.Terminal, terminal_id)
        if terminal is None:
            raise nao_encontrado(f"Terminal {terminal_id} não existe.")
        terminais = [terminal]
    else:
        terminais = ordenar_terminais(session.scalars(select(models.Terminal)))
    resultado = []
    for t in terminais:
        c = condicao(session, t.id, data or hoje_em(t))
        if c is not None:
            resultado.append(c)
    return resultado
