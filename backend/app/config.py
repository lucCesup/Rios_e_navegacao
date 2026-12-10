from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    database_url: str = "postgresql+psycopg://rios@localhost:5433/rios"
    test_database_url: str = "postgresql+psycopg://rios@localhost:5433/rios_test"
    # Job de condições (app.condicoes.job). Vazios = padrões do código e tábua fictícia.
    condicoes_limites_arquivo: str | None = None
    condicoes_mares_arquivo: str | None = None
    # POST /v1/extracoes: "regras" (sem IA, padrão). Um LLM entra como outro provedor.
    extracao_provedor: str = "regras"


settings = Settings()
