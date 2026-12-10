"""Regras do indicador de condições (tranquila, atenção, agitada).

LIMITES PROVISÓRIOS: os valores definitivos são do card F4 · Regras do indicador de condições.
Cada critério tem um limite de "atenção" e um de "agitada"; o dia fica com o pior critério.
Critérios sem dado (fonte fora do ar, terminal sem maré) são ignorados.
"""

import json
from dataclasses import dataclass, fields
from decimal import Decimal
from pathlib import Path

from app.condicoes.clima import PrevisaoClima
from app.condicoes.mares import Mare
from app.models import ClassificacaoCondicao

AVISO = "Indicador informativo; não substitui os avisos da Marinha e da Capitania dos Portos."


@dataclass(frozen=True)
class Faixa:
    atencao: float
    agitada: float

    def __post_init__(self) -> None:
        if self.atencao > self.agitada:
            raise ValueError(
                f"limite de atenção ({self.atencao}) maior que o de agitada ({self.agitada})"
            )

    def classificar(self, valor: float | Decimal | None) -> ClassificacaoCondicao | None:
        if valor is None:
            return None
        if valor >= self.agitada:
            return ClassificacaoCondicao.AGITADA
        if valor >= self.atencao:
            return ClassificacaoCondicao.ATENCAO
        return ClassificacaoCondicao.TRANQUILA


@dataclass(frozen=True)
class Limites:
    chuva_mm: Faixa = Faixa(atencao=10, agitada=30)
    vento_kmh: Faixa = Faixa(atencao=25, agitada=40)
    rajada_kmh: Faixa = Faixa(atencao=40, agitada=60)
    # Marés de sizígia em Belém passam de 3,5 m e deixam a baía mais agitada nos trapiches.
    mare_max_m: Faixa = Faixa(atencao=3.5, agitada=3.9)

    @classmethod
    def de_arquivo(cls, arquivo: Path) -> "Limites":
        """JSON com os critérios a trocar: {"rajada_kmh": {"atencao": 35, "agitada": 55}}."""
        dados = json.loads(Path(arquivo).read_text(encoding="utf-8"))
        conhecidos = {f.name for f in fields(cls)}
        desconhecidos = set(dados) - conhecidos
        if desconhecidos:
            raise ValueError(f"Critérios desconhecidos em {arquivo}: {sorted(desconhecidos)}")
        return cls(**{nome: Faixa(**faixa) for nome, faixa in dados.items()})


LIMITES_PADRAO = Limites()
GRAVIDADE = [
    ClassificacaoCondicao.TRANQUILA,
    ClassificacaoCondicao.ATENCAO,
    ClassificacaoCondicao.AGITADA,
]
ROTULO = {
    ClassificacaoCondicao.TRANQUILA: "Tranquila",
    ClassificacaoCondicao.ATENCAO: "Atenção",
    ClassificacaoCondicao.AGITADA: "Agitada",
}


@dataclass(frozen=True)
class Resultado:
    classificacao: ClassificacaoCondicao
    resumo: str


def _num(valor: float | Decimal, casas: int = 0) -> str:
    return f"{float(valor):.{casas}f}".replace(".", ",")


def classificar(
    clima: PrevisaoClima | None, mares: list[Mare] | None, limites: Limites = LIMITES_PADRAO
) -> Resultado | None:
    """None quando não há nenhum dado para classificar (o job não grava nada nesse caso)."""
    altas = [m for m in mares or [] if m.tipo == "alta"]
    mare_max = max((m.altura_m for m in altas), default=None)

    criterios = []  # (classificação, frase que explica o critério)
    if clima is not None:
        if clima.chuva_mm is not None:
            prob = (
                f" ({clima.probabilidade_chuva_pct}% de chance)"
                if clima.probabilidade_chuva_pct is not None
                else ""
            )
            criterios.append(
                (limites.chuva_mm.classificar(clima.chuva_mm), f"chuva de {_num(clima.chuva_mm, 1)} mm{prob}")
            )
        if clima.vento_kmh is not None:
            criterios.append(
                (limites.vento_kmh.classificar(clima.vento_kmh), f"vento de até {_num(clima.vento_kmh)} km/h")
            )
        if clima.rajada_kmh is not None:
            criterios.append(
                (limites.rajada_kmh.classificar(clima.rajada_kmh), f"rajadas de até {_num(clima.rajada_kmh)} km/h")
            )
    if mare_max is not None:
        pico = max(altas, key=lambda m: m.altura_m)
        criterios.append(
            (limites.mare_max_m.classificar(mare_max), f"maré alta de {_num(mare_max, 1)} m às {pico.hora}")
        )
    if not criterios:
        return None

    pior = max((c for c, _ in criterios), key=GRAVIDADE.index)
    if pior is ClassificacaoCondicao.TRANQUILA:
        resumo = "Sem alertas: " + ", ".join(frase for _, frase in criterios) + "."
    else:
        motivos = [frase for c, frase in criterios if c is pior]
        resumo = f"{ROTULO[pior]}: " + ", ".join(motivos) + "."
    return Resultado(pior, resumo)
