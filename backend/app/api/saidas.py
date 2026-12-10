from datetime import date, time
from typing import Annotated

from fastapi import APIRouter, Query

from app import consultas, models, schemas
from app.deps import SessaoDep
from app.erros import nao_encontrado

router = APIRouter(prefix="/saidas", tags=["saídas"])


@router.get("")
def buscar_saidas(
    session: SessaoDep,
    origem_id: int,
    destino_id: int | None = None,
    data: Annotated[date | None, Query(description="Padrão: hoje no fuso da origem")] = None,
    a_partir_de: Annotated[time | None, Query(description="HH:MM; só saídas a partir desta hora")] = None,
) -> list[schemas.Saida]:
    origem = session.get(models.Terminal, origem_id)
    if origem is None:
        raise nao_encontrado(f"Terminal de origem {origem_id} não existe.")
    destino = None
    if destino_id is not None:
        destino = session.get(models.Terminal, destino_id)
        if destino is None:
            raise nao_encontrado(f"Terminal de destino {destino_id} não existe.")
    return consultas.saidas(
        session, origem, destino, data or consultas.hoje_em(origem), a_partir_de
    )
