-- Refill the existing online schedule for the public 24h–60d booking window.
-- Existing rows (including intentionally inactive slots) are never changed.
with days as (
  select (now() at time zone 'America/Sao_Paulo')::date + n as day
  from generate_series(0,60) n
), desired as (
  select (day + make_time(hour,0,0)) at time zone 'America/Sao_Paulo' as starts_at
  from days cross join lateral unnest(
    case when extract(isodow from day) between 1 and 5 then array[9,10,11,13,14,15,16,17,18]
         when extract(isodow from day)=6 then array[11,12]
         else array[]::integer[] end
  ) as schedule(hour)
), inserted as (
  insert into public.availability_slots(mode,academy_id,starts_at,ends_at,active)
  select 'online',null,starts_at,starts_at + interval '45 minutes',true
  from desired
  where starts_at >= now()+interval '24 hours' and starts_at <= now()+interval '60 days'
    and not exists(select 1 from public.availability_slots existing where existing.mode='online' and existing.starts_at=desired.starts_at)
  returning id
)
select count(*) as inserted_slots from inserted;
