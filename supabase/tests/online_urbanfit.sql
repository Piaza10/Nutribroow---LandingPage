-- Run only against a new, empty local database named nutribroow_booking_test.
-- The minimal schema isolates the availability and reservation functions.
\set ON_ERROR_STOP on
do $$ begin
  if current_database() <> 'nutribroow_booking_test' then
    raise exception 'local_test_database_required';
  end if;
end $$;
begin;
create table public.partner_academies (
  id uuid primary key default gen_random_uuid(), code text, name text,
  active boolean, in_person_enabled boolean, in_person_academy_id uuid
);
create table public.availability_slots (
  id uuid primary key default gen_random_uuid(), mode text, academy_id uuid,
  starts_at timestamptz, ends_at timestamptz, active boolean
);
create table public.patients (
  id uuid primary key default gen_random_uuid(), name text, email text, phone text, birth_date date, age smallint
);
create table public.reservations (
  id uuid primary key default gen_random_uuid(), slot_id uuid, patient_id uuid, academy_id uuid,
  mode text, status text, expires_at timestamptz, referrer_name text, referrer_academy text,
  origin_kind text, origin_partner_id uuid, origin_name text
);
\ir ../migrations/20261218150424_allow_online_during_urbanfit_hours.sql

do $$
declare
  urban uuid := gen_random_uuid();
  clinic uuid := gen_random_uuid();
  online_slot uuid := gen_random_uuid();
  physical_slot uuid := gen_random_uuid();
  clinic_slot uuid := gen_random_uuid();
  t timestamptz;
  booked public.reservations;
begin
  -- Next Monday at least 48 hours away.
  t := (((now() at time zone 'America/Sao_Paulo')::date + 2
    + ((8 - extract(isodow from ((now() at time zone 'America/Sao_Paulo')::date + 2))::int) % 7))
    + time '09:00') at time zone 'America/Sao_Paulo';
  insert into public.partner_academies values
    (urban, 'parceiro-02', 'UrbanFit', true, true, null),
    (clinic, 'consultorio-campo-grande', 'Consultório', true, true, null);
  insert into public.availability_slots values
    (online_slot, 'online', null, t + interval '15 minutes', t + interval '60 minutes', true),
    (physical_slot, 'presencial', urban, t, t + interval '45 minutes', true),
    (clinic_slot, 'presencial', clinic, t, t + interval '45 minutes', true);
  if not exists (select 1 from public.get_available_slots('online', null) where id = online_slot) then
    raise exception 'free_online_missing';
  end if;
  if exists (select 1 from public.get_available_slots('presencial', clinic) where id = clinic_slot) then
    raise exception 'monday_clinic_offered';
  end if;
  select * into booked from public.create_temporary_reservation(
    online_slot, 'Teste', 'teste@example.invalid', '0000000000', date '1990-01-01', 36::smallint,
    null, null, null, 'direct', null);
  if exists (select 1 from public.get_available_slots('presencial', urban) where id = physical_slot) then
    raise exception 'overlap_not_blocked';
  end if;
  begin
    perform public.create_temporary_reservation(physical_slot, 'Teste', 'teste@example.invalid',
      '0000000000', date '1990-01-01', 36::smallint, urban, null, null, 'partner', urban);
    raise exception 'overlap_reservation_accepted';
  exception when raise_exception then
    if sqlerrm <> 'slot_unavailable' then raise; end if;
  end;
  update public.reservations set status = 'cancelled' where id = booked.id;
  if not exists (select 1 from public.get_available_slots('presencial', urban) where id = physical_slot) then
    raise exception 'cancelled_slot_not_released';
  end if;
  perform public.create_temporary_reservation(physical_slot, 'Teste', 'teste@example.invalid',
    '0000000000', date '1990-01-01', 36::smallint, urban, null, null, 'partner', urban);
  if exists (select 1 from public.get_available_slots('online', null) where id = online_slot) then
    raise exception 'online_overlap_not_blocked';
  end if;
end $$;
rollback;
