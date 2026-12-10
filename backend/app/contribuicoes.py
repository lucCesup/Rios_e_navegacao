"""Contribuições de passageiros: envio, confirmação e aplicação nos horários.

Regra aprovada no contrato (docs/api-contract.md, seção Contribuições): com 2 confirmações
de outros aparelhos, a contribuição fica confirmada e cada item com destino reconhecido é
aplicado na rota origem -> destino, sem duplicar horários.
"""

import re
from collections.abc import Sequence

from sqlalchemy import func, select
from sqlalchemy.orm import Session, selectinload

from app import models, schemas
from app.consultas import sem_acento
from app.erros import ErroApi, conflito, nao_encontrado

CONFIRMACOES_NECESSARIAS = 2

# Prefixos que não ajudam a reconhecer o nome escrito no quadro.
_PREFIXOS_TERMINAL = re.compile(
    r"^(terminal hidroviario|terminal|porto|trapiche|cais)( d[aeo]s?)?\s+"
)
_PREFIXOS_EMBARCACAO = re.compile(r"^(lancha|expresso|ferry|balsa|barco|n/m|b/m)\s+")


def _chave(texto: str, prefixos: re.Pattern[str]) -> str:
    return prefixos.sub("", " ".join(sem_acento(texto).split()))


def _reconhecer(texto: str | None, candidatos: Sequence, nomes, prefixos: re.Pattern[str]):
    """O único candidato cujo nome (ou outro nome dado por `nomes`) bate com o texto."""
    if not texto:
        return None
    alvo = _chave(texto, prefixos)
    achados = [c for c in candidatos if alvo in {_chave(n, prefixos) for n in nomes(c)}]
    return achados[0] if len(achados) == 1 else None


def reconhecer_destino(
    session: Session, texto: str, origem: models.Terminal
) -> models.Terminal | None:
    """'CAMARÁ' -> Porto de Camará. Também aceita a cidade, se só um terminal estiver nela."""
    terminais = [t for t in session.scalars(select(models.Terminal)) if t.id != origem.id]
    por_nome = _reconhecer(texto, terminais, lambda t: [t.nome], _PREFIXOS_TERMINAL)
    return por_nome or _reconhecer(texto, terminais, lambda t: [t.cidade], _PREFIXOS_TERMINAL)


def reconhecer_embarcacao(session: Session, texto: str | None) -> models.Embarcacao | None:
    embarcacoes = session.scalars(select(models.Embarcacao)).all()
    return _reconhecer(texto, embarcacoes, lambda e: [e.nome], _PREFIXOS_EMBARCACAO)


def para_api(contribuicao: models.Contribuicao, dispositivo: str | None) -> schemas.Contribuicao:
    confirmaram = {c.dispositivo_id for c in contribuicao.confirmacoes}
    return schemas.Contribuicao(
        id=contribuicao.id,
        terminal=schemas.TerminalResumo.model_validate(contribuicao.terminal),
        metodo_extracao=contribuicao.metodo_extracao,
        status=contribuicao.status,
        enviada_em=contribuicao.enviada_em,
        confirmacoes=len(confirmaram),
        confirmacoes_necessarias=CONFIRMACOES_NECESSARIAS,
        minha=dispositivo is not None and contribuicao.dispositivo_id == dispositivo,
        ja_confirmei=dispositivo is not None and dispositivo in confirmaram,
        itens=[schemas.ContribuicaoItem.model_validate(i) for i in contribuicao.itens],
    )


def _carregar():
    return (
        selectinload(models.Contribuicao.terminal),
        selectinload(models.Contribuicao.itens).selectinload(models.ContribuicaoItem.destino),
        selectinload(models.Contribuicao.confirmacoes),
    )


def obter(session: Session, contribuicao_id: int, *, travar: bool = False) -> models.Contribuicao:
    consulta = select(models.Contribuicao).options(*_carregar()).filter_by(id=contribuicao_id)
    if travar:
        # Duas confirmações ao mesmo tempo não podem aplicar a contribuição duas vezes.
        consulta = consulta.with_for_update(of=models.Contribuicao)
    contribuicao = session.scalar(consulta)
    if contribuicao is None:
        raise nao_encontrado(f"Contribuição {contribuicao_id} não existe.")
    return contribuicao


def listar(
    session: Session, terminal_id: int | None, status: models.StatusContribuicao
) -> list[models.Contribuicao]:
    consulta = (
        select(models.Contribuicao)
        .options(*_carregar())
        .where(models.Contribuicao.status == status)
        .order_by(models.Contribuicao.enviada_em.desc(), models.Contribuicao.id.desc())
    )
    if terminal_id is not None:
        if session.get(models.Terminal, terminal_id) is None:
            raise nao_encontrado(f"Terminal {terminal_id} não existe.")
        consulta = consulta.where(models.Contribuicao.terminal_id == terminal_id)
    return list(session.scalars(consulta))


