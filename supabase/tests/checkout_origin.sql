-- Run against a fresh local database named nutribroow_booking_test.
\set ON_ERROR_STOP on
do $$ begin
  if current_database() <> 'nutribroow_booking_test' then raise exception 'local_test_database_required'; end if;
end $$;
begin;
create role anon;
create role authenticated;
create role service_role;
create table public.partner_academies (id uuid primary key, code text);
create table public.patients (id uuid primary key, email text, name text);
create table public.reservations (
  id uuid primary key, patient_id uuid, academy_id uuid, origin_kind text,
  origin_partner_id uuid, status text, expires_at timestamptz, updated_at timestamptz
);
create table public.reservation_payments (
  reservation_id uuid constraint reservation_payments_reservation_id_key unique,
  plan_code text, amount_cents integer, discount_origin text, preference_id text, updated_at timestamptz
);
\ir ../migrations/20261218170952_fix_checkout_origin_and_title.sql
do $$
declare
  team uuid := gen_random_uuid();
  clinic uuid := gen_random_uuid();
  patient uuid := gen_random_uuid();
  booking uuid;
  result record;
begin
  insert into public.partner_academies values (team,'team-caetano'), (clinic,'consultorio');
  insert into public.patients values (patient,'teste@example.invalid','Teste');
  for booking in select gen_random_uuid() from generate_series(1,4) loop
    insert into public.reservations values
      (booking,patient,clinic,'partner',team,'temporary',now()+interval '15 minutes',now());
    select * into result from public.create_payment_checkout(booking,'consulta_trimensal');
    if result.amount_cents <> 20000 or result.title <> 'Plano Consulta Trimensal' then
      raise exception 'partner_price_or_title_incorrect';
    end if;
  end loop;
  booking := gen_random_uuid();
  insert into public.reservations values
    (booking,patient,team,'direct',null,'temporary',now()+interval '15 minutes',now());
  select * into result from public.create_payment_checkout(booking,'consulta_trimensal');
  if result.amount_cents <> 25000 then raise exception 'direct_price_incorrect'; end if;
  booking := gen_random_uuid();
  insert into public.reservations values
    (booking,patient,team,'legacy_unknown',null,'temporary',now()+interval '15 minutes',now());
  select * into result from public.create_payment_checkout(booking,'consulta_trimensal');
  if result.amount_cents <> 20000 then raise exception 'legacy_price_incorrect'; end if;
  select * into result from public.create_payment_checkout(booking,'consulta_mensal');
  if result.amount_cents <> 10000 or result.title <> 'Consulta Mensal' then raise exception 'monthly_price_incorrect'; end if;
  if has_function_privilege('anon','public.create_payment_checkout(uuid,text)','execute')
    or has_function_privilege('authenticated','public.create_payment_checkout(uuid,text)','execute')
    or not has_function_privilege('service_role','public.create_payment_checkout(uuid,text)','execute') then
    raise exception 'checkout_permissions_incorrect';
  end if;
end $$;
rollback;
