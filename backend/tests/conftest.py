from collections.abc import Iterator
from pathlib import Path

import pytest
from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, select, text
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app import models
from app.config import settings
from app.db import get_session
from app.main import app
from app.seed import apagar_tudo, popular

BACKEND = Path(__file__).resolve().parent.parent


def alembic_config(url: str) -> Config:
    cfg = Config(BACKEND / "alembic.ini")
    cfg.set_main_option("sqlalchemy.url", url)
    cfg.attributes["configure_logger"] = False
    return cfg


def reset_schema(engine: Engine) -> None:
    with engine.begin() as conn:
        conn.execute(text("DROP SCHEMA public CASCADE"))
        conn.execute(text("CREATE SCHEMA public"))


@pytest.fixture(scope="session")
def engine() -> Iterator[Engine]:
    """Banco de testes recriado pelas migrations, como em produção."""
    engine = create_engine(settings.test_database_url)
    reset_schema(engine)
    command.upgrade(alembic_config(settings.test_database_url), "head")
    yield engine
    engine.dispose()


@pytest.fixture
def session(engine: Engine) -> Iterator[Session]:
    """Sessão dentro de uma transação desfeita no fim de cada teste."""
    with engine.connect() as conn:
        trans = conn.begin()
        with Session(bind=conn, join_transaction_mode="create_savepoint") as s:
            yield s
        trans.rollback()


@pytest.fixture
def client(session: Session) -> Iterator[TestClient]:
    """Cliente HTTP da API usando a sessão de teste (tudo é desfeito no fim)."""
    app.dependency_overrides[get_session] = lambda: session
    with TestClient(app, raise_server_exceptions=False) as c:
        yield c
    app.dependency_overrides.clear()


@pytest.fixture
def seed(session: Session) -> Session:
    """Sessão de teste com os dados de exemplo de app.seed."""
    apagar_tudo(session)
    popular(session)
    session.flush()
    return session


@pytest.fixture
def t(seed: Session) -> dict[str, int]:
    """Id de cada terminal do seed pelo nome: t["Porto de Camará"]."""
    return {nome: id_ for id_, nome in seed.execute(select(models.Terminal.id, models.Terminal.nome))}
