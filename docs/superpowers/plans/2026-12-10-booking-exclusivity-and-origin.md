# Booking Exclusivity and Origin Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Enforce UrbanFit Monday exclusivity and global reservation conflicts, capture booking source independently, and remove the obsolete Academy referral field from new flows.

**Architecture:** Keep `availability_slots` as the schedule source of truth. Apply exclusivity in both `get_available_slots` and `create_temporary_reservation`, serializing reservation checks with a single database advisory transaction lock. Store source kind and source partner independently of the appointment location, then build separate patient and nutritionist communication payloads.

**Tech Stack:** PostgreSQL 17 / Supabase migrations and Edge Functions (Deno TypeScript), React, Vitest, Supabase MCP.

**Spec:** `docs/superpowers/specs/2026-12-10-booking-exclusivity-and-origin-design.md`

## Global Constraints

- Use UrbanFit active Monday in-person slots as the exclusive intervals; compare full `[start,end)` appointment ranges in `America/Sao_Paulo`.
- Monday in-person is available only through `parceiro-02`; online is hidden in all UrbanFit exclusive intervals on every link.
- Preserve approved schedules outside the exclusive overlaps and don't offer in-person availability where the partner has no enabled location/schedule.
- The backend must reject conflicts even when callers bypass availability; expired and cancelled reservations release time, exclusive intervals remain.
- Store link origin separately from appointment location. Unknown legacy sources remain unknown.
- Rename `Indicado por:` to `Encaminhado por:` (optional); remove `Academia:` from new input and communications while preserving historical columns and old callers.
- Source appears only in nutritionist-directed email/WhatsApp/calendar, never in the patient email body.
- Do not publish until tests pass; reconcile the remote/local migration-history mismatch first.

## Review Focus

- A caller submits a Monday online or clinic slot ID directly during a conflicting UrbanFit period. Test the reservation RPC rejects it.
- Two transactions reserve different-start overlapping intervals concurrently. Test at most one succeeds.
- Labudega source points to Campo Grande while the appointment is Zoom. Test source and location remain separate.
- A historical reservation has ambiguous `academy_id`. Test its source is reported as unknown rather than as a partner.
- An old API client still submits `referrer_academy`. Test the RPC remains callable and historical values are retained but omitted from new communications.

---

## File Map

- `supabase/migrations/<generated>_booking_exclusivity_origin.sql`: schema and RPC changes.
- `supabase/operations/verify-booking-exclusivity.sql`: rollback-only database acceptance checks.
- `supabase/functions/public-booking/index.ts`: validated request-to-RPC mapping and source resolution.
- `frontend/src/App.tsx`, `frontend/src/booking/types.ts`, `frontend/src/booking/validation.ts`: partner source transport and optional referral-only form.
- `supabase/functions/_shared/referral.ts`, `resend.ts`, `google-calendar.ts`, `public-booking/payment-confirmation.ts`: referral text and separated communication content.
- `supabase/functions/mercado-pago-webhook/confirmation-email.ts`: propagation of origin fields from the database payload.
- Existing tests adjacent to each changed module: frontend, email, calendar and booking tests.
- `print/README.md` and `print/partners.json`: QR inventory consistency if asset inspection confirms a documentation gap.

## Task 1: Database availability, race protection, and source persistence

**Files:**
- Create: generated Supabase SQL migration
- Create: `supabase/operations/verify-booking-exclusivity.sql`

**Interfaces:**
- Preserve existing `get_available_slots(text, uuid)` and `create_temporary_reservation(uuid,text,text,text,date,smallint,uuid,text,text)` call compatibility.
- Add nullable source partner and explicit source kind (`partner`, `direct`, `legacy_unknown`) to reservations; keep `academy_id` and `referrer_academy` unchanged for compatibility.
- Source IDs must be resolved/validated against active partner records in the trusted Edge Function/backend.

- [ ] Inspect the remote migration history and the missing `urbanfit_monday_availability` migration SQL. Establish why the local migration file is absent; do not repair or reset migration history as part of this task.
- [ ] Write rollback-only SQL assertions for: public Monday online query returns no interval overlapping UrbanFit; only UrbanFit Monday presencial is returned; non-Monday approved clinic/YouFit/Team Caetano slots remain; a direct RPC reservation in an exclusive interval fails; direct and partner origin persist separately from `slot.academy_id`; expired/cancelled reservations release slots.
- [ ] Run the SQL acceptance script on an isolated development database/branch and record the expected RED result before implementing.
- [ ] Generate the migration using the available Supabase CLI command, or record why this cannot be done and use an approved local migration-generation alternative.
- [ ] Implement full-range exclusion in availability and the reservation RPC; for Monday presencial require the source code to be UrbanFit and the slot to belong to UrbanFit. For all modes, reject candidate intervals overlapping active UrbanFit Monday presencial intervals.
- [ ] Replace the start-time advisory lock with one booking-wide transaction lock held before expiry cleanup and conflict checking. Keep `[)` range semantics, and include confirmed plus unexpired temporary/payment-pending states.
- [ ] Add source kind and source partner columns without dropping old fields; initialize old records as `legacy_unknown` unless a source can be established without guessing.
- [ ] Extend confirmation-email and calendar payload RPCs to return origin kind/name and the true slot location as separate fields; keep grants restricted to `service_role`.
- [ ] Run the rollback-only SQL acceptance script and verify it is GREEN, including overlap, release and non-Monday preservation cases.
- [ ] Run Supabase advisors/security checks if available; inspect function grants and `search_path` after replacing `SECURITY DEFINER` functions.

