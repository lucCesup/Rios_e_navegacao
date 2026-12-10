"""Estruturação do texto do OCR de um quadro de horários (POST /v1/extracoes).

O card F4 · Alternativa: LLM via backend prevê um LLM na nuvem para os iPhones sem
Foundation Models. O provedor e a chave são decisão do Lucas; até lá, o padrão é o
`ExtratorRegras`, que não usa IA e entende as linhas mais comuns dos quadros:

    CAMARÁ  06:30  SEG A SEX  R$ 45,00
    06:30 - COTIJUBA - LANCHA COTIJUBA - TODOS OS DIAS - R$ 6,00
    ARAPARI                    <- cabeçalho: vale para as linhas seguintes
    07:00  09:00  12:00  SEG A SEX

Para ligar um LLM: escrever uma classe com `nome` e `extrair(texto) -> Extracao`
(pedindo ao modelo uma saída JSON no formato de `ItemExtraido`), registrar em
`PROVEDORES` e definir EXTRACAO_PROVEDOR. Falha do provedor -> `ErroExtrator` -> 503.
"""

import re
import unicodedata
from dataclasses import dataclass, field, replace
from datetime import time
from typing import Protocol

MAX_ITENS = 50


@dataclass(frozen=True)
class ItemExtraido:
    destino_texto: str
    hora_saida: time
    dias_semana: list[int]
    embarcacao_texto: str | None = None
    preco_centavos: int | None = None


@dataclass
class Extracao:
    itens: list[ItemExtraido] = field(default_factory=list)
    avisos: list[str] = field(default_factory=list)


class ErroExtrator(Exception):
    """O provedor de extração não está disponível (rede, chave, cota...)."""


class Extrator(Protocol):
    nome: str

    def extrair(self, texto: str) -> Extracao: ...


# --- extrator por regras ------------------------------------------------------

_DIAS = {
    "seg": 1, "segunda": 1, "ter": 2, "terca": 2, "qua": 3, "quarta": 3, "qui": 4, "quinta": 4,
    "sex": 5, "sexta": 5, "sab": 6, "sabado": 6, "dom": 7, "domingo": 7,
}
_DIA = r"(?:segunda|terca|quarta|quinta|sexta|sabado|domingo|seg|ter|qua|qui|sex|sab|dom)"
# "06:30", "6h30", "10h", "14:3O" (O no lugar de zero, erro comum de OCR).
_RE_HORA = re.compile(
    r"(?<![\w$,])([0-2o]?[\do])\s*(?::\s*([0-5o][\do])|h\s*([0-5o][\do])?)(?![\w:])"
)
# "R$ 45,00", "R$45", "R$ 45.00" ou, sem R$, "45,00".
_RE_PRECO = re.compile(r"r\s?\$\s*(\d{1,4})(?:[.,](\d{2}))?|(?<![\d:])(\d{1,4}),(\d{2})(?!\d)")
_RE_TODOS = re.compile(r"\btodos\s+os\s+dias\b|\bdiariamente\b|\bdiari[oa]\b")
_RE_FDS = re.compile(r"\bfim\s+de\s+semana\b|\bfds\b")
_RE_FAIXA = re.compile(rf"\b({_DIA})\b\.?\s*(?:\ba\b|\bate\b|-)\s*\b({_DIA})\b")
_RE_DIA = re.compile(rf"\b{_DIA}\b\.?")
_FIM_DO_NOME = rf"(?=\s{{2,}}|\s*[-|;,]|\s*$|\s+{_DIA}\b|\s+todos\s+os\b|\s+diari)"
_RE_EMBARCACAO = re.compile(r"\b(?:lancha|n/m|b/m|n\.m\.?|ferry|balsa|expresso|barco)\s+[a-z0-9][a-z0-9. ]*?" + _FIM_DO_NOME)
# Palavras que sobram sem ser destino ("SÁB E DOM", "SAÍDAS:").
_SOBRAS = {"e", "a", "as", "ate", "ao", "de", "da", "do", "das", "dos", "h", "hs", "partida",
           "partidas", "saida", "saidas", "horario", "horarios", "via", "para", "destino"}


def _sem_acento(texto: str) -> str:
    """Minúsculas sem acento, com o MESMO tamanho do texto, para recortar a linha original."""
    saida = []
    for c in texto:
        base = "".join(b for b in unicodedata.normalize("NFKD", c) if not unicodedata.combining(b))
        base = base.lower()
        saida.append(base if len(base) == 1 else c)  # ligaduras e afins ficam como estão
    return "".join(saida)


def _faixa_de_dias(inicio: int, fim: int) -> list[int]:
    return list(range(inicio, fim + 1)) if inicio <= fim else [*range(inicio, 8), *range(1, fim + 1)]


@dataclass
class _Linha:
    """Uma linha do quadro sendo lida: o que já foi reconhecido é "apagado" da cópia."""

    original: str
    base: str = ""
    usado: list[bool] = field(default_factory=list)

    def __post_init__(self) -> None:
        self.base = _sem_acento(self.original)
        self.usado = [False] * len(self.original)

    def livre(self) -> str:
        return "".join(" " if u else c for c, u in zip(self.base, self.usado, strict=True))

    def tirar(self, padrao: re.Pattern[str]) -> list[re.Match[str]]:
        achados = list(padrao.finditer(self.livre()))
        for m in achados:
            for i in range(*m.span()):
                self.usado[i] = True
        return achados

    def sobra(self) -> str | None:
        """O texto que ninguém reconheceu, com os acentos originais: é o destino."""
        letras = "".join(
            c if not u and (c.isalpha() or c in ". ") else " "
            for c, u in zip(self.original, self.usado, strict=True)
        )
        palavras = [p for p in letras.split() if p.strip(".")]
        if not palavras or all(_sem_acento(p).strip(".") in _SOBRAS for p in palavras):
            return None
        while palavras and _sem_acento(palavras[0]).strip(".:") in ("para", "destino"):
            palavras.pop(0)
        return " ".join(palavras).upper().strip(" .") or None