def criar(
    session: Session, entrada: schemas.ContribuicaoEntrada, dispositivo: str
) -> models.Contribuicao:
    terminal = session.get(models.Terminal, entrada.terminal_id)
    if terminal is None:
        raise nao_encontrado(f"Terminal {entrada.terminal_id} não existe.")
    itens = []
    for i, item in enumerate(entrada.itens):
        if item.destino_id == terminal.id:
            raise ErroApi(
                422,
                "validacao",
                "O destino não pode ser o próprio terminal da contribuição.",
                [{"campo": f"itens[{i}].destino_id", "mensagem": "destino igual à origem"}],
            )
        if item.destino_id is not None:
            destino = session.get(models.Terminal, item.destino_id)
            if destino is None:
                raise nao_encontrado(f"itens[{i}]: terminal de destino {item.destino_id} não existe.")
        else:
            destino = reconhecer_destino(session, item.destino_texto, terminal)
        itens.append(
            models.ContribuicaoItem(
                destino_texto=item.destino_texto,
                destino=destino,
                hora_saida=item.hora_saida,
                dias_semana=item.dias_semana,
                embarcacao_texto=item.embarcacao_texto,
                preco_centavos=item.preco_centavos,
            )
        )
    contribuicao = models.Contribuicao(
        terminal=terminal,
        dispositivo_id=dispositivo,
        metodo_extracao=entrada.metodo_extracao,
        texto_ocr=entrada.texto_ocr,
        itens=itens,
    )
    session.add(contribuicao)
    session.flush()
    return obter(session, contribuicao.id)


def confirmar(session: Session, contribuicao_id: int, dispositivo: str) -> models.Contribuicao:
    contribuicao = obter(session, contribuicao_id, travar=True)
    if contribuicao.dispositivo_id == dispositivo:
        raise conflito("O autor não pode confirmar a própria contribuição.")
    if contribuicao.status is not models.StatusContribuicao.PENDENTE:
        raise conflito(f"A contribuição está {contribuicao.status.value}, não pendente.")
    if any(c.dispositivo_id == dispositivo for c in contribuicao.confirmacoes):
        raise conflito("Este aparelho já confirmou esta contribuição.")

    contribuicao.confirmacoes.append(models.Confirmacao(dispositivo_id=dispositivo))
    if len(contribuicao.confirmacoes) >= CONFIRMACOES_NECESSARIAS:
        contribuicao.status = models.StatusContribuicao.CONFIRMADA
        contribuicao.revisada_em = func.now()
        for item in contribuicao.itens:
            aplicar_item(session, contribuicao, item)
    session.flush()
    session.expire(contribuicao)
    return obter(session, contribuicao.id)


def aplicar_item(
    session: Session, contribuicao: models.Contribuicao, item: models.ContribuicaoItem
) -> models.Horario | None:
    """Leva um item confirmado para os horários. Devolve o horário criado ou atualizado."""
    if item.destino_id is None or item.destino_id == contribuicao.terminal_id:
        # Destino não reconhecido (ou igual à origem, que o POST já recusa): fica só na contribuição.
        return None
    rota = session.scalar(
        select(models.Rota).filter_by(origem_id=contribuicao.terminal_id, destino_id=item.destino_id)
    )
    if rota is None:
        rota = models.Rota(origem_id=contribuicao.terminal_id, destino_id=item.destino_id)
        session.add(rota)
        session.flush()

    embarcacao = reconhecer_embarcacao(session, item.embarcacao_texto)
    mesma_saida = select(models.Horario).where(
        models.Horario.rota_id == rota.id,
        models.Horario.ativo,
        models.Horario.hora_saida == item.hora_saida,
        models.Horario.dias_semana == item.dias_semana,
    )
    if embarcacao is not None:
        mesma_saida = mesma_saida.where(models.Horario.embarcacao_id == embarcacao.id)
    existente = session.scalars(mesma_saida.order_by(models.Horario.id)).first()
    if existente is not None:
        existente.atualizado_em = func.now()
        session.flush()
        return existente

    horario = models.Horario(
        rota=rota,
        embarcacao=embarcacao,
        hora_saida=item.hora_saida,
        dias_semana=item.dias_semana,
        preco_centavos=item.preco_centavos,
        fonte=models.FonteHorario.CONTRIBUICAO,
        contribuicao=contribuicao,
    )
    session.add(horario)
    session.flush()
    return horario
