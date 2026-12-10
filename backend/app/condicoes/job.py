"""Job de condições: para cada terminal, busca clima e maré e grava o indicador do dia.

    python -m app.condicoes.job                       # hoje e amanhã, uma vez
    python -m app.condicoes.job --dias 3              # hoje + 2 dias
    python -m app.condicoes.job --repetir-a-cada 180  # roda de 3 em 3 horas, até Ctrl+C

Em produção ele é agendado (cron / EventBridge, card F2 · Deploy na AWS).
"""

import argparse
import logging
import time as relogio
from dataclasses import dataclass, field
from datetime import date, timedelta
from decimal import Decimal
from pathlib import Path

from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app import consultas
from app.condicoes.clima import ErroFonte, FonteClima, OpenMeteo, PrevisaoClima
from app.condicoes.mares import ARQUIVO_EXEMPLO, FonteMare, Mare, TabelaMares
from app.condicoes.regras import LIMITES_PADRAO, Limites, classificar
from app.config import settings
from app.db import SessionLocal
from app.models import CondicaoDia, Terminal

log = logging.getLogger("app.condicoes.job")


@dataclass
class Relatorio:
    gravadas: int = 0
    sem_dados: int = 0
    falhas_clima: list[str] = field(default_factory=list)

    def __str__(self) -> str:
        texto = f"{self.gravadas} condições gravadas, {self.sem_dados} sem dados"
        if self.falhas_clima:
            texto += f"; clima indisponível para: {', '.join(self.falhas_clima)}"
        return texto


def _datas(terminal: Terminal, dias: int) -> list[date]:
    hoje = consultas.hoje_em(terminal)
    return [hoje + timedelta(days=i) for i in range(dias)]


def _gravar(
    session: Session,
    terminal: Terminal,
    data: date,
    clima: PrevisaoClima | None,
    mares: list[Mare] | None,
    estacao: str | None,
    limites: Limites,
) -> bool:
    # Uma fonte que falhou agora não apaga o que ela já tinha informado: a condição
    # é recalculada com o dado anterior, e a tela não "pisca" entre uma rodada e outra.
    anterior = session.scalar(select(CondicaoDia).filter_by(terminal_id=terminal.id, data=data))
    clima_reaproveitado = False
    if anterior is not None:
        if clima is None and _tem_clima(anterior):
            clima_reaproveitado = True
            clima = PrevisaoClima(
                anterior.chuva_mm, anterior.probabilidade_chuva_pct, anterior.vento_kmh, anterior.rajada_kmh
            )
        if mares is None and anterior.mares is not None:
            mares = [Mare(**m) for m in anterior.mares]
            estacao = anterior.mare_estacao
    resultado = classificar(clima, mares, limites)
    if resultado is None:
        return False  # nada para dizer: não apaga uma condição que já exista
    alturas_altas = [m.altura_m for m in mares or [] if m.tipo == "alta"]
    alturas_baixas = [m.altura_m for m in mares or [] if m.tipo == "baixa"]
    valores = {
        "terminal_id": terminal.id,
        "data": data,
        "classificacao": resultado.classificacao,
        "chuva_mm": clima and clima.chuva_mm,
        "probabilidade_chuva_pct": clima and clima.probabilidade_chuva_pct,
        "vento_kmh": clima and clima.vento_kmh,
        "rajada_kmh": clima and clima.rajada_kmh,
        "mare_max_m": Decimal(str(max(alturas_altas))) if alturas_altas else None,
        "mare_min_m": Decimal(str(min(alturas_baixas))) if alturas_baixas else None,
        "mares": None if mares is None else [m.__dict__ for m in mares],
        "mare_estacao": estacao if mares else None,
        "resumo": resultado.resumo,
        # calculado_em diz quando o clima foi buscado: com clima reaproveitado, fica o de antes,
        # para o "atualizado há X min" do app continuar honesto.
        "calculado_em": anterior.calculado_em if clima_reaproveitado else func.now(),
    }
    comando = insert(CondicaoDia).values(**valores)
    session.execute(
        comando.on_conflict_do_update(
            index_elements=["terminal_id", "data"],
            set_={k: comando.excluded[k] for k in valores if k not in ("terminal_id", "data")},
        )
    )
    return True


def _tem_clima(condicao: CondicaoDia) -> bool:
    campos = (condicao.chuva_mm, condicao.probabilidade_chuva_pct, condicao.vento_kmh, condicao.rajada_kmh)
    return any(c is not None for c in campos)


def executar(
    session: Session,
    clima: FonteClima,
    mares: FonteMare,
    limites: Limites = LIMITES_PADRAO,
    dias: int = 2,
) -> Relatorio:
    relatorio = Relatorio()
    for terminal in session.scalars(select(Terminal).order_by(Terminal.id)):
        datas = _datas(terminal, dias)
        try:
            previsoes = clima.previsao(terminal.latitude, terminal.longitude, terminal.fuso_horario, datas)
        except ErroFonte as exc:
            # Sem clima, a maré ainda classifica (Belém); em Manaus o dia fica sem condição.
            log.warning("%s: %s", terminal.nome, exc)
            relatorio.falhas_clima.append(terminal.nome)
            previsoes = {}
        for data in datas:
            mares_do_dia = mares.mares(terminal.nome, terminal.cidade, data)
            estacao = mares.estacao(terminal.nome, terminal.cidade)
            if _gravar(session, terminal, data, previsoes.get(data), mares_do_dia, estacao, limites):
                relatorio.gravadas += 1
            else:
                relatorio.sem_dados += 1
    return relatorio


def main() -> None:
    parser = argparse.ArgumentParser(description="Calcula as condições do dia de cada terminal.")
    parser.add_argument("--dias", type=int, default=2, choices=range(1, 17), metavar="1-16",
                        help="quantos dias a partir de hoje (padrão: 2)")
    parser.add_argument("--limites", type=Path, default=settings.condicoes_limites_arquivo,
                        help="JSON com limites do indicador (padrão: provisórios do código)")
    parser.add_argument("--mares", type=Path, default=settings.condicoes_mares_arquivo or ARQUIVO_EXEMPLO,
                        help="tábua de marés em JSON (padrão: dados/mares-exemplo.json, FICTÍCIA)")
    parser.add_argument("--repetir-a-cada", type=int, metavar="MIN",
                        help="repete a cada MIN minutos até ser interrompido")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")

    try:
        limites = Limites.de_arquivo(args.limites) if args.limites else LIMITES_PADRAO
    except (OSError, ValueError, TypeError) as exc:
        parser.error(f"não consegui ler os limites em {args.limites}: {type(exc).__name__}: {exc}")
    try:
        fonte_mares = TabelaMares(args.mares)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        parser.error(f"não consegui ler a tábua de marés em {args.mares}: {type(exc).__name__}: {exc}")
    if Path(args.mares).resolve() == ARQUIVO_EXEMPLO:
        log.warning("Usando a tábua de marés FICTÍCIA (%s); não use em produção.", ARQUIVO_EXEMPLO.name)
    while True:
        with SessionLocal.begin() as session:
            relatorio = executar(session, OpenMeteo(), fonte_mares, limites, args.dias)
        log.info("Condições: %s (clima: Open-Meteo; marés: %s)", relatorio, fonte_mares.nome)
        if not args.repetir_a_cada:
            break
        relogio.sleep(args.repetir_a_cada * 60)


if __name__ == "__main__":
    main()
