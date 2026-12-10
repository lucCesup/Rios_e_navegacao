"""Endpoints da versão 1 (prefixo /v1). Cada recurso ganha seu módulo aqui."""

from fastapi import APIRouter

from app.api import condicoes, contribuicoes, extracoes, rotas, saidas, terminais

router = APIRouter(prefix="/v1")
for modulo in (terminais, rotas, saidas, condicoes, contribuicoes, extracoes):
    router.include_router(modulo.router)
