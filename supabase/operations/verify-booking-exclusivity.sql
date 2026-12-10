-- Read-only checks for the live schedule. The transactional fixtures below are
-- only used by the local integration version of this script and are rolled back.
do $$
declare
  urbanfit_id uuid;
begin
  select id into strict urbanfit_id
  from public.partner_academies
  where code = 'parceiro-02' and active;

  if exists (
    select 1
    from public.get_available_slots('online', null) as offered
    join public.availability_slots as exclusive_slot
      on exclusive_slot.mode = 'presencial'
      and exclusive_slot.academy_id = urbanfit_id
      and exclusive_slot.active
      and extract(isodow from exclusive_slot.starts_at at time zone 'America/Sao_Paulo') = 1
      and tstzrange(offered.starts_at, offered.ends_at, '[)')
          && tstzrange(exclusive_slot.starts_at, exclusive_slot.ends_at, '[)')
    where offered.starts_at >= now()
      and offered.starts_at < now() + interval '60 days'
  ) then
    raise exception 'online_slot_overlaps_urbanfit_exclusive_monday';
  end if;

  if exists (
    select 1
    from public.partner_academies as origin
    cross join lateral public.get_available_slots('presencial', origin.id) as offered
    join public.availability_slots as offered_slot on offered_slot.id = offered.id
    where origin.active
      and origin.code <> 'parceiro-02'
      and extract(isodow from offered.starts_at at time zone 'America/Sao_Paulo') = 1
      and offered.starts_at >= now()
      and offered.starts_at < now() + interval '60 days'
  ) then
    raise exception 'non_urbanfit_partner_offers_monday_in_person';
  end if;

  if exists (
    select 1
    from public.get_available_slots('presencial', urbanfit_id) as offered
    join public.availability_slots as offered_slot on offered_slot.id = offered.id
    where offered_slot.academy_id <> urbanfit_id
      or extract(isodow from offered.starts_at at time zone 'America/Sao_Paulo') <> 1
  ) then
    raise exception 'urbanfit_link_offers_non_urbanfit_monday_in_person';
  end if;

  if not exists (
    select 1
    from public.get_available_slots('online', null) as offered
    where extract(isodow from offered.starts_at at time zone 'America/Sao_Paulo') = 1
      and offered.starts_at >= now()
      and offered.starts_at < now() + interval '60 days'
  ) then
    raise exception 'nonexclusive_monday_online_slot_missing';
  end if;
end;
$$;

select 'PASS: Monday exclusivity uses registered UrbanFit intervals without removing nonexclusive online time.' as verification;
