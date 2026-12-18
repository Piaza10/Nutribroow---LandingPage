-- Read-only checks for the shared booking schedule.
do $$
declare
  urbanfit_id uuid;
begin
  select id into strict urbanfit_id from public.partner_academies
  where code = 'parceiro-02' and active;

  -- An unreserved online slot remains available during an UrbanFit period.
  if exists (
    select 1
    from public.availability_slots candidate
    where candidate.mode = 'online' and candidate.active
      and candidate.starts_at >= now() + interval '24 hours'
      and candidate.starts_at <= now() + interval '60 days'
      and not (extract(hour from candidate.starts_at at time zone 'America/Sao_Paulo') = 12
        and extract(isodow from candidate.starts_at at time zone 'America/Sao_Paulo') <> 6)
      and not (extract(hour from candidate.starts_at at time zone 'America/Sao_Paulo') = 19
        and extract(isodow from candidate.starts_at at time zone 'America/Sao_Paulo') = 3)
      and exists (
        select 1 from public.availability_slots physical
        where physical.active and physical.mode = 'presencial' and physical.academy_id = urbanfit_id
          and extract(isodow from physical.starts_at at time zone 'America/Sao_Paulo') = 1
          and tstzrange(physical.starts_at, physical.ends_at, '[)') && tstzrange(candidate.starts_at, candidate.ends_at, '[)')
      )
      and not exists (
        select 1 from public.reservations r join public.availability_slots used on used.id = r.slot_id
        where (r.status = 'confirmed' or (r.status in ('temporary', 'payment_pending') and r.expires_at > now()))
          and tstzrange(used.starts_at, used.ends_at, '[)') && tstzrange(candidate.starts_at, candidate.ends_at, '[)')
      )
      and not exists (select 1 from public.get_available_slots('online', null) offered where offered.id = candidate.id)
  ) then raise exception 'free_online_slot_missing_during_urbanfit'; end if;

  if exists (
    select 1 from public.get_available_slots('online', null) offered
    join public.reservations r on true
    join public.availability_slots used on used.id = r.slot_id
    where (r.status = 'confirmed' or (r.status in ('temporary', 'payment_pending') and r.expires_at > now()))
      and tstzrange(used.starts_at, used.ends_at, '[)') && tstzrange(offered.starts_at, offered.ends_at, '[)')
  ) then raise exception 'reserved_online_slot_offered'; end if;

  if exists (
    select 1 from public.partner_academies origin
    cross join lateral public.get_available_slots('presencial', origin.id) offered
    where origin.active and origin.id <> urbanfit_id
      and extract(isodow from offered.starts_at at time zone 'America/Sao_Paulo') = 1
  ) then raise exception 'non_urbanfit_monday_physical_offered'; end if;
end;
$$;
