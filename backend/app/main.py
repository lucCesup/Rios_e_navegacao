"""API do App Rios e Navegação.

    uvicorn app.main:app --reload
"""

from fastapi import FastAPI
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from app import erros
from app.api import router as v1
from app.deps import SessaoDep

app = FastAPI(
    title="App Rios e Navegação",
    version="0.3.0",
    description="Horários de barcos e lanchas da Amazônia. Contrato: docs/api-contract.md.",
)
erros.registrar(app)
app.include_router(v1)


@app.get("/health", tags=["infra"])
def health(session: SessaoDep) -> dict[str, str]:
    try:
        session.execute(text("SELECT 1"))
    except SQLAlchemyError as exc:
        raise erros.indisponivel("Banco de dados indisponível.") from exc
    return {"status": "ok"}
