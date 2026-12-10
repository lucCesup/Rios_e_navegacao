"""Formatos de entrada e de resposta da API, conforme docs/api-contract.md."""

from datetime import UTC, date, datetime, time
from typing import Annotated

from pydantic import AfterValidator, BaseModel, ConfigDict, Field, PlainSerializer, StringConstraints

from app.models import (
    ClassificacaoCondicao,
    FonteHorario,
    MetodoExtracao,
    StatusContribuicao,
    TipoEmbarcacao,
    normalizar_dias,
)

# "06:30": hora local do terminal, sem segundos.
HoraHHMM = Annotated[time, PlainSerializer(lambda t: t.strftime("%H:%M"), return_type=str)]
# Instantes de registro sempre em UTC ("2026-10-21T13:00:00Z").
InstanteUTC = Annotated[datetime, PlainSerializer(lambda d: d.astimezone(UTC), return_type=datetime)]


class Esquema(BaseModel):
    model_config = ConfigDict(from_attributes=True)


class TerminalResumo(Esquema):
    id: int
    nome: str
    cidade: str
    uf: str
    latitude: float
    longitude: float
    fuso_horario: str


class Terminal(TerminalResumo):
    endereco: str | None


class Embarcacao(Esquema):
    id: int
    nome: str
    tipo: TipoEmbarcacao
    operador: str | None


class Rota(Esquema):
    id: int
    origem: TerminalResumo
    destino: TerminalResumo
    duracao_estimada_min: int | None
    ativa: bool


class Horario(Esquema):
    id: int
    hora_saida: HoraHHMM
    dias_semana: list[int]
    duracao_estimada_min: int | None
    embarcacao: Embarcacao | None
    preco_centavos: int | None
    observacao: str | None
    fonte: FonteHorario
    confirmacoes: int | None
    atualizado_em: InstanteUTC


class Saida(BaseModel):
    horario_id: int
    rota: Rota
    data: date
    hora_saida: HoraHHMM
    partida_em: datetime
    chegada_estimada_em: datetime | None
    duracao_estimada_min: int | None
    embarcacao: Embarcacao | None
    preco_centavos: int | None
    observacao: str | None
    fonte: FonteHorario
    confirmacoes: int | None
    atualizado_em: InstanteUTC


class Mare(BaseModel):
    tipo: str
    hora: str
    altura_m: float


class Condicao(Esquema):
    terminal_id: int
    data: date
    classificacao: ClassificacaoCondicao
    chuva_mm: float | None
    probabilidade_chuva_pct: int | None
    vento_kmh: float | None
    rajada_kmh: float | None
    mare_max_m: float | None
    mare_min_m: float | None
    mares: list[Mare] | None
    mare_estacao: str | None
    resumo: str | None
    calculado_em: InstanteUTC


class CondicaoRota(BaseModel):
    classificacao: ClassificacaoCondicao | None
    origem: Condicao | None
    destino: Condicao | None


class RotaDetalhe(BaseModel):
    rota: Rota
    horarios: list[Horario]
    condicao: CondicaoRota


# --- contribuições ------------------------------------------------------------

def _sem_segundos(hora: time) -> time:
    if hora.second or hora.microsecond:
        raise ValueError("use o formato HH:MM, sem segundos")
    return hora


HoraEntrada = Annotated[time, AfterValidator(_sem_segundos)]
DiaSemana = Annotated[int, Field(ge=1, le=7)]
# Toda entrada é normalizada: sem repetidos e em ordem ([5, 1, 1] -> [1, 5]).
DiasSemana = Annotated[list[DiaSemana], Field(min_length=1), AfterValidator(normalizar_dias)]


class ContribuicaoItemEntrada(BaseModel):
    destino_texto: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]
    destino_id: int | None = None
    hora_saida: HoraEntrada
    dias_semana: DiasSemana
    embarcacao_texto: Annotated[
        str | None, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)
    ] = None
    preco_centavos: Annotated[int | None, Field(ge=0)] = None


class ContribuicaoEntrada(BaseModel):
    terminal_id: int
    metodo_extracao: MetodoExtracao
    texto_ocr: Annotated[str | None, Field(max_length=10_000)] = None
    itens: Annotated[list[ContribuicaoItemEntrada], Field(min_length=1, max_length=50)]


class ContribuicaoItem(Esquema):
    destino_texto: str
    destino: TerminalResumo | None
    hora_saida: HoraHHMM
    dias_semana: list[int]
    embarcacao_texto: str | None
    preco_centavos: int | None


class Contribuicao(BaseModel):
    id: int
    terminal: TerminalResumo
    metodo_extracao: MetodoExtracao
    status: StatusContribuicao
    enviada_em: InstanteUTC
    confirmacoes: int
    confirmacoes_necessarias: int
    minha: bool
    ja_confirmei: bool
    itens: list[ContribuicaoItem]


# --- extração (POST /v1/extracoes) ---------------------------------------------


class ExtracaoEntrada(BaseModel):
    terminal_id: int
    texto_ocr: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=10_000)]


class ExtracaoItem(BaseModel):
    destino_texto: str
    destino_id: int | None
    hora_saida: HoraHHMM
    dias_semana: list[int]
    embarcacao_texto: str | None
    preco_centavos: int | None


class ExtracaoResposta(BaseModel):
    itens: list[ExtracaoItem]
    avisos: list[str]
