-- A referring store and the physical consulting room are separate identities.
alter table public.partner_academies
  add column in_person_academy_id uuid references public.partner_academies(id),
  add constraint partner_academies_not_own_referral check (in_person_academy_id is distinct from id);
create index partner_academies_in_person_academy_idx on public.partner_academies(in_person_academy_id)
where in_person_academy_id is not null;

insert into public.partner_academies(code,name,address,active,in_person_enabled)
values ('consultorio-campo-grande','Consultório Campo Grande',
  'Rua Campo Grande, nº 1014, Sala 526 – Campo Grande, Rio de Janeiro - RJ, CEP 23080-000',true,true)
on conflict(code) do update set name=excluded.name,address=excluded.address,active=true,in_person_enabled=true,updated_at=now();

update public.partner_academies origin
set name=case origin.code when 'parceiro-03' then 'Labudega loja 1' else 'Labudega loja 2' end,
  address=clinic.address,in_person_academy_id=clinic.id,updated_at=now()
from public.partner_academies clinic
where clinic.code='consultorio-campo-grande' and origin.code in ('parceiro-03','parceiro-04');

-- Preserve every existing clinic slot ID, time and reservation; no new hours are created.
update public.availability_slots slot
set academy_id=clinic.id,updated_at=now()
from public.partner_academies clinic
where clinic.code='consultorio-campo-grande' and slot.mode='presencial'
  and slot.academy_id is null and slot.starts_at>=now();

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
  expected_academy uuid;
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

  if slot.mode = 'presencial' then
    if p_academy is null then
      select a.id into expected_academy from public.partner_academies a
      where a.code = 'consultorio-campo-grande' and a.active and a.in_person_enabled;
    else
      select coalesce(a.in_person_academy_id, a.id) into expected_academy
      from public.partner_academies a where a.id = p_academy and a.active and a.in_person_enabled;
      if not found then raise exception 'slot_unavailable'; end if;
    end if;
    if slot.academy_id is distinct from expected_academy then raise exception 'slot_unavailable'; end if;
  end if;

  if slot.mode = 'presencial' and exists (
    select 1 from public.partner_academies a where a.id = slot.academy_id and (not a.active or not a.in_person_enabled)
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
    and not exists (select 1 from public.partner_academies a where a.id=slot.academy_id and (not a.active or not a.in_person_enabled))
    and slot.mode = p_mode
    and (p_mode <> 'presencial' or p_academy is null or exists (
      select 1 from public.partner_academies origin
      where origin.id = p_academy and origin.active and origin.in_person_enabled
    ))
    and slot.academy_id is not distinct from case when p_mode = 'presencial' then coalesce(
      (select origin.in_person_academy_id from public.partner_academies origin where origin.id = p_academy),
      p_academy,
      (select clinic.id from public.partner_academies clinic where clinic.code = 'consultorio-campo-grande')
    ) else p_academy end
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


-- Existing restricted grants remain unchanged; reiterate the API boundary explicitly.
revoke all on function public.create_temporary_reservation(uuid,text,text,text,date,smallint,uuid,text,text) from public, anon, authenticated;
revoke all on function public.get_available_slots(text,uuid) from public, anon, authenticated;
grant execute on function public.create_temporary_reservation(uuid,text,text,text,date,smallint,uuid,text,text) to service_role;
grant execute on function public.get_available_slots(text,uuid) to service_role;
