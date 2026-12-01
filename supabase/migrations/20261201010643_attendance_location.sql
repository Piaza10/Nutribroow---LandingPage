-- Existing academies keep their in-person access; stores have no physical location yet.
alter table public.partner_academies add column in_person_enabled boolean not null default true;
insert into public.partner_academies(code,name,address,active,in_person_enabled) values
  ('parceiro-03','Loja de produtos naturais — Campo Grande 01','',true,false),
  ('parceiro-04','Loja de produtos naturais — Campo Grande 02','',true,false)
on conflict(code) do update set in_person_enabled=false,updated_at=now();

create or replace function public.create_temporary_reservation(
  p_slot uuid,
  p_name text,
  p_email text,
  p_phone text,
  p_birth_date date,
  p_age smallint,
  p_academy uuid default null,
  p_referrer_name text default null,
  p_referrer_academy text default null
)
returns public.reservations
language plpgsql security definer set search_path = public as $$
declare
  slot public.availability_slots;
  patient_id uuid;
  reservation public.reservations;
begin
  p_referrer_name := nullif(btrim(p_referrer_name), '');
  p_referrer_academy := nullif(btrim(p_referrer_academy), '');
  if char_length(p_referrer_name) > 120 or char_length(p_referrer_academy) > 120 then
    raise exception 'invalid_referral';
  end if;
  if p_birth_date > current_date or p_birth_date < date '1900-01-01' or p_age not between 1 and 120 then
    raise exception 'invalid_patient_data';
  end if;

  select * into slot from public.availability_slots where id = p_slot and active for update;
  if not found
    or slot.starts_at < now() + interval '24 hours'
    or slot.starts_at > now() + interval '60 days'
    or (slot.mode = 'online' and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') = 12 and extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') <> 6)
    or (slot.mode = 'online' and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') = 19 and extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') = 3) then
    raise exception 'slot_unavailable';
  end if;

  perform pg_advisory_xact_lock(hashtext(slot.starts_at::text));
  update public.reservations set status = 'expired' where status in ('temporary', 'payment_pending') and expires_at <= now();

  if exists (
    select 1 from public.reservations as existing_reservation
    join public.availability_slots as used_slot on used_slot.id = existing_reservation.slot_id
    where (existing_reservation.status = 'confirmed' or existing_reservation.status in ('temporary', 'payment_pending'))
      and tstzrange(used_slot.starts_at, used_slot.ends_at, '[)') && tstzrange(slot.starts_at, slot.ends_at, '[)')
  ) then raise exception 'slot_unavailable'; end if;

  if slot.mode = 'presencial' and (
    (slot.academy_id is null and p_academy is not null)
    or (slot.academy_id is not null and p_academy is distinct from slot.academy_id)
  ) then raise exception 'slot_unavailable'; end if;

  if slot.mode = 'presencial' and exists (
    select 1 from public.partner_academies a where a.id = slot.academy_id and not a.in_person_enabled
  ) then raise exception 'slot_unavailable'; end if;

  insert into public.patients(name, email, phone, birth_date, age)
  values (trim(p_name), lower(trim(p_email)), p_phone, p_birth_date, p_age)
  returning id into patient_id;

  insert into public.reservations(slot_id, patient_id, academy_id, mode, status, expires_at, referrer_name, referrer_academy)
  values (slot.id, patient_id, coalesce(p_academy, slot.academy_id), slot.mode, 'temporary', now() + interval '15 minutes', p_referrer_name, p_referrer_academy)
  returning * into reservation;
  return reservation;
end;
$$;

