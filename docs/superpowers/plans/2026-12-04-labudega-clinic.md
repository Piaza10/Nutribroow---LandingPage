# Consultório Labudega Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Identificar as duas lojas e disponibilizar seu consultório compartilhado com o endereço real em todos os canais.

**Architecture:** Referência opcional `partner_academies.in_person_academy_id` para uma unidade física canônica. As RPCs resolvem a agenda física e mantêm a loja em `reservations.academy_id`; os canais continuam usando a unidade do slot. API retorna `inPersonLocation` quando houver encaminhamento.

**Tech Stack:** Postgres/Supabase, Edge Functions TypeScript, React/Vite.

**Spec:** `docs/superpowers/specs/2026-12-04-labudega-clinic-design.md`.

## Global Constraints
- Preservar URLs, preços, consentimentos e indicações opcionais.
- Endereço: Rua Campo Grande, nº 1014, Sala 526 – Campo Grande, Rio de Janeiro - RJ, CEP 23080-000.
- Não reservar nem enviar mensagens reais durante a validação; fixtures SQL com rollback.
- Usar somente os horários já cadastrados do consultório, preservando os IDs dos slots.

## Review Focus
- Loja de origem difere da unidade física; ambos precisam ser preservados.
- As duas lojas compartilham os mesmos slots e bloqueios de conflito.
- Não permitir usar outra academia ou unidade desativada numa reserva física.
- Preservar on-line e as agendas existentes, incluindo YouFit.
- Endereço do slot chega à confirmação, e-mail, WhatsApp e calendário.

### Task 1: Relação e roteamento da agenda
- [ ] Criar verificação SQL transacional para duas origens, um consultório, conflito compartilhado e payloads de confirmação.
- [ ] Criar migração para referência opcional e resolver vínculo nas RPCs existentes sem mudar concessões de acesso.
- [ ] Cadastrar nomes/endereço e vincular os mesmos slots futuros já cadastrados.
- [ ] Executar a verificação com rollback e conferir segurança.

### Task 2: Identificação e local nas telas/API
- [ ] Testar as duas lojas com local compartilhado sem confundir nome da loja com nome do consultório.
- [ ] API retorna local opcional e usa esse local na reserva; frontend usa o local, mostra origem e abre no agendamento.
- [ ] Rodar testes frontend, Edge Functions, lint, compilação e checagem TypeScript.

### Task 3: Publicação e revisão
- [ ] Revisar alterações e preservar arquivos alheios.
- [ ] Aplicar banco, publicar API com UTF-8 íntegro e publicar frontend.
- [ ] Conferir os dois QR codes em produção, nomes, endereço, on-line e presencial até o formulário.
- [ ] Documentar qualquer pendência de horários, sem afirmar conclusão antes da verificação.
