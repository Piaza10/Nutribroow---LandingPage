# Attendance Location Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Exibir local/endereço ou Zoom em todo o fluxo, com lojas temporariamente somente on-line.
**Architecture:** Configuração in_person_enabled em parceiros, metadados do local derivados do slot e formatação coerente em telas/mensagens. API e RPC reforçam a restrição das lojas.
**Tech Stack:** React/TypeScript, Supabase/Postgres, Edge Functions e Hostinger Git auto-deploy.
**Spec:** docs/superpowers/specs/2026-11-30-attendance-location-design.md

## Global Constraints

- Não atribuir academia/endereço às lojas sem definição.
- Não confundir origem da indicação com local do atendimento.
- Preservar reservas antigas, desconto e indicações existentes.
- Escapar HTML em e-mails e Calendar; codificar WhatsApp.

## Review Focus

- On-line omite endereço físico, inclusive quando o QR é de uma academia.
- Lojas não conseguem reservar presencial mesmo manipulando a API.
- Registros antigos sem endereço usam informação a confirmar.
- Indicação continua nos dois destinatários e nos dois caminhos de WhatsApp.
- Renovação de horários não duplica slots nem remove reservas.

### Task 1: Telas e modalidade

**Files:** frontend/src/booking/{types,attendance}.ts, frontend/src/App.tsx, testes de App.
**Interfaces:** PartnerAcademy.inPersonEnabled?:boolean; Reservation.unitName?/unitAddress?; formatador de local por modalidade.
- [x] Escrever e executar testes de título/endereço, Zoom e loja sem presencial (RED).
- [x] Implementar cabeçalho, detalhes nas etapas e restrição da modalidade.
- [x] Executar suíte frontend, tipos, lint e build (GREEN).

### Task 2: Cadastro, API e persistência

**Files:** migration gerada pelo CLI, public-booking/index.ts, operação de renovação de slots e teste SQL com rollback.
**Interfaces:** in_person_enabled default true; stores03/04=false; payloads unit_name/unit_address derivados da academia do slot.
- [x] Gerar migration para flags, lojas e payloads; preservar assinatura/permissões das funções existentes.
- [x] Implementar API e bloqueio RPC, retornar metadados para página/WhatsApp.
- [x] Verificar consultas e tentativas de reserva em transação com rollback; renovar os horários existentes de forma idempotente.

### Task 3: Mensagens e publicação

**Files:** _shared/{attendance,resend,google-calendar}.ts, public-booking/payment-confirmation.ts, webhook/confirmation-email.ts e testes.
**Interfaces:** AttendanceFields(unitName?,unitAddress?); attendanceLines(mode,fields).
- [x] Escrever testes para endereço físico, Zoom sem endereço e escape HTML (RED).
- [x] Implementar propagação nos e-mails, WhatsApp e Calendar (GREEN).
- [x] Revisar o conjunto, aplicar migration/Edge Functions, enviar main e verificar bundle público e API.
