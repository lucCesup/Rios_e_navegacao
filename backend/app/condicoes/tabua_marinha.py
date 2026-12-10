"""Parser do texto das tábuas de maré da Marinha do Brasil (PDF extraído com pypdf).

Formato por página: título "PORTO DE BELÉM ... - 2025", depois, por mês, o nome do mês, o cabeçalho
"HORA ALT(m) ..." e blocos "DD" / "DIA-DA-SEMANA" / linhas "HHMM  altura". As duas colunas vêm
intercaladas (dia 01, 17, 02, 18...), por isso o dia é sempre lido do número, nunca da ordem.
Funções puras: sem PDF, sem banco.
"""

import re
from datetime import date, datetime

MESES = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto",
         "setembro", "outubro", "novembro", "dezembro"]
SEMANA = {"SEG", "TER", "QUA", "QUI", "SEX", "SÁB", "DOM"}
_ANO = re.compile(r"\((?:ESTADO|[^)]*)\)\s*-\s*(\d{4})\s*$")
_MARE = re.compile(r"^(\d{2})(\d{2})\s+(-?\d+(?:\.\d+)?)$")


class TabuaInvalida(ValueError):
    pass


def ano_do_texto(texto: str) -> int:
    for linha in texto.splitlines():
        m = _ANO.search(linha.strip())
        if m:
            return int(m.group(1))
    raise TabuaInvalida("não achei o ano no título (esperado '... (ESTADO DO ...) - AAAA')")


def parse_texto(texto: str, ano: int | None = None) -> dict[date, list[tuple[str, float]]]:
    """Texto extraído -> {data: [("HH:MM", altura), ...]} em ordem de hora."""
    ano = ano or ano_do_texto(texto)
    linhas = [l.strip() for l in texto.splitlines()]
    mes = dia = None
    saida: dict[date, list[tuple[str, float]]] = {}
    for i, linha in enumerate(linhas):
        if linha.lower() in MESES:
            mes, dia = MESES.index(linha.lower()) + 1, None
        elif mes and re.fullmatch(r"\d{2}", linha) and i + 1 < len(linhas) and linhas[i + 1] in SEMANA:
            try:
                dia = date(ano, mes, int(linha))
            except ValueError as exc:
                raise TabuaInvalida(f"dia inválido {linha}/{mes:02d}/{ano}") from exc
            if dia in saida:
                raise TabuaInvalida(f"dia repetido: {dia}")
            saida[dia] = []
        elif dia and (m := _MARE.match(linha)):
            hh, mm = int(m.group(1)), int(m.group(2))
            if hh > 23 or mm > 59:
                raise TabuaInvalida(f"hora inválida '{linha}' em {dia}")
            saida[dia].append((f"{hh:02d}:{mm:02d}", float(m.group(3))))
    for lista in saida.values():
        lista.sort()
    return saida


def deduzir_tipos(dias: dict[date, list[tuple[str, float]]]) -> dict[str, list[dict]]:
    """Marca cada maré como alta/baixa comparando com as vizinhas (cruza a virada do dia).

    Devolve {"AAAA-MM-DD": [{"tipo", "hora", "altura_m"}]}. Levanta TabuaInvalida se alguma
    maré não for máximo/mínimo local ou se alta e baixa não se alternarem.
    """
    seq = [(d, h, a) for d in sorted(dias) for h, a in dias[d]]
    tipos = []
    for i, (d, h, a) in enumerate(seq):
        viz = [seq[j][2] for j in (i - 1, i + 1) if 0 <= j < len(seq)]
        if all(a > v for v in viz):
            tipos.append("alta")
        elif all(a < v for v in viz):
            tipos.append("baixa")
        else:
            raise TabuaInvalida(f"{d} {h}: altura {a} não é máximo nem mínimo local")
    for i in range(1, len(tipos)):
        if tipos[i] == tipos[i - 1]:
            raise TabuaInvalida(f"{seq[i][0]} {seq[i][1]}: duas marés '{tipos[i]}' seguidas")
    saida: dict[str, list[dict]] = {d.isoformat(): [] for d in dias}
    for (d, h, a), t in zip(seq, tipos):
        saida[d.isoformat()].append({"tipo": t, "hora": h, "altura_m": a})
    return saida


def validar(previsoes: dict[str, list[dict]], ano: int) -> None:
    esperados = (date(ano, 12, 31) - date(ano, 1, 1)).days + 1
    if len(previsoes) != esperados:
        raise TabuaInvalida(f"{len(previsoes)} dias, esperado {esperados}")
    for dia, mares in previsoes.items():
        if not 3 <= len(mares) <= 4:
            raise TabuaInvalida(f"{dia}: {len(mares)} marés (esperado 3 ou 4)")
        for m in mares:
            if not -1 <= m["altura_m"] <= 6:
                raise TabuaInvalida(f"{dia} {m['hora']}: altura {m['altura_m']} fora de -1..6 m")
