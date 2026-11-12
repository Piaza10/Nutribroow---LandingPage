# E-mails transacionais de confirmação — Design

## Intenção

Enviar confirmação completa ao paciente e uma notificação operacional independente ao nutricionista após o pagamento aprovado, com CTA de WhatsApp seguro e contextual.

## Objetivos

- Enviar dois e-mails distintos via Resend: paciente e profissional.
- Incluir nome, e-mail, telefone, nascimento, idade, unidade, modalidade, data/hora, duração e identificador interno da reserva.
- Gerar link `wa.me` com o número configurado em `NUTRITIONIST_WHATSAPP` e mensagem URL-encoded com o resumo do agendamento.
- Registrar a confirmação somente quando os dois disparos terminarem com sucesso e impedir duplicidade por destinatário.

## Abordagens consideradas

1. **Dois envios independentes — escolhida.** Templates e idempotência separados para paciente e profissional; permite rastreio e linguagem adequada a cada público.
2. **E-mail único com cópia.** Descartada por misturar a comunicação do paciente com a operacional e dificultar reenvios.

## Componentes

- A RPC `claim_confirmation_email_payload` retorna os campos completos do paciente, reserva, unidade e horário apenas à Edge Function autenticada.
- Um helper TypeScript cria o link de WhatsApp com `encodeURIComponent`, normalizando o telefone configurado para dígitos e prefixo `55`.
- `sendConfirmationEmail` envia o template do paciente e o template do profissional, usando chaves de idempotência específicas por reserva e destinatário.
- Os testes cobrem dados completos, dois destinatários, codificação do CTA, ausência de dados não escapados no HTML, falha parcial e repetição de webhook.

## Segurança

- `CLINIC_NOTIFICATION_EMAIL` e `NUTRITIONIST_WHATSAPP` são secrets de Edge Function; não entram no frontend ou Git.
- Os dados pessoais são enviados somente ao paciente e ao profissional configurado.
- O HTML escapa valores preenchidos pelo paciente; logs não incluem payload ou secrets.

## Verificação

- Teste unitário valida os dois requests ao Resend, destinatários, payload completo e link WhatsApp codificado.
- Teste de integração do webhook confirma a transição da notificação e não duplica os disparos.
