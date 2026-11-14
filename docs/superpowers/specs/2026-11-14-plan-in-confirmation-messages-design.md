# Plano nas mensagens de confirmação — Design

## Intenção

Exibir o tipo de plano escolhido pelo paciente nas mensagens transacionais enviadas ao paciente e ao nutricionista, além do resumo pré-preenchido no WhatsApp.

## Escopo

- A fonte de verdade continua sendo `reservation_payments.plan_code`.
- A RPC de confirmação inclui `plan_code` no payload privado da Edge Function.
- Um helper único converte o código em texto legível: `Consulta Mensal (30 dias)` ou `Consulta Trimestral (90 dias)`.
- E-mails HTML/texto e a mensagem `wa.me` incluem `Plano de acompanhamento: <texto>`.

## Fora de escopo

- Não criar coluna nova nem alterar checkout, preços ou seleção de planos.
- Não alterar o destinatário profissional nem o fluxo de supressão do Resend.

## Abordagens

1. **Derivar o texto a partir de `plan_code` — escolhida.** Evita informação duplicada e mantém e-mail/WhatsApp consistentes com o pagamento registrado.
2. Persistir o período como coluna independente. Descartada porque replica uma regra já definida pelo plano e pode divergir.

## Resend

O envio anterior ao profissional foi bloqueado pelo Resend porque `agustocesarnutri@gmail.com` estava na lista de supressão após hard bounce. O endereço foi confirmado e a supressão foi removida pelo usuário; o próximo teste deve aparecer como `Delivered` no Resend.

## Verificação

- Testes do webhook verificam o encaminhamento de `plan_code`.
- Testes do Resend verificam plano nos dois e-mails e no texto URL-encoded do WhatsApp.
