# Local de atendimento por QR code

Desenho aprovado pelo usuário: consultórios funcionam nas academias. As lojas de produtos naturais ainda não têm local e oferecerão apenas atendimento on-line enquanto essa situação persistir.

## Comportamento

- QR de academia: título “Agende um horário para ser atendido na [nome]”; descrição presencial com “Consultório”, nome e endereço cadastrado. Substituir o aviso “Parceiro … desconto aplicado” pela informação de atendimento.
- QR das lojas parceiro-03 e parceiro-04: título de agendamento on-line, Zoom e somente modalidade on-line. Cadastrar os códigos com nomes provisórios por tipo/bairro e sem inventar endereço.
- Todos os links: descrição “Escolha o plano, defina como quer ser atendido (presencial ou on-line) e selecione o melhor horário para sua rotina.”
- Tela de horários, confirmação da reserva, ambos os e-mails, links de WhatsApp e Google Calendar: presencial mostra consultório na academia e endereço; on-line mostra plataforma Zoom. Origem/indicação continua independente do local real do slot.
- Fluxo genérico sem QR preserva o comportamento existente; quando um registro antigo não possui academia/endereço, mostrar informação a confirmar, sem inventar local.
- Acrescentar configuração in_person_enabled no cadastro de parceiros, com padrão true para cadastros existentes. As duas lojas ficam false. Bloquear presencial na interface, API e função transacional de reserva.
- Grade on-line existente venceu: renovar a janela de 60 dias usando os horários históricos cadastrados (segunda a sexta: 9,10,11,13,14,15,16,17,18; sábado:11,12), sem alterar reservas. Essa decisão mantém os links on-line efetivamente agendáveis.

## Execução

Implementação na sessão atual, testes de regressão e publicação pelo fluxo GitHub main → Hostinger já autorizado no chat. Preservar arquivos e alterações alheios. Não gerar reuniões Zoom, pagamentos ou mensagens reais para testes.
