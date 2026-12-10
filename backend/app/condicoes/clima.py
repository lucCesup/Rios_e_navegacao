"""Fontes de previsão do tempo. O job só conhece a interface `FonteClima`."""

import json
import urllib.parse
import urllib.request
from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from typing import Protocol


@dataclass(frozen=True)
class PrevisaoClima:
    chuva_mm: Decimal | None
    probabilidade_chuva_pct: int | None
    vento_kmh: Decimal | None
    rajada_kmh: Decimal | None


class FonteClima(Protocol):
    nome: str

    def previsao(
        self, latitude: Decimal, longitude: Decimal, fuso: str, datas: list[date]
    ) -> dict[date, PrevisaoClima]:
        """Previsão diária, no fuso do terminal. Datas sem previsão ficam de fora."""
        ...


class ErroFonte(Exception):
    """A fonte externa não respondeu ou respondeu algo inesperado."""


def _decimal(valor, casas: str = "0.1") -> Decimal | None:
    return None if valor is None else Decimal(str(valor)).quantize(Decimal(casas))


class OpenMeteo:
    """https://open-meteo.com: gratuito, sem chave, previsão de até 16 dias."""

    nome = "Open-Meteo"
    URL = "https://api.open-meteo.com/v1/forecast"
    VARIAVEIS = (
        "precipitation_sum",
        "precipitation_probability_max",
        "wind_speed_10m_max",
        "wind_gusts_10m_max",
    )

    def __init__(self, timeout_s: float = 15, tentativas: int = 2) -> None:
        self.timeout_s = timeout_s
        self.tentativas = tentativas

    def url(self, latitude: Decimal, longitude: Decimal, fuso: str, datas: list[date]) -> str:
        consulta = {
            "latitude": str(latitude),
            "longitude": str(longitude),
            "daily": ",".join(self.VARIAVEIS),
            "timezone": fuso,
            "wind_speed_unit": "kmh",
            "start_date": min(datas).isoformat(),
            "end_date": max(datas).isoformat(),
        }
        return f"{self.URL}?{urllib.parse.urlencode(consulta)}"

    def previsao(
        self, latitude: Decimal, longitude: Decimal, fuso: str, datas: list[date]
    ) -> dict[date, PrevisaoClima]:
        url = self.url(latitude, longitude, fuso, datas)
        for tentativa in range(1, self.tentativas + 1):
            try:
                with urllib.request.urlopen(url, timeout=self.timeout_s) as resposta:
                    corpo = json.load(resposta)
                break
            except (OSError, ValueError) as exc:  # rede, HTTP e JSON inválido
                if tentativa == self.tentativas:
                    raise ErroFonte(f"Open-Meteo não respondeu: {exc}") from exc
        return self.interpretar(corpo, datas)

    @staticmethod
    def interpretar(corpo: dict, datas: list[date]) -> dict[date, PrevisaoClima]:
        try:
            diario = corpo["daily"]
            linhas = zip(
                diario["time"],
                diario["precipitation_sum"],
                diario["precipitation_probability_max"],
                diario["wind_speed_10m_max"],
                diario["wind_gusts_10m_max"],
                strict=True,
            )
            resultado = {
                date.fromisoformat(dia): PrevisaoClima(
                    chuva_mm=_decimal(chuva),
                    probabilidade_chuva_pct=None if prob is None else int(prob),
                    vento_kmh=_decimal(vento),
                    rajada_kmh=_decimal(rajada),
                )
                for dia, chuva, prob, vento, rajada in linhas
            }
        except (KeyError, TypeError, ValueError) as exc:
            raise ErroFonte(f"Resposta inesperada do Open-Meteo: {exc}") from exc
        return {d: p for d, p in resultado.items() if d in datas}
