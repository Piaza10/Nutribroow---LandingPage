-- Keep the booking's referral source distinct from its selected physical location.
alter table public.reservations
  add column origin_kind text not null default 'legacy_unknown'
    check (origin_kind in ('partner', 'direct', 'legacy_unknown')),
  add column origin_partner_id uuid references public.partner_academies(id),
  add column origin_name text,
  add constraint reservations_origin_shape check (
    (origin_kind = 'partner' and origin_partner_id is not null and origin_name is not null)
    or (origin_kind = 'direct' and origin_partner_id is null and origin_name = 'Agendamento direto — link do nutricionista')
    or (origin_kind = 'legacy_unknown' and origin_partner_id is null)
  );

create index reservations_origin_partner_idx on public.reservations(origin_partner_id)
where origin_partner_id is not null;

-- Availability masks the actual UrbanFit Monday appointment ranges. It does not
-- assume that the whole day is exclusive, and it leaves UrbanFit's own slots visible.
create or replace function public.get_available_slots(p_mode text, p_academy uuid default null)
returns table (id uuid, mode text, starts_at timestamptz, ends_at timestamptz)
language sql security definer set search_path = public as $$
  with urbanfit as (
    select id from public.partner_academies where code = 'parceiro-02' and active
  )
  select slot.id, slot.mode, slot.starts_at, slot.ends_at
  from public.availability_slots as slot
  where slot.active
    and not exists (
      select 1 from public.partner_academies as academy
      where academy.id = slot.academy_id and (not academy.active or not academy.in_person_enabled)
    )
    and slot.mode = p_mode
    and (p_mode <> 'presencial' or p_academy is null or exists (
      select 1 from public.partner_academies as origin
      where origin.id = p_academy and origin.active and origin.in_person_enabled
    ))
    and (
      (p_mode = 'online' and slot.academy_id is null)
      or (p_mode = 'presencial' and slot.academy_id is not distinct from coalesce(
      (select origin.in_person_academy_id from public.partner_academies as origin where origin.id = p_academy),
      p_academy,
      (select clinic.id from public.partner_academies as clinic where clinic.code = 'consultorio-campo-grande')
      ))
    )
    and slot.starts_at >= now() + interval '24 hours'
    and slot.starts_at <= now() + interval '60 days'
    and not (slot.mode = 'online' and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') = 12 and extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') <> 6)
    and not (slot.mode = 'online' and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') = 19 and extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') = 3)
    and not exists (
      select 1 from public.partner_academies as academy
      where academy.id = slot.academy_id
        and academy.code = 'team-caetano'
        and not (
          (extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') = 3 and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') between 18 and 21)
          or (extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') = 4 and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') between 7 and 11)
        )
    )
    and not (
      slot.mode = 'presencial'
      and extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') = 1
      and slot.academy_id is distinct from (select id from urbanfit)
    )
    and not exists (
      select 1
      from public.availability_slots as exclusive_slot
      cross join urbanfit
      where exclusive_slot.active
        and exclusive_slot.mode = 'presencial'
        and exclusive_slot.academy_id = urbanfit.id
        and extract(isodow from exclusive_slot.starts_at at time zone 'America/Sao_Paulo') = 1
        and tstzrange(slot.starts_at, slot.ends_at, '[)')
            && tstzrange(exclusive_slot.starts_at, exclusive_slot.ends_at, '[)')
        and not (slot.mode = 'presencial' and slot.academy_id = urbanfit.id)
    )
    and not exists (
      select 1
      from public.reservations as reservation
      join public.availability_slots as used_slot on used_slot.id = reservation.slot_id
      where (reservation.status = 'confirmed'
        or (reservation.status in ('temporary', 'payment_pending') and reservation.expires_at > now()))
        and tstzrange(used_slot.starts_at, used_slot.ends_at, '[)')
            && tstzrange(slot.starts_at, slot.ends_at, '[)')
    )
  order by slot.starts_at;
$$;

drop function public.create_temporary_reservation(uuid, text, text, text, date, smallint, uuid, text, text);