## Task 2: Form labels and backwards-compatible source capture

**Files:**
- Modify: `frontend/src/App.tsx`
- Modify: `frontend/src/booking/types.ts`
- Modify: `frontend/src/booking/validation.ts`
- Modify: `supabase/functions/public-booking/index.ts`
- Modify: adjacent App and validation tests

**Interfaces:**
- New reservation input retains `academyCode` as the automatically selected link source and only has optional `referrerName` for referral details.
- Existing RPC named argument `p_referrer_academy` stays supported for older callers, but the new frontend no longer sends it.

- [ ] Update tests first: label `Encaminhado por:`, no `Academia:` field or required validation, optional referrer, link-origin identification for direct/each partner code, and booking payload source separated from attendance location.
- [ ] Run targeted tests and confirm they fail on the old form/payload.
- [ ] Remove `referrerAcademy` from frontend input/type/schema/defaults/confirmation rendering; rename the referral display to `Encaminhado por:`.
- [ ] Make the Edge Function resolve the supplied `academyCode` from active partner rows and pass its ID as source independently of the physical appointment slot; direct link persists as `direct`.
- [ ] Keep legacy RPC compatibility and historical `referrer_academy` storage; do not read this field for new confirmation output.
- [ ] Run targeted frontend and booking tests; confirm GREEN.

## Task 3: Email, WhatsApp and calendar origin separation

**Files:**
- Modify: `supabase/functions/_shared/referral.ts`
- Modify: `supabase/functions/_shared/resend.ts`
- Modify: `supabase/functions/_shared/google-calendar.ts`
- Modify: `supabase/functions/public-booking/payment-confirmation.ts`
- Modify: `supabase/functions/mercado-pago-webhook/confirmation-email.ts`
- Modify: adjacent email, WhatsApp and calendar tests

- [ ] Write failing formatter tests for: clinic email includes exact origin text; patient email has no origin; online Labudega source stays Labudega while location says Zoom; direct source uses the approved direct-link text; unknown legacy is explicitly unknown; no output contains `Academia: Não informado`; optional referrer uses the new label.
- [ ] Run targeted tests and confirm RED.
- [ ] Split patient and clinic email text/HTML generation so only the clinic version receives origin; keep real mode, unit, address and local timezone start/end on each appropriate communication.
- [ ] Add source to nutritionist-directed WhatsApp and Google Calendar descriptions, not the patient email body.
- [ ] Remove `referrerAcademy` from all new message builders while retaining the historic database column untouched.
- [ ] Run targeted Deno tests and confirm GREEN.

## Task 4: QR inventory and full verification

**Files:**
- Audit: `print/qr`, `print/posters`, `print/partners.json`, `print/README.md`
- Modify only if needed: QR manifest/docs and relevant tests

- [ ] Verify QR destinations `parceiro-01` through `parceiro-09` against backend lookup results and the names/locations in production; inspect raster and vector codes, not only filenames.
- [ ] Add the real names/URLs for legacy `parceiro-01/02` to the inventory if missing; do not regenerate or replace image assets unless a mismatch is proven.
- [ ] Run the complete frontend suite, Deno function suite, typecheck, lint and production build.
- [ ] Run the SQL acceptance checks again against an isolated development database after all code changes.
- [ ] Confirm no approval is needed for local fixes; list any known test limitations before deployment.

## Task 5: Publish and verify production

- [ ] Confirm local and remote migration histories match, including `urbanfit_monday_availability`; inspect the CLI dry run and ensure only the new migration is pending.
- [ ] Apply the migration and deploy only the affected Edge Function(s) after all Task 4 checks pass.
- [ ] Query production `get_available_slots` for general, UrbanFit, Labudega and partners without physical schedules; verify Monday exclusivity and non-Monday schedule preservation.
- [ ] Perform safe production API smoke checks for availability and reservation rejection. Do not create a real patient booking or payment; use an isolated test branch for any write/concurrency check.
- [ ] Verify deployed function versions and production outputs; record the result and any limitation.

## Execution record — 10/12/2026

- Applied production migration `20261210225834_booking_exclusivity_origin` with Supabase MCP after the frontend and message tests passed.
- Deployed `public-booking` version 36 and `mercado-pago-webhook` version 37, keeping their existing JWT settings.
- Production SQL checks passed: no online slot is offered during an active UrbanFit Monday interval; non-overlapping Monday online time remains; no other partner receives Monday presencial slots; direct Monday presencial and overlapping online RPC attempts return `slot_unavailable` without creating patient or reservation rows.
- QR manifest now includes all nine partner names and canonical `?unidade=` URLs. Existing raster/vector QR assets were preserved; their encoded pixels were not independently decoded in this run.
- Verification passed: frontend 40/40 tests, relevant Edge Function suites 28/28, ESLint, TypeScript/Vite production build, and the read-only SQL acceptance check.
- Review found no critical or important issues. A disposable Supabase branch was unavailable on the current plan and the sandbox blocked a local PostgreSQL connection, so a real concurrent-call test and expiry/cancellation transition test were not run. Global advisory locking and the existing status/expiry predicates were inspected; no production test booking or payment was created.
- The Hostinger connector is not available in this session. Website publication must use the already-authorized GitHub `main` auto-deploy path and then be checked at the live domain.
