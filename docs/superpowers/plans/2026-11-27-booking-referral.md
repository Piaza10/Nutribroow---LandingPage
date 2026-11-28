# Indicação no agendamento — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Registrar a indicação opcional e propagá-la às confirmações do paciente e nutricionista.
**Architecture:** Dois campos `referrerName` e `referrerAcademy` no formulário/API; colunas `referrer_name` e `referrer_academy` na reserva. Salvar na mesma transação da reserva e reutilizar nas mensagens e no calendário.
**Tech Stack:** React, Zod, TypeScript, Postgres e Supabase Edge Functions.
**Spec:** `docs/superpowers/specs/2026-11-27-booking-referral-design.md`

## Global Constraints

- Rótulos “Indicado por:” e “Academia:”; ambos opcionais e independentes, máximo de 120 caracteres.
- Academia declarada independente do QR code e da unidade de atendimento.
- Reservas antigas e clientes antigos sem novos campos continuam funcionando.
- As mensagens de WhatsApp seguem sendo links preparados para o usuário enviar.

## Review Focus

- Omissão, espaço em branco e somente um dos campos: nenhuma indicação obrigatória.
- Dados inválidos/longos: rejeitar antes de criar a reserva.
- HTML e caracteres especiais: escapar HTML e codificar URLs sem perder os textos.
- Reserva concorrente e rollback: indicação persistida atomicamente com a reserva.
- Todos os destinos: página, dois e-mails, WhatsApp de e-mail e pós-pagamento, Calendar.

### Task 1: Formulário e transporte

**Files:** `frontend/src/booking/{types,validation,demo-gateway}.ts`, `frontend/src/App.tsx`, testes existentes.
**Interfaces:** campos opcionais `referrerName?: string | null`, `referrerAcademy?: string | null`; confirmação da reserva retorna os valores salvos.
- [x] Escrever testes para campos opcionais, limites e envio pelo formulário; executar e observar falha.
- [x] Adicionar rótulos aprovados, indicação de opcionalidade, validação e resumo da indicação na confirmação.
- [x] Executar testes do frontend, typecheck e build; resultado esperado: aprovação.

### Task 2: Persistência e confirmação pública

**Files:** nova migration; `supabase/functions/public-booking/index.ts`; módulo compartilhado `referral.ts` e testes.
**Interfaces:** colunas nulas `referrer_name`, `referrer_academy`; nova assinatura de reserva com os dois parâmetros opcionais no final, sem sobrecarga ambígua; retorno da reserva inclui indicação.
- [x] Criar testes do normalizador/formatador: omissão, vazios, limites, tipo inválido e URL de WhatsApp; observar falha.
- [x] Implementar validação na API e banco, persistência atômica e leitura no retorno do pagamento.
- [x] Verificar em transação com rollback: reserva com e sem indicação, tipo inválido, comprimento inválido e concorrência existente preservada.

### Task 3: E-mails e Calendar

**Files:** `_shared/{resend,google-calendar}.ts`, `mercado-pago-webhook/{index,confirmation-email}.ts`, seus testes e migration dos payloads.
**Interfaces:** payloads adicionam `referrer_name` e `referrer_academy`; formatadores consomem os campos opcionais e apresentam “Não informado” se ausentes.
- [x] Escrever testes de propagação e escape de conteúdo nos dois destinatários, links de WhatsApp e calendário; observar falha.
- [x] Implementar os campos nos payloads e formatadores, preservando permissões e idempotência.
- [x] Executar testes, revisar o conjunto e preparar migração/deploy; publicar apenas o que estiver autorizado e disponível.

## Execution

Executar na sessão atual; preservar todas as alterações anteriores do usuário. Sem commits ou push de alterações não solicitados. Registrar verificações e limitações no ledger e na entrega.
