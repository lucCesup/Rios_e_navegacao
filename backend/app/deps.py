"""Dependências comuns dos endpoints."""

from typing import Annotated
from uuid import UUID

from fastapi import Depends, Header
from sqlalchemy.orm import Session

from app.db import get_session
from app.erros import requisicao_invalida

SessaoDep = Annotated[Session, Depends(get_session)]

_CABECALHO = Header(
    alias="X-Dispositivo-Id",
    description="UUID anônimo gerado pelo app na primeira execução.",
)


def _validar_uuid(valor: str) -> str:
    try:
        return str(UUID(valor))
    except ValueError:
        raise requisicao_invalida("X-Dispositivo-Id precisa ser um UUID válido.") from None


def dispositivo_obrigatorio(
    x_dispositivo_id: Annotated[str | None, _CABECALHO] = None,
) -> str:
    if x_dispositivo_id is None:
        raise requisicao_invalida("Cabeçalho X-Dispositivo-Id é obrigatório.")
    return _validar_uuid(x_dispositivo_id)


def dispositivo_opcional(
    x_dispositivo_id: Annotated[str | None, _CABECALHO] = None,
) -> str | None:
    return None if x_dispositivo_id is None else _validar_uuid(x_dispositivo_id)


DispositivoDep = Annotated[str, Depends(dispositivo_obrigatorio)]
DispositivoOpcionalDep = Annotated[str | None, Depends(dispositivo_opcional)]
