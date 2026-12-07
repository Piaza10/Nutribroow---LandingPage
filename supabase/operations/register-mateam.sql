-- Register the partner without creating any physical availability.
-- Reruns preserve attendance activation, should a schedule be configured later.
insert into public.partner_academies(code,name,address,active,in_person_enabled)
values ('parceiro-09','MATEAM — Escola de Artes Marciais e Fitness',
  'R. Guerreiro de Faria, 352, Campo Grande, Rio de Janeiro - RJ',true,false)
on conflict(code) do update set name=excluded.name,address=excluded.address,updated_at=now()
returning code,name,address,active,in_person_enabled;
