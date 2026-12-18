-- Online may overlap UrbanFit periods until a valid reservation exists.
-- Preserve Monday in-person exclusivity and global overlap locking.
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
      from public.reservations as reservation
      join public.availability_slots as used_slot on used_slot.id = reservation.slot_id
      where (reservation.status = 'confirmed'
        or (reservation.status in ('temporary', 'payment_pending') and reservation.expires_at > now()))
        and tstzrange(used_slot.starts_at, used_slot.ends_at, '[)')
            && tstzrange(slot.starts_at, slot.ends_at, '[)')
    )
  order by slot.starts_at;
$$;

create or replace function public.create_temporary_reservation(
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
