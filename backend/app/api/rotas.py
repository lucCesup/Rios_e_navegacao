from datetime import date
from typing import Annotated

from fastapi import APIRouter, Query
from sqlalchemy import select
from sqlalchemy.orm import aliased, joinedload

from app import models, schemas
from app.consultas import condicao_da_rota, hoje_em, horarios_da_rota, sem_acento
from app.deps import SessaoDep
from app.erros import nao_encontrado

router = APIRouter(prefix="/rotas", tags=["rotas"])


@router.get("")
def listar_rotas(
    session: SessaoDep,
    origem_id: int | None = None,
    destino_id: int | None = None,
) -> list[schemas.Rota]:
    origem, destino = aliased(models.Terminal), aliased(models.Terminal)
    consulta = (
        select(models.Rota)
        .join(origem, models.Rota.origem)
        .join(destino, models.Rota.destino)
        .options(joinedload(models.Rota.origem), joinedload(models.Rota.destino))
        .where(models.Rota.ativa)
    )
    if origem_id is not None:
        consulta = consulta.where(models.Rota.origem_id == origem_id)
    if destino_id is not None:
        consulta = consulta.where(models.Rota.destino_id == destino_id)
    rotas = session.scalars(consulta).all()
    return sorted(
        rotas,
        key=lambda r: (
            sem_acento(r.origem.cidade),
            sem_acento(r.origem.nome),
            sem_acento(r.destino.nome),
        ),
    )


@router.get("/{rota_id}")
def obter_rota(
    session: SessaoDep,
    rota_id: int,
    data: Annotated[date | None, Query(description="Data da condição; padrão: hoje no fuso da origem")] = None,
) -> schemas.RotaDetalhe:
    rota = session.scalar(
        select(models.Rota)
        .options(joinedload(models.Rota.origem), joinedload(models.Rota.destino))
        .where(models.Rota.id == rota_id)
    )
    if rota is None:
        raise nao_encontrado(f"Rota {rota_id} não existe.")
    return schemas.RotaDetalhe(
        rota=schemas.Rota.model_validate(rota),
        horarios=horarios_da_rota(session, rota),
        condicao=condicao_da_rota(session, rota, data or hoje_em(rota.origem)),
    )
