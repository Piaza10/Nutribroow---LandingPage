-- Keep QR URLs stable. Existing addresses and attendance settings are preserved.
-- Newly registered partners remain online-only until their physical location is defined.
insert into public.partner_academies(code,name,address,active,in_person_enabled) values
  ('parceiro-03','Labudega loja 1','',true,false),
  ('parceiro-04','Labudega loja 2','',true,false),
  ('parceiro-05','Academia Corpo Perfeito Vista Alegre','',true,false),
  ('parceiro-06','Academia Corpo Perfeito Vigário Geral','',true,false),
  ('parceiro-07','Crossfit Corpo Perfeito','',true,false),
  ('parceiro-08','Academia Corpo Perfeito Vaz Lobo','',true,false)
on conflict(code) do update set name=excluded.name, updated_at=now()
returning code,name,address,active,in_person_enabled;
