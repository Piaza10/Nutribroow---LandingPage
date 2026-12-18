-- Read-only checks for the current shared weekly schedule.
do $$
begin
  if exists (
    select 1 from public.availability_slots a join public.availability_slots b
      on a.id <> b.id and a.mode = 'presencial' and b.mode = 'presencial'
      and a.academy_id is distinct from b.academy_id and a.active and b.active
      and tstzrange(a.starts_at,a.ends_at,'[)') && tstzrange(b.starts_at,b.ends_at,'[)')
    where a.starts_at >= now() + interval '24 hours' and a.starts_at <= now() + interval '60 days'
      and b.starts_at >= now() + interval '24 hours'
  ) then raise exception 'physical_schedule_overlap'; end if;
  if exists (
    select 1 from public.get_available_slots('online',null) offered
    join public.reservations r on true
    join public.availability_slots used on used.id = r.slot_id
    where (r.status = 'confirmed' or (r.status in ('temporary','payment_pending') and r.expires_at > now()))
      and tstzrange(used.starts_at,used.ends_at,'[)') && tstzrange(offered.starts_at,offered.ends_at,'[)')
  ) then raise exception 'reserved_online_slot_offered'; end if;
end;
$$;
