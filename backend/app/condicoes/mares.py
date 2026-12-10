"""Tábua de marés lida de um arquivo JSON local.

A fonte real (tábua da Marinha) está sendo levantada no card F0 · Validar fontes de dados;
quando ela existir, basta gerar o arquivo no mesmo formato ou escrever outra `FonteMare`.

Formato do arquivo:

    {
      "terminais": [
        {"nome": "Terminal Hidroviário de Belém", "cidade": "Belém", "estacao": "porto-de-belem"},
        {"nome": "Porto de Manaus", "cidade": "Manaus", "estacao": null}
      ],
      "estacoes": {
        "porto-de-belem": {"nome": "Porto de Belém", "previsoes": {"2026-10-21": [
          {"tipo": "baixa", "hora": "07:42", "altura_m": 0.3}, ...
        ]}}
      }
    }

`estacao: null` quer dizer terminal de rio, sem maré: o resultado é lista vazia.
O `nome` da estação vai para a API (`Condicao.mare_estacao`, "maré de referência").
Terminal fora do arquivo, ou data sem previsão, dá None (maré desconhecida).
"""

import json
from dataclasses import dataclass
from datetime import date
from pathlib import Path
from typing import Protocol

ARQUIVO_EXEMPLO = Path(__file__).resolve().parents[2] / "dados" / "mares-exemplo.json"


@dataclass(frozen=True)
class Mare:
    tipo: str  # "alta" ou "baixa"
    hora: str  # "HH:MM", hora local do terminal
    altura_m: float


class FonteMare(Protocol):
    nome: str

    def mares(self, nome_terminal: str, cidade: str, data: date) -> list[Mare] | None: ...

    def estacao(self, nome_terminal: str, cidade: str) -> str | None:
        """Nome da estação de referência do terminal; None se ele não tem maré ou é desconhecido."""
        ...


class TabelaMares:
    def __init__(self, arquivo: Path = ARQUIVO_EXEMPLO) -> None:
        conteudo = json.loads(Path(arquivo).read_text(encoding="utf-8"))
        self.nome = conteudo.get("fonte", Path(arquivo).name)
        self._estacao = {(t["nome"], t["cidade"]): t["estacao"] for t in conteudo["terminais"]}
        self._previsoes = {
            chave: estacao["previsoes"] for chave, estacao in conteudo["estacoes"].items()
        }
        self._nome_estacao = {
            chave: estacao["nome"] for chave, estacao in conteudo["estacoes"].items()
        }

    def estacao(self, nome_terminal: str, cidade: str) -> str | None:
        chave = self._estacao.get((nome_terminal, cidade))
        return None if chave is None else self._nome_estacao[chave]

    def mares(self, nome_terminal: str, cidade: str, data: date) -> list[Mare] | None:
        chave = (nome_terminal, cidade)
        if chave not in self._estacao:
            return None
        estacao = self._estacao[chave]
        if estacao is None:
            return []
        dia = self._previsoes.get(estacao, {}).get(data.isoformat())
        if dia is None:
            return None
        return sorted((Mare(**m) for m in dia), key=lambda m: m.hora)