create function public.create_temporary_reservation(
  p_slot uuid,
  p_name text,
  p_email text,
  p_phone text,
  p_birth_date date,
  p_age smallint,
  p_academy uuid default null,
  p_referrer_name text default null,
  p_referrer_academy text default null,
  p_origin_kind text default 'legacy_unknown',
  p_origin_partner uuid default null
)
returns public.reservations
language plpgsql security definer set search_path = public as $$
declare
  slot public.availability_slots;
  patient_id uuid;
  origin_label text;
  urbanfit_id uuid;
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
  if p_origin_kind not in ('partner', 'direct', 'legacy_unknown')
    or (p_origin_kind = 'partner' and p_origin_partner is null)
    or (p_origin_kind <> 'partner' and p_origin_partner is not null) then
    raise exception 'invalid_origin';
  end if;

  if p_origin_kind = 'partner' then
    select name into origin_label from public.partner_academies
    where id = p_origin_partner and active;
    if not found then raise exception 'invalid_origin'; end if;
  elsif p_origin_kind = 'direct' then
    origin_label := 'Agendamento direto — link do nutricionista';
  else
    origin_label := null;
  end if;

  -- A single application lock serializes all create attempts, including different
  -- start times and appointments that only partially overlap.
  perform pg_advisory_xact_lock(792106120);

  select id into strict urbanfit_id from public.partner_academies
  where code = 'parceiro-02' and active;

  select * into slot from public.availability_slots where id = p_slot and active;
  if not found
    or slot.starts_at < now() + interval '24 hours'
    or slot.starts_at > now() + interval '60 days'
    or (slot.mode = 'online' and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') = 12 and extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') <> 6)
    or (slot.mode = 'online' and extract(hour from slot.starts_at at time zone 'America/Sao_Paulo') = 19 and extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') = 3) then
    raise exception 'slot_unavailable';
  end if;

  update public.reservations
  set status = 'expired'
  where status in ('temporary', 'payment_pending') and expires_at <= now();

  if exists (
    select 1
    from public.reservations as existing_reservation
    join public.availability_slots as used_slot on used_slot.id = existing_reservation.slot_id
    where (existing_reservation.status = 'confirmed' or existing_reservation.status in ('temporary', 'payment_pending'))
      and tstzrange(used_slot.starts_at, used_slot.ends_at, '[)')
          && tstzrange(slot.starts_at, slot.ends_at, '[)')
  ) then
    raise exception 'slot_unavailable';
  end if;

  if slot.mode = 'presencial' then
    if p_academy is null then
      select id into urbanfit_id from public.partner_academies
      where code = 'consultorio-campo-grande' and active and in_person_enabled;
    else
      select coalesce(partner.in_person_academy_id, partner.id) into urbanfit_id
      from public.partner_academies as partner
      where partner.id = p_academy and partner.active and partner.in_person_enabled;
      if not found then raise exception 'slot_unavailable'; end if;
    end if;
    if slot.academy_id is distinct from urbanfit_id then raise exception 'slot_unavailable'; end if;
    if extract(isodow from slot.starts_at at time zone 'America/Sao_Paulo') = 1
      and (p_origin_kind <> 'partner' or p_origin_partner is distinct from (select id from public.partner_academies where code = 'parceiro-02')
        or slot.academy_id is distinct from (select id from public.partner_academies where code = 'parceiro-02')) then
      raise exception 'slot_unavailable';
    end if;
  end if;

  if slot.mode = 'online' and exists (
    select 1
    from public.availability_slots as exclusive_slot
    where exclusive_slot.active
      and exclusive_slot.mode = 'presencial'
      and exclusive_slot.academy_id = (select id from public.partner_academies where code = 'parceiro-02')
      and extract(isodow from exclusive_slot.starts_at at time zone 'America/Sao_Paulo') = 1
      and tstzrange(slot.starts_at, slot.ends_at, '[)')
          && tstzrange(exclusive_slot.starts_at, exclusive_slot.ends_at, '[)')
  ) then
    raise exception 'slot_unavailable';
  end if;

  if slot.mode = 'presencial' and exists (
    select 1 from public.partner_academies as academy
    where academy.id = slot.academy_id and (not academy.active or not academy.in_person_enabled)
  ) then
    raise exception 'slot_unavailable';
  end if;

  insert into public.patients(name, email, phone, birth_date, age)
  values (trim(p_name), lower(trim(p_email)), p_phone, p_birth_date, p_age)
  returning id into patient_id;

  insert into public.reservations(
    slot_id, patient_id, academy_id, mode, status, expires_at,
    referrer_name, referrer_academy, origin_kind, origin_partner_id, origin_name
  ) values (
    slot.id, patient_id, slot.academy_id, slot.mode, 'temporary', now() + interval '15 minutes',
    p_referrer_name, p_referrer_academy, p_origin_kind, p_origin_partner, origin_label
  ) returning * into reservation;
  return reservation;
end;
$$;

revoke all on function public.create_temporary_reservation(uuid,text,text,text,date,smallint,uuid,text,text,text,uuid) from public, anon, authenticated;
grant execute on function public.create_temporary_reservation(uuid,text,text,text,date,smallint,uuid,text,text,text,uuid) to service_role;
revoke all on function public.get_available_slots(text,uuid) from public, anon, authenticated;
grant execute on function public.get_available_slots(text,uuid) to service_role;

drop function public.claim_confirmation_email_payload(uuid);

create function public.claim_confirmation_email_payload(p_reservation uuid)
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
  starts_at timestamptz,
  ends_at timestamptz,
  referrer_name text,
  unit_address text,
  origin_label text
)
language plpgsql security definer set search_path = public as $$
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
    case when reservation.mode = 'presencial' then location.address else null end,
    case reservation.origin_kind
      when 'partner' then 'Origem da consulta: ' || reservation.origin_name
      when 'direct' then 'Origem da consulta: Agendamento direto — link do nutricionista'
      else 'Origem da consulta: Origem não identificada (reserva anterior sem origem registrada)'
    end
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
  origin_label text,
  starts_at timestamptz,
  ends_at timestamptz,
  referrer_name text,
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
    case reservation.origin_kind
      when 'partner' then 'Origem da consulta: ' || reservation.origin_name
      when 'direct' then 'Origem da consulta: Agendamento direto — link do nutricionista'
      else 'Origem da consulta: Origem não identificada (reserva anterior sem origem registrada)'
    end,
    slot.starts_at,
    slot.ends_at,
    reservation.referrer_name,
    case when reservation.mode = 'online' then 'Zoom' else coalesce(location.name, 'Consultório na academia') end,
    case when reservation.mode = 'presencial' then location.address else null end
  from public.reservations as reservation
  join public.patients as patient on patient.id = reservation.patient_id
  join public.availability_slots as slot on slot.id = reservation.slot_id
  left join public.partner_academies as location on location.id = slot.academy_id
  where reservation.id = p_reservation
    and reservation.status = 'confirmed'
    and reservation.calendar_synced_at is null;
end;
$$;

revoke all on function public.calendar_event_payload(uuid) from public, anon, authenticated;
grant execute on function public.calendar_event_payload(uuid) to service_role;
