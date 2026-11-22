import logging
import sys

from django.apps import AppConfig

logger = logging.getLogger(__name__)


class VizoAppConfig(AppConfig):
    name = 'vizo_app'

    def ready(self):
        """Carrega os dois artefatos do recomendador uma vez por processo.

        Por que aqui e nao na view: carregar custa segundos e recomendar custa
        centesimos (os numeros medidos estao no docstring de
        `recommendationEngine`). Dentro da view, a primeira requisicao de cada
        worker pagaria esse preco por algo imutavel.

        Se as settings de caminho estiverem preenchidas e o carregamento
        falhar, `carregar_modelo_no_startup` levanta `ImproperlyConfigured` e o
        processo **nao sobe** — de proposito. D-64 protege a medicao contra
        falha do recomendador, nao contra um backend que nao sobe.

        Os comandos de gerencia listados em `COMANDOS_QUE_NAO_SERVEM` ficam de
        fora. O motivo e concreto: `entrypoint.sh` roda `migrate` e
        `collectstatic` antes do servidor, e um artefato ausente ali impediria
        aplicar justamente a migracao que conserta o banco. O servidor continua
        falhando alto na subida.
        """
        # Import tardio: no momento em que este modulo e lido, o registro de
        # apps do Django ainda nao esta pronto, e `recommendationEngine`
        # importa `django.conf.settings`.
        from vizo_app.recommendationEngine import (
            COMANDOS_QUE_NAO_SERVEM,
            carregar_modelo_no_startup,
        )

        comando = sys.argv[1] if len(sys.argv) > 1 else ''
        if comando in COMANDOS_QUE_NAO_SERVEM:
            logger.info(
                "vizo_app.ready(): comando '%s' nao atende requisicao, "
                "recomendador nao carregado.",
                comando,
            )
            return

        carregar_modelo_no_startup()
