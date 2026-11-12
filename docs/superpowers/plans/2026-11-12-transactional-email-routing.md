# Transactional Email Routing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Enviar confirmações completas e idempotentes ao paciente e ao profissional, com CTA dinâmico de WhatsApp.

**Architecture:** A RPC de confirmação fornece o contexto completo apenas à Edge Function. O helper Resend gera dois payloads independentes, com chaves de idempotência distintas, e cria o link de WhatsApp no backend a partir do secret `NUTRITIONIST_WHATSAPP`.

**Tech Stack:** Supabase Postgres/RPC, Edge Functions Deno/TypeScript, Resend, Deno tests.

**Spec:** `docs/superpowers/specs/2026-11-12-transactional-email-routing-design.md`

## Global Constraints

- Enviar dados completos somente ao paciente e a `CLINIC_NOTIFICATION_EMAIL`.
- Manter `NUTRITIONIST_WHATSAPP` e `CLINIC_NOTIFICATION_EMAIL` exclusivamente como secrets.
- Escapar valores variáveis no HTML e URL-encodar a mensagem WhatsApp com `encodeURIComponent`.
- Usar chaves de idempotência separadas por reserva e destinatário.
- Não registrar dados do paciente ou secrets em logs.

## Review Focus

- Número com ou sem prefixo 55 gera URL `wa.me` válida.
- Caracteres especiais do nome não quebram HTML ou a mensagem WhatsApp.
- Falha no segundo disparo não marca a notificação como enviada.
- Reentrega do webhook não envia nenhum dos dois e-mails novamente.
- Payload da RPC não expõe dados a papéis públicos.

---

### Task 1: Payload completo de confirmação

**Files:**
- Create: `supabase/migrations/<timestamp>_confirmation_email_full_payload.sql`
- Modify: `supabase/functions/mercado-pago-webhook/confirmation-email.test.ts`

**Interfaces:**
- Produces: `claim_confirmation_email_payload(uuid)` retornando telefone, nascimento, idade, unidade, modalidade e horário junto aos campos existentes.

- [ ] **Step 1: Escrever teste em falha para o payload completo**

Faça o mock da RPC retornar `patient_phone`, `patient_birth_date`, `patient_age` e `unit_name`; o teste deve exigir que `processConfirmationEmail` encaminhe todos ao sender.

- [ ] **Step 2: Executar teste em falha**

Run: `npx deno test --allow-env --allow-net supabase/functions/mercado-pago-webhook/confirmation-email.test.ts`

Expected: FAIL por campos ausentes na interface/payload.

- [ ] **Step 3: Implementar migração e tipos**

Atualize a RPC para unir `patients`, `availability_slots` e `partner_academies`, retornando todos os campos necessários apenas sob a função `SECURITY DEFINER`; atualize `ConfirmationPayload` e `EmailSender`.

- [ ] **Step 4: Executar teste em sucesso e commit**

Run: `npx deno test --allow-env --allow-net supabase/functions/mercado-pago-webhook/confirmation-email.test.ts`

Expected: PASS.

### Task 2: Templates duplos e CTA WhatsApp

**Files:**
- Modify: `supabase/functions/_shared/resend.ts`
- Modify: `supabase/functions/_shared/resend.test.ts`

**Interfaces:**
- Produces: `createWhatsAppConfirmationLink(input) -> string` e `sendConfirmationEmail(input) -> { id: string }` após dois envios Resend.

- [ ] **Step 1: Escrever testes em falha**

Teste dois POSTs para o Resend: paciente e profissional; exija todos os dados no template, link WhatsApp com telefone normalizado e mensagem codificada, HTML escapado e chaves `patient`/`clinic` distintas.

- [ ] **Step 2: Executar teste em falha**

Run: `npx deno test --allow-env --allow-net supabase/functions/_shared/resend.test.ts`

Expected: FAIL porque o helper e os dois payloads ainda não cobrem o contrato.

- [ ] **Step 3: Implementar helpers e templates**

Crie o link com `https://wa.me/<numero>?text=<encodeURIComponent(resumo)>`; envie o paciente e o profissional com templates HTML/texto separados, incluindo todos os campos definidos na especificação.

- [ ] **Step 4: Executar testes em sucesso**

Run: `npx deno test --allow-env --allow-net supabase/functions/_shared/resend.test.ts`

Expected: PASS.

### Task 3: Integração e publicação segura

**Files:**
- Modify: `supabase/functions/mercado-pago-webhook/README.md`
- Modify: `supabase/functions/mercado-pago-webhook/confirmation-email.test.ts`

- [ ] **Step 1: Cobrir falha parcial e repetição**

Adicione testes comprovando que falha de qualquer disparo deixa `p_error` preenchido e que uma RPC sem payload não reenvia nenhuma mensagem.

- [ ] **Step 2: Executar suíte completa**

Run: `npx deno test --allow-env --allow-net supabase/functions/_shared/resend.test.ts supabase/functions/mercado-pago-webhook/confirmation-email.test.ts`

Expected: PASS.

- [ ] **Step 3: Aplicar migração, implantar webhook e configurar secret**

Configure `CLINIC_NOTIFICATION_EMAIL` e `NUTRITIONIST_WHATSAPP` nos secrets do Supabase; aplique a migração e implante o webhook com os arquivos compartilhados atualizados.

- [ ] **Step 4: Commitar**

```bash
git add supabase/functions supabase/migrations docs/superpowers
git commit -m "feat: route full booking confirmations"
```
