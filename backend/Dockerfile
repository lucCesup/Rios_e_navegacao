# Imagem única do backend: a API (padrão), o job de condições e as migrations
# usam a mesma imagem, mudando só o comando. Ver docs/deploy.md.
#
#   docker build -t rios-backend .
#   docker run --rm -p 8000:8000 -e DATABASE_URL=... rios-backend
#   docker run --rm -e DATABASE_URL=... rios-backend alembic upgrade head
#   docker run --rm -e DATABASE_URL=... -e CONDICOES_MARES_ARQUIVO=... rios-backend python -m app.condicoes.job

FROM python:3.14-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app

# Só as dependências, primeiro, para o cache do Docker não refazer o pip a cada mudança de
# código. O pacote em si não é instalado: o código roda de /app (uvicorn, alembic e
# "python -m" procuram no diretório atual), e dados/ fica ao lado dele.
COPY pyproject.toml ./
RUN mkdir app && touch app/__init__.py \
    && pip install . && pip uninstall -y rios-backend \
    && rm -rf app build *.egg-info

COPY app ./app
COPY migrations ./migrations
COPY alembic.ini ./
COPY dados ./dados
RUN useradd --system --uid 10001 rios
USER rios

ENV PORT=8000 \
    WEB_CONCURRENCY=2
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import os, urllib.request; urllib.request.urlopen(f'http://127.0.0.1:{os.environ[\"PORT\"]}/health', timeout=4)"

# --proxy-headers: atrás do balanceador da AWS, o IP e o esquema vêm nos cabeçalhos X-Forwarded-*.
CMD ["sh", "-c", "exec uvicorn app.main:app --host 0.0.0.0 --port \"$PORT\" --workers \"$WEB_CONCURRENCY\" --proxy-headers --forwarded-allow-ips='*'"]