def _horas(achados: list[re.Match[str]], numero: int, avisos: list[str]) -> list[time]:
    horas = []
    for m in achados:
        h_txt, m_txt = m[1], m[2] or m[3] or "00"
        if not any(c.isdigit() for c in h_txt):
            continue
        h, mi = int(h_txt.replace("o", "0")), int(m_txt.replace("o", "0"))
        if h > 23 or mi > 59:
            avisos.append(f"Linha {numero}: horário {m[0].strip()!r} inválido, ignorado.")
            continue
        horas.append(time(h, mi))
    return horas


def _dias(linha: _Linha) -> list[int]:
    dias: list[int] = []
    if linha.tirar(_RE_TODOS):
        dias += range(1, 8)
    if linha.tirar(_RE_FDS):
        dias += [6, 7]
    for m in linha.tirar(_RE_FAIXA):
        dias += _faixa_de_dias(_DIAS[m[1]], _DIAS[m[2]])
    for m in linha.tirar(_RE_DIA):
        dias.append(_DIAS[m[0].rstrip(".")])
    return sorted(set(dias))


class ExtratorRegras:
    """Extração sem IA, por expressões regulares.

    LIMITADO de propósito: entende uma saída por linha (ou várias horas na mesma linha),
    cabeçalho de destino, dias abreviados, preço e alguns erros comuns de OCR. Quadros em
    tabela, colunas por dia ou texto muito embaralhado precisam do LLM ou da digitação
    manual. Tudo o que ele extrai passa pela revisão do usuário no app.
    """

    nome = "regras"

    def extrair(self, texto: str) -> Extracao:
        extracao = Extracao()
        destino_atual: str | None = None
        anteriores: list[int] = []  # itens da última linha com horário
        aviso_sem_dias: str | None = None  # para retirar se a linha seguinte trouxer os dias

        for numero, bruta in enumerate(texto.splitlines(), start=1):
            if not bruta.strip():
                continue
            linha = _Linha(" ".join(bruta.split()))
            precos = linha.tirar(_RE_PRECO)
            horas = _horas(linha.tirar(_RE_HORA), numero, extracao.avisos)
            embarcacoes = linha.tirar(_RE_EMBARCACAO)
            embarcacao = (
                " ".join(linha.original[embarcacoes[0].start():embarcacoes[0].end()].split()).upper()
                if embarcacoes
                else None
            )
            dias = _dias(linha)
            preco = None
            if precos:
                p = precos[0]
                reais, centavos = (p[1], p[2]) if p[1] else (p[3], p[4])
                preco = int(reais) * 100 + int(centavos or 0)
            destino = linha.sobra()

            if not horas:
                tem_digito = any(c.isdigit() for c in linha.original)
                if anteriores and destino is None and (dias or preco is not None or embarcacao):
                    # Continuação da linha anterior ("CAMARÁ 06:30" / "SEG A SEX R$ 45").
                    for i in anteriores:
                        item = extracao.itens[i]
                        extracao.itens[i] = replace(
                            item,
                            dias_semana=dias if dias and aviso_sem_dias else item.dias_semana,
                            preco_centavos=item.preco_centavos if item.preco_centavos is not None else preco,
                            embarcacao_texto=item.embarcacao_texto or embarcacao,
                        )
                    if dias and aviso_sem_dias in extracao.avisos:
                        extracao.avisos.remove(aviso_sem_dias)
                    aviso_sem_dias = None
                elif destino and not tem_digito and not dias:
                    destino_atual = destino  # cabeçalho: vale para as linhas seguintes
                    anteriores = []
                elif tem_digito:
                    extracao.avisos.append(f"Linha {numero} sem horário reconhecível, ignorada.")
                continue

            destino = destino or destino_atual
            if destino is None:
                extracao.avisos.append(f"Linha {numero} sem destino, ignorada.")
                anteriores = []
                continue
            aviso_sem_dias = None
            if not dias:
                dias = list(range(1, 8))
                aviso_sem_dias = f"Linha {numero} sem dias da semana; considerado todos os dias, confira."
                extracao.avisos.append(aviso_sem_dias)
            anteriores = []
            for hora in horas:
                anteriores.append(len(extracao.itens))
                extracao.itens.append(ItemExtraido(destino, hora, dias, embarcacao, preco))

        if len(extracao.itens) > MAX_ITENS:
            extracao.avisos.append(
                f"Mais de {MAX_ITENS} horários; só os {MAX_ITENS} primeiros foram mantidos."
            )
            del extracao.itens[MAX_ITENS:]
        return extracao


PROVEDORES: dict[str, type] = {"regras": ExtratorRegras}


def obter_extrator(provedor: str) -> Extrator:
    try:
        return PROVEDORES[provedor]()
    except KeyError:
        raise ErroExtrator(f"Provedor de extração {provedor!r} não configurado.") from None
