# Indicação no agendamento

## Intenção e comportamento

Identificar o profissional e a academia que indicaram o paciente. Na etapa “Seus dados”, adicionar os campos opcionais com rótulos “Indicado por:” e “Academia:”, usando “Academia tal” como exemplo no segundo campo. O usuário escolheu permitir agendamentos sem indicação. Os campos podem ser preenchidos independentemente.

## Abordagens

- Campos obrigatórios: impediria agendamentos de quem chegou sem indicação.
- Dois campos opcionais: escolhida pelo usuário. Permite identificar o profissional e a academia sem impedir o agendamento direto.

## Dados e limites

Salvar os dois textos na própria reserva, para preservar a indicação de cada agendamento. A academia declarada é independente da unidade de atendimento e do parceiro identificado pelo QR code. Os campos ficam inicialmente vazios e são digitados pelo usuário. Decisão de implementação: limitar cada campo a 120 caracteres e remover espaços nas extremidades; conteúdo vazio vira ausência de informação. Validar no formulário, na API e no banco. Reservas antigas continuam válidas com campos ausentes.

## Destinos

Propagar os dois campos para a confirmação exibida na página, e-mails do paciente e do nutricionista (texto e HTML), links de WhatsApp presentes nesses e-mails, mensagem de WhatsApp após o pagamento e descrição do evento no Google Calendar. Quando ausentes, apresentar “Não informado”. Os envios e redirecionamentos continuam seguindo o fluxo de pagamento existente.

## Implementação e verificação

Atualizar formulário e tipos, gravação atômica da reserva, retorno dos dados para confirmação, funções que montam os dados de e-mail e calendário e todos os formatadores das mensagens. Manter compatibilidade com chamadas antigas sem os novos campos e os controles atuais de reserva e pagamento. Testar formulário opcional e preenchido, persistência, caracteres especiais, propagação e ausência de indicação. Validar o frontend e as funções alteradas antes de publicar.

## Situação

Desenho ajustado pelo usuário com os rótulos desejados em 27/11/2026; implementação autorizada pela solicitação original e pelo ajuste.
