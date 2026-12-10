"""Envelope único de erro da API (ver docs/api-contract.md, seção Erros).

    {"erro": {"codigo": "nao_encontrado", "mensagem": "...", "detalhes": null}}

`mensagem` é técnica, para log; o app escolhe o texto da tela pelo `codigo`.
"""

import logging
from typing import Any

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

log = logging.getLogger(__name__)

CODIGO_POR_STATUS = {
    400: "requisicao_invalida",
    404: "nao_encontrado",
    409: "conflito",
    422: "validacao",
    503: "indisponivel",
    500: "erro_interno",
}


class ErroApi(Exception):
    def __init__(
        self, status: int, codigo: str, mensagem: str, detalhes: list[dict] | None = None
    ) -> None:
        super().__init__(mensagem)
        self.status = status
        self.codigo = codigo
        self.mensagem = mensagem
        self.detalhes = detalhes


def requisicao_invalida(mensagem: str) -> ErroApi:
    return ErroApi(400, "requisicao_invalida", mensagem)


def nao_encontrado(mensagem: str) -> ErroApi:
    return ErroApi(404, "nao_encontrado", mensagem)


def conflito(mensagem: str) -> ErroApi:
    return ErroApi(409, "conflito", mensagem)


def indisponivel(mensagem: str) -> ErroApi:
    return ErroApi(503, "indisponivel", mensagem)


def resposta_erro(
    status: int, codigo: str, mensagem: str, detalhes: list[dict] | None = None
) -> JSONResponse:
    return JSONResponse(
        status_code=status,
        content={"erro": {"codigo": codigo, "mensagem": mensagem, "detalhes": detalhes}},
    )


def nome_do_campo(loc: tuple[Any, ...]) -> str:
    """("body", "itens", 0, "hora_saida") -> "itens[0].hora_saida".

    O índice dentro de uma lista de valores sai do nome, para o app marcar o campo inteiro:
    ("body", "itens", 1, "dias_semana", 0) -> "itens[1].dias_semana".
    """
    if loc and loc[0] in ("body", "query", "path", "header"):
        loc = loc[1:]
    while loc and isinstance(loc[-1], int):
        loc = loc[:-1]
    campo = ""
    for parte in loc:
        if isinstance(parte, int):
            campo += f"[{parte}]"
        else:
            campo += f".{parte}" if campo else str(parte)
    return campo


def registrar(app: FastAPI) -> None:
    @app.exception_handler(ErroApi)
    async def _erro_api(_request: Request, exc: ErroApi) -> JSONResponse:
        return resposta_erro(exc.status, exc.codigo, exc.mensagem, exc.detalhes)

    @app.exception_handler(RequestValidationError)
    async def _validacao(_request: Request, exc: RequestValidationError) -> JSONResponse:
        detalhes = [
            {"campo": nome_do_campo(tuple(e["loc"])), "mensagem": e["msg"]} for e in exc.errors()
        ]
        return resposta_erro(422, "validacao", "Requisição com campos inválidos.", detalhes)

    @app.exception_handler(StarletteHTTPException)
    async def _http(_request: Request, exc: StarletteHTTPException) -> JSONResponse:
        codigo = CODIGO_POR_STATUS.get(
            exc.status_code, "requisicao_invalida" if exc.status_code < 500 else "erro_interno"
        )
        return resposta_erro(exc.status_code, codigo, str(exc.detail))

    @app.exception_handler(Exception)
    async def _inesperado(_request: Request, exc: Exception) -> JSONResponse:
        log.exception("Erro inesperado", exc_info=exc)
        return resposta_erro(500, "erro_interno", "Erro inesperado no servidor.")
