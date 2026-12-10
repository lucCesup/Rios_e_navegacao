"""Modelo de dados do App Rios e Navegação.

O diagrama e as regras de cada tabela estão em backend/docs/modelagem.md.
"""

import enum
from datetime import date, datetime, time
from decimal import Decimal
from zoneinfo import available_timezones

from sqlalchemy import (
    DDL,
    CheckConstraint,
    Date,
    DateTime,
    Enum,
    ForeignKey,
    Index,
    Numeric,
    SmallInteger,
    String,
    Text,
    Time,
    UniqueConstraint,
    event,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import ARRAY, JSONB
from sqlalchemy.orm import Mapped, mapped_column, relationship, validates

from app.db import Base

# Dias da semana no padrão ISO 8601: 1 = segunda ... 7 = domingo.
# A lista fica gravada normalizada (sem repetidos, em ordem), senão {1,2} e {2,1}
# seriam horários diferentes para o índice único.
DIAS_SEMANA_NORMALIZADOS_SQL = """
CREATE OR REPLACE FUNCTION dias_semana_normalizados(dias smallint[])
RETURNS smallint[] LANGUAGE sql IMMUTABLE STRICT AS
$$ SELECT coalesce(array_agg(DISTINCT d ORDER BY d), '{}') FROM unnest(dias) AS d $$
"""
DIAS_SEMANA_CHECK = (
    "cardinality(dias_semana) > 0"
    " AND dias_semana <@ ARRAY[1,2,3,4,5,6,7]::smallint[]"
    " AND dias_semana = dias_semana_normalizados(dias_semana)"
)
event.listen(Base.metadata, "before_create", DDL(DIAS_SEMANA_NORMALIZADOS_SQL))
event.listen(
    Base.metadata,
    "after_drop",
    DDL("DROP FUNCTION IF EXISTS dias_semana_normalizados(smallint[])"),
)


def normalizar_dias(dias: list[int]) -> list[int]:
    return sorted(set(dias))


def _enum(cls: type[enum.Enum], name: str) -> Enum:
    # Guarda o valor (minúsculo) no banco, não o nome do membro Python.
    return Enum(cls, name=name, values_callable=lambda e: [m.value for m in e])


class TipoEmbarcacao(enum.StrEnum):
    LANCHA = "lancha"
    EXPRESSO = "expresso"  # lancha rápida / "a jato"
    BARCO_RECREIO = "barco_recreio"  # barco de redes, viagens longas
    FERRY_BALSA = "ferry_balsa"  # leva veículos


class FonteHorario(enum.StrEnum):
    OFICIAL = "oficial"  # cadastrado pela equipe antes do lançamento
    CONTRIBUICAO = "contribuicao"  # veio de uma foto enviada por passageiro


class StatusContribuicao(enum.StrEnum):
    PENDENTE = "pendente"
    CONFIRMADA = "confirmada"
    REJEITADA = "rejeitada"


class MetodoExtracao(enum.StrEnum):
    APARELHO = "aparelho"  # Vision + Foundation Models no iPhone
    BACKEND_LLM = "backend_llm"  # LLM na nuvem, para iPhones sem Foundation Models
    MANUAL = "manual"  # digitado pelo usuário


class ClassificacaoCondicao(enum.StrEnum):
    TRANQUILA = "tranquila"
    ATENCAO = "atencao"
    AGITADA = "agitada"


class Terminal(Base):
    __tablename__ = "terminal"
    __table_args__ = (
        UniqueConstraint("nome", "cidade"),
        CheckConstraint("latitude BETWEEN -90 AND 90", name="latitude"),
        CheckConstraint("longitude BETWEEN -180 AND 180", name="longitude"),
        CheckConstraint("uf ~ '^[A-Z]{2}$'", name="uf"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    nome: Mapped[str] = mapped_column(String(120))
    cidade: Mapped[str] = mapped_column(String(80))
    uf: Mapped[str] = mapped_column(String(2))
    latitude: Mapped[Decimal] = mapped_column(Numeric(9, 6))
    longitude: Mapped[Decimal] = mapped_column(Numeric(9, 6))
    # Fuso IANA. As horas de saída são na hora local do terminal (Belém -03, Manaus -04).
    fuso_horario: Mapped[str] = mapped_column(String(40))
    endereco: Mapped[str | None] = mapped_column(Text)
    criado_em: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )

    rotas_saida: Mapped[list["Rota"]] = relationship(
        foreign_keys="Rota.origem_id", back_populates="origem"
    )
    rotas_chegada: Mapped[list["Rota"]] = relationship(
        foreign_keys="Rota.destino_id", back_populates="destino"
    )

    @validates("fuso_horario")
    def _validar_fuso(self, _key: str, valor: str) -> str:
        if valor not in available_timezones():
            raise ValueError(f"fuso_horario inválido: {valor!r} (use um nome IANA)")
        return valor


class Embarcacao(Base):
    __tablename__ = "embarcacao"
    __table_args__ = (
        UniqueConstraint("nome"),
        CheckConstraint("capacidade_passageiros > 0", name="capacidade_positiva"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    nome: Mapped[str] = mapped_column(String(120))
    tipo: Mapped[TipoEmbarcacao] = mapped_column(_enum(TipoEmbarcacao, "tipo_embarcacao"))
    operador: Mapped[str | None] = mapped_column(String(120))
    capacidade_passageiros: Mapped[int | None]


class Rota(Base):
    """Ligação direta entre dois terminais, num sentido. A volta é outra rota."""

    __tablename__ = "rota"
    __table_args__ = (
        UniqueConstraint("origem_id", "destino_id"),
        CheckConstraint("origem_id <> destino_id", name="origem_diferente_destino"),
        CheckConstraint("duracao_estimada_min > 0", name="duracao_positiva"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    origem_id: Mapped[int] = mapped_column(ForeignKey("terminal.id", ondelete="RESTRICT"))
    destino_id: Mapped[int] = mapped_column(ForeignKey("terminal.id", ondelete="RESTRICT"))
    duracao_estimada_min: Mapped[int | None]
    ativa: Mapped[bool] = mapped_column(default=True, server_default="true")

    origem: Mapped[Terminal] = relationship(
        foreign_keys=[origem_id], back_populates="rotas_saida"
    )
    destino: Mapped[Terminal] = relationship(
        foreign_keys=[destino_id], back_populates="rotas_chegada"
    )
    horarios: Mapped[list["Horario"]] = relationship(
        back_populates="rota", cascade="all, delete-orphan", passive_deletes=True
    )


class Horario(Base):
    """Uma saída regular: rota, hora e dias da semana em que acontece."""

    __tablename__ = "horario"
    __table_args__ = (
        CheckConstraint(DIAS_SEMANA_CHECK, name="dias_semana_validos"),
        CheckConstraint("preco_centavos >= 0", name="preco_nao_negativo"),
        CheckConstraint("duracao_estimada_min > 0", name="duracao_positiva"),
        CheckConstraint(
            "(fonte = 'contribuicao') = (contribuicao_id IS NOT NULL)",
            name="contribuicao_coerente_com_fonte",
        ),
        # Um horário ativo por rota + hora + dias + embarcação. Duas empresas podem
        # sair no mesmo horário; NULLS NOT DISTINCT impede dois "sem embarcação".
        Index(
            "uq_horario_ativo",
            "rota_id",
            "hora_saida",
            "dias_semana",
            "embarcacao_id",
            unique=True,
            postgresql_where=text("ativo"),
            postgresql_nulls_not_distinct=True,
        ),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    rota_id: Mapped[int] = mapped_column(
        ForeignKey("rota.id", ondelete="CASCADE"), index=True
    )
    embarcacao_id: Mapped[int | None] = mapped_column(
        ForeignKey("embarcacao.id", ondelete="SET NULL")
    )
    hora_saida: Mapped[time] = mapped_column(Time)
    dias_semana: Mapped[list[int]] = mapped_column(ARRAY(SmallInteger))
    # Sobrepõe a duração da rota: na mesma rota, o expresso e o recreio levam tempos bem diferentes.
    duracao_estimada_min: Mapped[int | None]
    preco_centavos: Mapped[int | None]
    observacao: Mapped[str | None] = mapped_column(Text)
    fonte: Mapped[FonteHorario] = mapped_column(_enum(FonteHorario, "fonte_horario"))
    # RESTRICT: uma contribuição que já virou horário não é apagada, só rejeitada.
    contribuicao_id: Mapped[int | None] = mapped_column(
        ForeignKey("contribuicao.id", ondelete="RESTRICT")
    )
    ativo: Mapped[bool] = mapped_column(default=True, server_default="true")
    atualizado_em: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )

    rota: Mapped[Rota] = relationship(back_populates="horarios")
    embarcacao: Mapped[Embarcacao | None] = relationship()
    contribuicao: Mapped["Contribuicao | None"] = relationship()


class Contribuicao(Base):
    """Envio de um passageiro: os horários lidos da foto de um quadro, já revisados por ele."""

    __tablename__ = "contribuicao"

    id: Mapped[int] = mapped_column(primary_key=True)
    terminal_id: Mapped[int] = mapped_column(
        ForeignKey("terminal.id", ondelete="RESTRICT"), index=True
    )
    # Identificador anônimo gerado pelo app; não há login no MVP.
    dispositivo_id: Mapped[str] = mapped_column(String(64))
    metodo_extracao: Mapped[MetodoExtracao] = mapped_column(
        _enum(MetodoExtracao, "metodo_extracao")
    )
    texto_ocr: Mapped[str | None] = mapped_column(Text)
    status: Mapped[StatusContribuicao] = mapped_column(
        _enum(StatusContribuicao, "status_contribuicao"),
        default=StatusContribuicao.PENDENTE,
        server_default=StatusContribuicao.PENDENTE.value,
    )
    enviada_em: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    revisada_em: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    terminal: Mapped[Terminal] = relationship()
    itens: Mapped[list["ContribuicaoItem"]] = relationship(
        back_populates="contribuicao", cascade="all, delete-orphan", passive_deletes=True
    )
    confirmacoes: Mapped[list["Confirmacao"]] = relationship(
        back_populates="contribuicao", cascade="all, delete-orphan", passive_deletes=True
    )


class ContribuicaoItem(Base):
    """Uma linha do quadro fotografado. A origem é o terminal da contribuição."""

    __tablename__ = "contribuicao_item"
    __table_args__ = (
        CheckConstraint(DIAS_SEMANA_CHECK, name="dias_semana_validos"),
        CheckConstraint("preco_centavos >= 0", name="preco_nao_negativo"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    contribuicao_id: Mapped[int] = mapped_column(
        ForeignKey("contribuicao.id", ondelete="CASCADE"), index=True
    )
    # Texto como estava no quadro; destino_id é preenchido quando reconhecemos o terminal.
    destino_texto: Mapped[str] = mapped_column(String(120))
    destino_id: Mapped[int | None] = mapped_column(
        ForeignKey("terminal.id", ondelete="SET NULL")
    )
    hora_saida: Mapped[time] = mapped_column(Time)
    dias_semana: Mapped[list[int]] = mapped_column(ARRAY(SmallInteger))
    embarcacao_texto: Mapped[str | None] = mapped_column(String(120))
    preco_centavos: Mapped[int | None]

    contribuicao: Mapped[Contribuicao] = relationship(back_populates="itens")
    destino: Mapped[Terminal | None] = relationship()


class Confirmacao(Base):
    """Outro passageiro dizendo que os horários de uma contribuição conferem."""

    __tablename__ = "confirmacao"
    __table_args__ = (UniqueConstraint("contribuicao_id", "dispositivo_id"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    contribuicao_id: Mapped[int] = mapped_column(
        ForeignKey("contribuicao.id", ondelete="CASCADE")
    )
    dispositivo_id: Mapped[str] = mapped_column(String(64))
    criada_em: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )

    contribuicao: Mapped[Contribuicao] = relationship(back_populates="confirmacoes")


class CondicaoDia(Base):
    """Indicador do dia para um terminal, gravado pelo job de condições."""

    __tablename__ = "condicao_dia"
    __table_args__ = (
        UniqueConstraint("terminal_id", "data"),
        CheckConstraint("chuva_mm >= 0", name="chuva_nao_negativa"),
        CheckConstraint("vento_kmh >= 0", name="vento_nao_negativo"),
        CheckConstraint("rajada_kmh >= 0", name="rajada_nao_negativa"),
        CheckConstraint(
            "probabilidade_chuva_pct BETWEEN 0 AND 100", name="probabilidade_chuva_pct"
        ),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    terminal_id: Mapped[int] = mapped_column(ForeignKey("terminal.id", ondelete="CASCADE"))
    data: Mapped[date] = mapped_column(Date)
    classificacao: Mapped[ClassificacaoCondicao] = mapped_column(
        _enum(ClassificacaoCondicao, "classificacao_condicao")
    )
    chuva_mm: Mapped[Decimal | None] = mapped_column(Numeric(5, 1))
    probabilidade_chuva_pct: Mapped[int | None] = mapped_column(SmallInteger)
    vento_kmh: Mapped[Decimal | None] = mapped_column(Numeric(5, 1))
    rajada_kmh: Mapped[Decimal | None] = mapped_column(Numeric(5, 1))
    mare_max_m: Mapped[Decimal | None] = mapped_column(Numeric(4, 2))
    mare_min_m: Mapped[Decimal | None] = mapped_column(Numeric(4, 2))
    # Preamares e baixa-mares do dia, na hora local do terminal:
    # [{"tipo": "alta" | "baixa", "hora": "HH:MM", "altura_m": 3.2}]
    mares: Mapped[list[dict] | None] = mapped_column(JSONB)
    # Estação da tábua que gerou as marés ("Ilha do Mosqueiro" para o Camará); null sem maré.
    mare_estacao: Mapped[str | None] = mapped_column(String(80))
    resumo: Mapped[str | None] = mapped_column(Text)
    calculado_em: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )

    terminal: Mapped[Terminal] = relationship()
