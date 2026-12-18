-- Shared availability across all locations, including Mondays.
create or replace function public.get_available_slots(p_mode text, p_academy uuid default null)
returns table (id uuid, mode text, starts_at timestamptz, ends_at timestamptz)
language sql security definer set search_path = public as $$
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

-- Local start hours for the agreed weekly schedule.
create function public.booking_weekly_hours(p_mode text, p_code text, p_weekday integer)
returns integer[] language sql immutable set search_path = public as $$
  select case
    when p_mode = 'online' and p_weekday between 1 and 5 then array[9,10,11,13,14,15,16,17,18]
    when p_mode = 'online' and p_weekday = 6 then array[8,9,10,11]
    when p_mode = 'presencial' and p_code = 'parceiro-02' and p_weekday = 1 then array[7,8,9,10,13,14,15,16,17,18,19,20,21]
    when p_mode = 'presencial' and p_code = 'team-caetano' and p_weekday = 3 then array[18,19,21]
    when p_mode = 'presencial' and p_code = 'team-caetano' and p_weekday = 4 then array[7,8,9,10,11]
    when p_mode = 'presencial' and p_code = 'youfit-santissimo' and p_weekday = 5 then array[7,8,9,10,11,14,15,16,17,18,19,20,21]
    when p_mode = 'presencial' and p_code = 'consultorio-campo-grande' and p_weekday = 1 then array[11]
    when p_mode = 'presencial' and p_code = 'consultorio-campo-grande' and p_weekday = 2 then array[8,9,10,11,13,14,15,16,17,18]
    when p_mode = 'presencial' and p_code = 'consultorio-campo-grande' and p_weekday = 3 then array[8,9,10,11,13,14,15,16]
    when p_mode = 'presencial' and p_code = 'consultorio-campo-grande' and p_weekday = 4 then array[13,14,15,16,17,18]
    when p_mode = 'presencial' and p_code = 'consultorio-campo-grande' and p_weekday = 6 then array[8,9,10,11]
    else array[]::integer[]
  end;
$$;

create function public.booking_schedule_candidates()
returns table (mode text, academy_id uuid, starts_at timestamptz)
language sql stable set search_path = public as $$
  with days as (
    select (now() at time zone 'America/Sao_Paulo')::date + n as day
    from generate_series(0,60) as n
  ), scopes as (
    select 'online'::text as mode, null::uuid as academy_id, null::text as code
    union all
    select 'presencial', id, code from public.partner_academies
    where active and in_person_enabled
      and code in ('parceiro-02','team-caetano','youfit-santissimo','consultorio-campo-grande')
  )
  select scope.mode, scope.academy_id, candidate.starts_at
  from days cross join scopes scope
  cross join lateral unnest(public.booking_weekly_hours(scope.mode, scope.code, extract(isodow from days.day)::int)) as hour
  cross join lateral (select (days.day + make_time(hour,0,0)) at time zone 'America/Sao_Paulo' as starts_at) candidate
  where candidate.starts_at >= now() + interval '24 hours' and candidate.starts_at <= now() + interval '60 days';
$$;

-- Add missing slots without reactivating manually disabled dates.
create function public.refresh_booking_weekly_schedule()
returns integer language plpgsql security definer set search_path = public as $$
declare inserted_count integer;
begin
  perform pg_advisory_xact_lock(792106120);
  insert into public.availability_slots(mode, academy_id, starts_at, ends_at, active)
  select c.mode, c.academy_id, c.starts_at, c.starts_at + interval '45 minutes', true
  from public.booking_schedule_candidates() c
  where not exists (
    select 1 from public.availability_slots existing
    where existing.mode = c.mode and existing.academy_id is not distinct from c.academy_id
      and existing.starts_at = c.starts_at
  );
  get diagnostics inserted_count = row_count;
  return inserted_count;
end;
$$;

-- Retire future slots outside the revised grade. Reservations remain intact.
update public.availability_slots s set active = false, updated_at = now()
where s.active and s.starts_at >= now() + interval '24 hours' and s.starts_at <= now() + interval '60 days'
  and ((s.mode = 'online' and s.academy_id is null) or
    (s.mode = 'presencial' and s.academy_id in (
      select id from public.partner_academies where code in ('parceiro-02','team-caetano','youfit-santissimo','consultorio-campo-grande')
    )))
  and not exists (
    select 1 from public.booking_schedule_candidates() c
    where c.mode = s.mode and c.academy_id is not distinct from s.academy_id and c.starts_at = s.starts_at
  );

-- Restore the approved Team Caetano Thursday hours previously disabled.
update public.availability_slots s set active = true, updated_at = now()
from public.partner_academies a
where s.academy_id = a.id and a.code = 'team-caetano' and not s.active
  and s.mode = 'presencial' and extract(isodow from s.starts_at at time zone 'America/Sao_Paulo') = 4
  and exists (select 1 from public.booking_schedule_candidates() c
    where c.mode = s.mode and c.academy_id = s.academy_id and c.starts_at = s.starts_at);

select public.refresh_booking_weekly_schedule();
revoke all on function public.booking_weekly_hours(text,text,integer) from public, anon, authenticated;
revoke all on function public.booking_schedule_candidates() from public, anon, authenticated;
revoke all on function public.refresh_booking_weekly_schedule() from public, anon, authenticated;
grant execute on function public.refresh_booking_weekly_schedule() to service_role;
select cron.schedule('refresh-booking-weekly-schedule', '15 3 * * *', 'select public.refresh_booking_weekly_schedule()');