create or replace function public.get_available_slots(p_mode text, p_academy uuid default null)
returns table (id uuid, mode text, starts_at timestamptz, ends_at timestamptz)
language sql security definer set search_path = public as $$
  select slot.id, slot.mode, slot.starts_at, slot.ends_at
  from public.availability_slots as slot
  where slot.active
    and not exists (select 1 from public.partner_academies a where a.id=slot.academy_id and not a.in_person_enabled)
    and slot.mode = p_mode
    and slot.academy_id is not distinct from p_academy
    and slot.starts_at >= now() + interval '24 hours'
    and slot.starts_at <= now() + interval '60 days'
    and not (slot.mode = 'online' and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') = 12 and extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') <> 6)
    and not (slot.mode = 'online' and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') = 19 and extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') = 3)
    and not exists (
      select 1
      from public.partner_academies as academy
      where academy.id = slot.academy_id
        and academy.code = 'team-caetano'
        and not (
          (extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') = 3
            and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') between 18 and 21)
          or
          (extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') = 4
            and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') between 7 and 11)
        )
    )
    and not exists (
      select 1 from public.reservations as reservation
      join public.availability_slots as used_slot on used_slot.id = reservation.slot_id
      where (reservation.status = 'confirmed' or (reservation.status in ('temporary', 'payment_pending') and reservation.expires_at > now()))
        and tstzrange(used_slot.starts_at, used_slot.ends_at, '[)') && tstzrange(slot.starts_at, slot.ends_at, '[)')
    )
  order by slot.starts_at;
$$;

drop function public.claim_confirmation_email_payload(uuid);

create or replace function public.claim_confirmation_email_payload(p_reservation uuid)
returns table (
  notification_id uuid,
  reservation_id uuid,
  patient_name text,
  patient_email text,
  patient_phone text,
  patient_birth_date date,
  patient_age smallint,
  plan_code text,
  mode text,
  unit_name text,
  starts_at timestamp with time zone,
  ends_at timestamp with time zone,
  referrer_name text,
  referrer_academy text,
  unit_address text
)
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.reservation_notifications (reservation_id, kind)
  values (p_reservation, 'payment_confirmation')
  on conflict on constraint reservation_notifications_reservation_id_kind_key do nothing;

  return query
  with claimed as (
    update public.reservation_notifications as notification
    set status = 'sending', last_error = null, updated_at = now()
    from public.reservations as reservation
    where notification.reservation_id = p_reservation
      and notification.kind = 'payment_confirmation'
      and notification.status in ('pending', 'failed')
      and reservation.id = notification.reservation_id
      and reservation.status = 'confirmed'
    returning notification.id, notification.reservation_id
  )
  select
    claimed.id,
    claimed.reservation_id,
    patient.name,
    patient.email,
    patient.phone,
    patient.birth_date,
    patient.age,
    payment.plan_code,
    reservation.mode,
    case when reservation.mode = 'online' then 'Zoom' else coalesce(location.name, 'Consultório na academia') end,
    slot.starts_at,
    slot.ends_at,
    reservation.referrer_name,
    reservation.referrer_academy,
    case when reservation.mode = 'presencial' then location.address else null end
  from claimed
  join public.reservations as reservation on reservation.id = claimed.reservation_id
  join public.patients as patient on patient.id = reservation.patient_id
  left join public.reservation_payments as payment on payment.reservation_id = reservation.id
  join public.availability_slots as slot on slot.id = reservation.slot_id
  left join public.partner_academies as location on location.id = slot.academy_id;
end;
$$;

revoke all on function public.claim_confirmation_email_payload(uuid) from public, anon, authenticated;

grant execute on function public.claim_confirmation_email_payload(uuid) to service_role;


drop function public.calendar_event_payload(uuid);

create function public.calendar_event_payload(p_reservation uuid)
returns table (
  reservation_id uuid,
  patient_name text,
  mode text,
  partner_name text,
  starts_at timestamptz,
  ends_at timestamptz,
  referrer_name text,
  referrer_academy text,
  unit_name text,
  unit_address text
)
language plpgsql security definer set search_path = public as $$
begin
  return query
  select
    reservation.id,
    patient.name,
    reservation.mode,
    academy.name,
    slot.starts_at,
    slot.ends_at,
    reservation.referrer_name,
    reservation.referrer_academy,
    case when reservation.mode = 'online' then 'Zoom' else coalesce(location.name, 'Consultório na academia') end,
    case when reservation.mode = 'presencial' then location.address else null end
  from public.reservations as reservation
  join public.patients as patient on patient.id = reservation.patient_id
  join public.availability_slots as slot on slot.id = reservation.slot_id
  left join public.partner_academies as academy on academy.id = reservation.academy_id
  left join public.partner_academies as location on location.id = slot.academy_id
  where reservation.id = p_reservation
    and reservation.status = 'confirmed'
    and reservation.calendar_synced_at is null;
end;
$$;

revoke all on function public.calendar_event_payload(uuid) from public, anon, authenticated;

grant execute on function public.calendar_event_payload(uuid) to service_role;
