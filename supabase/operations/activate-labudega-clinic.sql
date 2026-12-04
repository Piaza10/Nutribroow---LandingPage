-- Run only after shared-clinic API/frontend have been deployed and verified.
begin;
do $$
begin
  if (select count(*) from public.partner_academies origin
    join public.partner_academies clinic on clinic.id=origin.in_person_academy_id
    where origin.code in ('parceiro-03','parceiro-04') and origin.active
      and clinic.code='consultorio-campo-grande' and clinic.active and clinic.in_person_enabled
      and clinic.address='Rua Campo Grande, nº 1014, Sala 526 – Campo Grande, Rio de Janeiro - RJ, CEP 23080-000') <> 2
  then raise exception 'labudega_clinic_not_ready'; end if;
  if not exists(select 1 from public.get_available_slots('presencial',null)) then raise exception 'clinic_schedule_empty'; end if;
end;
$$;
update public.partner_academies set in_person_enabled=true,updated_at=now() where code in ('parceiro-03','parceiro-04');
commit;
select code,name,address,in_person_enabled from public.partner_academies where code in ('parceiro-03','parceiro-04') order by code;
