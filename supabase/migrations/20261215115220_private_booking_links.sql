-- The link-to-unit mapping is available only to the server and database administrators.
create table public.booking_link_tokens (
  token text primary key check (token ~ '^[0-9a-f]{32}-[0-9]{1,2}$'),
  partner_id uuid not null unique references public.partner_academies(id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table public.booking_link_tokens enable row level security;
revoke all on table public.booking_link_tokens from public, anon, authenticated;
grant select on table public.booking_link_tokens to service_role;

insert into public.booking_link_tokens (token, partner_id)
select replace(gen_random_uuid()::text, '-', '') || '-' || units.label, partner.id
from (values
  ('youfit-santissimo', '01'), ('parceiro-02', '02'),
  ('parceiro-03', '1'), ('parceiro-04', '2'),
  ('parceiro-05', '05'), ('parceiro-06', '06'), ('parceiro-07', '07'),
  ('parceiro-08', '08'), ('parceiro-09', '09')
) as units(code, label)
join public.partner_academies as partner on partner.code = units.code and partner.active;

do $$
begin
  if (select count(*) from public.booking_link_tokens) <> 9 then
    raise exception 'Expected nine active booking units';
  end if;
end;
$$;
