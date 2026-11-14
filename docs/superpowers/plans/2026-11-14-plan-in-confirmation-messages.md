# Plano nas Mensagens de Confirmação Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Exibir o plano de acompanhamento escolhido nas confirmações por e-mail e WhatsApp.

**Architecture:** A RPC privada inclui o `plan_code` já salvo em `reservation_payments`. O worker o encaminha ao sender, que usa um helper único para converter o código em texto legível nos templates e no link `wa.me`.

**Tech Stack:** Supabase Postgres/RPC, Edge Functions Deno/TypeScript, Resend, Deno tests.

**Spec:** `docs/superpowers/specs/2026-11-14-plan-in-confirmation-messages-design.md`

## Global Constraints

- `reservation_payments.plan_code` é a fonte de verdade; não criar coluna adicional.
- Exibir `Consulta Mensal (30 dias)` ou `Consulta Trimestral (90 dias)` no paciente, profissional e WhatsApp.
- O payload da RPC permanece restrito à Edge Function.
- Não alterar checkout, preço, destinatários ou o fluxo de supressão do Resend.

## Review Focus

- Plano mensal aparece como 30 dias em texto, HTML e WhatsApp.
- Plano trimestral aparece como 90 dias em texto, HTML e WhatsApp.
- Código de plano inesperado não é silenciosamente apresentado como trimestral.
- A ausência do pagamento faz o envio falhar de modo rastreável, sem enviar um período incorreto.
- Valores dinâmicos continuam escapados no HTML e codificados na URL WhatsApp.

---

### Task 1: Propagar o plano pelo payload privado

**Files:**
- Create: `supabase/migrations/<timestamp>_confirmation_email_plan_payload.sql`
- Modify: `supabase/functions/mercado-pago-webhook/confirmation-email.ts`
- Modify: `supabase/functions/mercado-pago-webhook/confirmation-email.test.ts`

**Interfaces:**
- Produces: `claim_confirmation_email_payload(uuid)` com `plan_code text` e `EmailSender` recebendo `planCode: string`.

- [ ] **Step 1: Escrever teste em falha**

Faça o mock retornar `plan_code: 'consulta_mensal'` e exija que `processConfirmationEmail` encaminhe `planCode` ao sender.

- [ ] **Step 2: Executar o teste em falha**

Run: `npx deno test --allow-env --allow-net supabase/functions/mercado-pago-webhook/confirmation-email.test.ts`

Expected: FAIL por ausência de `planCode` no payload do sender.

- [ ] **Step 3: Implementar a migração e o encaminhamento**

Faça join obrigatório com `reservation_payments` e retorne `payment.plan_code`; atualize os tipos e o objeto enviado ao Resend.

- [ ] **Step 4: Executar o teste em sucesso**

Run: `npx deno test --allow-env --allow-net supabase/functions/mercado-pago-webhook/confirmation-email.test.ts`

Expected: PASS.

### Task 2: Renderizar o período em todos os canais

**Files:**
- Modify: `supabase/functions/_shared/resend.ts`
- Modify: `supabase/functions/_shared/resend.test.ts`

**Interfaces:**
- Consumes: `ConfirmationEmailInput.planCode: string`.
- Produces: `formatFollowUpPlan(planCode: string): string`.

- [ ] **Step 1: Escrever testes em falha**

Exija `Consulta Mensal (30 dias)` nos e-mails e no WhatsApp para `consulta_mensal`, e `Consulta Trimestral (90 dias)` para `consulta_trimensal`. Inclua plano inválido como erro explícito.

- [ ] **Step 2: Executar os testes em falha**

Run: `npx deno test --allow-env --allow-net supabase/functions/_shared/resend.test.ts`

Expected: FAIL porque não há período no input/templates.

- [ ] **Step 3: Implementar o helper e os templates**

Mapeie somente os dois códigos aceitos; acrescente `Plano de acompanhamento` ao resumo texto/HTML e ao array da mensagem WhatsApp.

- [ ] **Step 4: Executar os testes em sucesso**

Run: `npx deno test --allow-env --allow-net supabase/functions/_shared/resend.test.ts`

Expected: PASS.

### Task 3: Verificar integração e publicar

**Files:**
- Modify: `supabase/functions/mercado-pago-webhook/README.md`

- [ ] **Step 1: Documentar o conteúdo das confirmações**

Inclua o período de acompanhamento na descrição dos dados enviados ao paciente e profissional.

- [ ] **Step 2: Executar a suíte completa**

Run: `npx deno test --allow-env --allow-net supabase/functions/mercado-pago-webhook/confirmation-email.test.ts supabase/functions/_shared/resend.test.ts`

Expected: PASS.

- [ ] **Step 3: Aplicar migração e implantar webhook**

Aplique a migração e publique a função `mercado-pago-webhook`, preservando seus arquivos compartilhados existentes.

- [ ] **Step 4: Commitar**

```bash
git add supabase/functions supabase/migrations docs/superpowers
git commit -m "feat: include follow-up plan in confirmations"
```

## Self-Review

- A única fonte adicionada é `reservation_payments.plan_code`; checkout não é alterado.
- Task 1 produz o campo consumido pela Task 2.
- Testes cobrem os dois códigos, formato de todos os canais, entrada inválida e encaminhamento do webhook.
