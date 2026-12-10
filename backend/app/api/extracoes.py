from fastapi import APIRouter

from app import models, schemas
from app.config import settings
from app.contribuicoes import reconhecer_destino
from app.deps import SessaoDep
from app.erros import indisponivel, nao_encontrado
from app.extracao import ErroExtrator, obter_extrator
from app.models import normalizar_dias

router = APIRouter(prefix="/extracoes", tags=["extração"])


@router.post("")
def extrair_horarios(session: SessaoDep, entrada: schemas.ExtracaoEntrada) -> schemas.ExtracaoResposta:
    """Estrutura o texto do OCR para a tela de revisão. Não grava nada."""
    terminal = session.get(models.Terminal, entrada.terminal_id)
    if terminal is None:
        raise nao_encontrado(f"Terminal {entrada.terminal_id} não existe.")
    try:
        extracao = obter_extrator(settings.extracao_provedor).extrair(entrada.texto_ocr)
    except ErroExtrator as exc:
        raise indisponivel(str(exc)) from exc
    itens = []
    for item in extracao.itens:
        destino = reconhecer_destino(session, item.destino_texto, terminal)
        itens.append(
            schemas.ExtracaoItem(
                destino_texto=item.destino_texto,
                destino_id=destino.id if destino else None,
                hora_saida=item.hora_saida,
                # Qualquer extrator (inclusive um LLM) sai no formato do contrato.
                dias_semana=normalizar_dias(item.dias_semana),
                embarcacao_texto=item.embarcacao_texto,
                preco_centavos=item.preco_centavos,
            )
        )
    return schemas.ExtracaoResposta(itens=itens, avisos=extracao.avisos)
