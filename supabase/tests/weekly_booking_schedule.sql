-- Run against a new, empty local database named nutribroow_booking_test.
\set ON_ERROR_STOP on
do $$ begin
  if current_database() <> 'nutribroow_booking_test' then raise exception 'local_test_database_required'; end if;
end $$;
begin;
create role anon;
create role authenticated;
create role service_role;
create schema cron;
create function cron.schedule(text,text,text) returns bigint language sql as $$ select 1::bigint $$;
create table public.partner_academies (
  id uuid primary key default gen_random_uuid(), code text, name text,
  active boolean, in_person_enabled boolean, in_person_academy_id uuid
);
create table public.availability_slots (
  id uuid primary key default gen_random_uuid(), mode text, academy_id uuid,
  starts_at timestamptz, ends_at timestamptz, active boolean, updated_at timestamptz default now()
);
create table public.patients (
  id uuid primary key default gen_random_uuid(), name text, email text, phone text, birth_date date, age smallint
);
create table public.reservations (
  id uuid primary key default gen_random_uuid(), slot_id uuid, patient_id uuid, academy_id uuid,
  mode text, status text, expires_at timestamptz, referrer_name text, referrer_academy text,
  origin_kind text, origin_partner_id uuid, origin_name text
);
insert into public.partner_academies(code,name,active,in_person_enabled)
select code,code,true,true from unnest(array['parceiro-02','team-caetano','youfit-santissimo','consultorio-campo-grande']) code;
\ir ../migrations/20261218161959_revise_weekly_booking_schedule.sql
do $$
declare
  clinic_slot uuid;
  online_slot uuid;
  clinic_id uuid;
  booked public.reservations;
begin
  if public.booking_weekly_hours('presencial','consultorio-campo-grande',1) <> array[11]
    or public.booking_weekly_hours('presencial','consultorio-campo-grande',3) <> array[8,9,10,11,13,14,15,16]
    or public.booking_weekly_hours('presencial','consultorio-campo-grande',5) <> array[]::integer[]
    or public.booking_weekly_hours('online',null,6) <> array[8,9,10,11]
    or public.booking_weekly_hours('presencial','team-caetano',3) <> array[18,19,21]
  then raise exception 'weekly_grade_mismatch'; end if;
  if exists (
    select 1 from public.availability_slots a join public.availability_slots b
      on a.id <> b.id and a.mode = 'presencial' and b.mode = 'presencial'
      and a.active and b.active and a.starts_at < b.ends_at and b.starts_at < a.ends_at
      and a.starts_at >= now() + interval '24 hours' and b.starts_at >= now() + interval '24 hours'
  ) then raise exception 'physical_schedule_overlap'; end if;
  if public.refresh_booking_weekly_schedule() <> 0 then raise exception 'duplicate_refresh'; end if;
  select id into clinic_id from public.partner_academies where code='consultorio-campo-grande';
  select id into clinic_slot from public.get_available_slots('presencial',clinic_id)
    where extract(isodow from starts_at at time zone 'America/Sao_Paulo')=1 limit 1;
  if clinic_slot is null then raise exception 'monday_clinic_missing'; end if;
  select s.id into online_slot from public.availability_slots s
    join public.availability_slots c on c.id=clinic_slot and c.starts_at=s.starts_at
    where s.mode='online' and s.active;
  -- Monday 11h has no online slot after the weekly grade is applied.
  select * into booked from public.create_temporary_reservation(
    clinic_slot,'Teste','teste@example.invalid','0000000000',date '1990-01-01',36::smallint,
    clinic_id,null,null,'direct',null);
  if exists (select 1 from public.get_available_slots('presencial',clinic_id) where id=clinic_slot) then
    raise exception 'booked_slot_not_blocked';
  end if;
end $$;
rollback;
