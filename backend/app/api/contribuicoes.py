from fastapi import APIRouter, status

from app import contribuicoes, schemas
from app.deps import DispositivoDep, DispositivoOpcionalDep, SessaoDep
from app.models import StatusContribuicao

router = APIRouter(prefix="/contribuicoes", tags=["contribuições"])


@router.post("", status_code=status.HTTP_201_CREATED)
def enviar_contribuicao(
    session: SessaoDep, dispositivo: DispositivoDep, entrada: schemas.ContribuicaoEntrada
) -> schemas.Contribuicao:
    contribuicao = contribuicoes.criar(session, entrada, dispositivo)
    session.commit()
    return contribuicoes.para_api(contribuicao, dispositivo)


@router.get("")
def listar_contribuicoes(
    session: SessaoDep,
    dispositivo: DispositivoOpcionalDep,
    terminal_id: int | None = None,
    status: StatusContribuicao = StatusContribuicao.PENDENTE,
) -> list[schemas.Contribuicao]:
    return [
        contribuicoes.para_api(c, dispositivo)
        for c in contribuicoes.listar(session, terminal_id, status)
    ]


@router.get("/{contribuicao_id}")
def obter_contribuicao(
    session: SessaoDep, dispositivo: DispositivoOpcionalDep, contribuicao_id: int
) -> schemas.Contribuicao:
    return contribuicoes.para_api(contribuicoes.obter(session, contribuicao_id), dispositivo)


@router.post("/{contribuicao_id}/confirmacoes", status_code=status.HTTP_201_CREATED)
def confirmar_contribuicao(
    session: SessaoDep, dispositivo: DispositivoDep, contribuicao_id: int
) -> schemas.Contribuicao:
    contribuicao = contribuicoes.confirmar(session, contribuicao_id, dispositivo)
    session.commit()
    return contribuicoes.para_api(contribuicao, dispositivo)
