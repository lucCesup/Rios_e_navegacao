"""Carga de dados reais da região de Belém (dados/belem-real.json), com fonte em cada horário.

    python -m app.carga_real           # grava se o banco estiver vazio
    python -m app.carga_real --reset   # apaga tudo (inclusive o seed fictício) e grava de novo

Rotas sem horário no arquivo ficam vazias até haver fonte. As condições vêm de `app.condicoes.job`.
"""

import argparse
import json
from datetime import time
from decimal import Decimal
from pathlib import Path

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.db import SessionLocal
from app.models import Embarcacao, FonteHorario, Horario, Rota, Terminal, TipoEmbarcacao, normalizar_dias
from app.seed import apagar_tudo

ARQUIVO = Path(__file__).resolve().parent.parent / "dados" / "belem-real.json"


def _hora(hhmm: str) -> time:
    h, m = hhmm.split(":")
    return time(int(h), int(m))


def popular(session: Session, arquivo: Path = ARQUIVO) -> dict[str, int]:
    dados = json.loads(arquivo.read_text(encoding="utf-8"))
    terminais = {
        t["chave"]: Terminal(
            nome=t["nome"], cidade=t["cidade"], uf=t["uf"], latitude=Decimal(str(t["latitude"])),
            longitude=Decimal(str(t["longitude"])), fuso_horario=t["fuso_horario"], endereco=t["endereco"],
        )
        for t in dados["terminais"]
    }
    embarcacoes = {
        e["chave"]: Embarcacao(
            nome=e["nome"], tipo=TipoEmbarcacao(e["tipo"]), operador=e["operador"],
            capacidade_passageiros=e["capacidade_passageiros"],
        )
        for e in dados["embarcacoes"]
    }
    for grupo in (terminais, embarcacoes):
        session.add_all(grupo.values())
        session.flush()
    rotas = {
        (r["origem"], r["destino"]): Rota(
            origem=terminais[r["origem"]], destino=terminais[r["destino"]],
            duracao_estimada_min=r["duracao_estimada_min"],
        )
        for r in dados["rotas"]
    }
    session.add_all(rotas.values())
    session.flush()

    n = 0
    for h in dados["horarios"]:
        # "observacao" é a frase curta que o app mostra; "nota_da_pesquisa", a fonte e a data ficam só no JSON.
        observacao = h["observacao"] or None
        for hhmm in h["horas"]:
            session.add(
                Horario(
                    rota=rotas[(h["origem"], h["destino"])],
                    embarcacao=embarcacoes[h["embarcacao"]] if h.get("embarcacao") else None,
                    hora_saida=_hora(hhmm),
                    dias_semana=normalizar_dias(h["dias_semana"]),
                    preco_centavos=h.get("preco_centavos"),
                    observacao=observacao,
                    fonte=FonteHorario.OFICIAL,
                )
            )
            n += 1
    session.flush()
    return {"terminais": len(terminais), "rotas": len(rotas), "horarios": n}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--reset", action="store_true", help="apaga todos os dados antes de gravar")
    args = parser.parse_args()
    with SessionLocal.begin() as session:
        if args.reset:
            apagar_tudo(session)
        elif session.scalar(select(func.count()).select_from(Terminal)):
            print("O banco já tem dados; nada foi gravado. Use --reset para recriar.")
            return
        c = popular(session)
    print("Dados reais gravados:", ", ".join(f"{n} {t}" for t, n in c.items()))


if __name__ == "__main__":
    main()
