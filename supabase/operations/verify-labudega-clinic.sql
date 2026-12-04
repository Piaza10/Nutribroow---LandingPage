-- No messages/payments are sent. Every fixture/change is rolled back.
begin;
do $$
declare
  clinic public.partner_academies;
  store_one public.partner_academies;
  store_two public.partner_academies;
  chosen_slot uuid;
  another_slot uuid;
  wrong_slot uuid;
  first_ids uuid[];
  second_ids uuid[];
  direct_ids uuid[];
  booking public.reservations;
  payload record;
begin
  select * into strict clinic from public.partner_academies where code='consultorio-campo-grande';
  select * into strict store_one from public.partner_academies where code='parceiro-03';
  select * into strict store_two from public.partner_academies where code='parceiro-04';
  if store_one.name <> 'Labudega loja 1' or store_two.name <> 'Labudega loja 2'
    or store_one.in_person_academy_id is distinct from clinic.id or store_two.in_person_academy_id is distinct from clinic.id
    or clinic.address <> 'Rua Campo Grande, nº 1014, Sala 526 – Campo Grande, Rio de Janeiro - RJ, CEP 23080-000'
  then raise exception 'wrong_shared_clinic_configuration'; end if;

  -- Also supports a pre-publication rehearsal while stores remain disabled.
  update public.partner_academies set in_person_enabled=true where id in (store_one.id,store_two.id);
  select array_agg(id order by id) into first_ids from public.get_available_slots('presencial',store_one.id);
  select array_agg(id order by id) into second_ids from public.get_available_slots('presencial',store_two.id);
  select array_agg(id order by id) into direct_ids from public.get_available_slots('presencial',null);
  if first_ids is null or first_ids is distinct from second_ids or first_ids is distinct from direct_ids then raise exception 'clinic_schedule_not_shared'; end if;
  chosen_slot := first_ids[1];
  booking := public.create_temporary_reservation(p_slot=>chosen_slot,p_name=>'Clinic verification',p_email=>'clinic-verification@example.invalid',p_phone=>'21999999999',p_birth_date=>date '1998-05-12',p_age=>28::smallint,p_academy=>store_one.id,p_referrer_name=>'Profissional teste',p_referrer_academy=>'Academia teste');
  if booking.academy_id is distinct from store_one.id or booking.mode <> 'presencial' then raise exception 'store_origin_lost'; end if;
  if exists(select 1 from public.get_available_slots('presencial',store_two.id) where id=chosen_slot)
    or exists(select 1 from public.get_available_slots('presencial',null) where id=chosen_slot)
  then raise exception 'shared_slot_still_available'; end if;
  begin
    perform public.create_temporary_reservation(p_slot=>chosen_slot,p_name=>'Conflict',p_email=>'conflict@example.invalid',p_phone=>'21999999999',p_birth_date=>date '1998-05-12',p_age=>28::smallint,p_academy=>store_two.id);
    raise exception 'duplicate_booking_accepted';
  exception when raise_exception then if sqlerrm <> 'slot_unavailable' then raise; end if; end;

  update public.reservations set status='confirmed' where id=booking.id;
  select * into strict payload from public.calendar_event_payload(booking.id);
  if payload.partner_name is distinct from store_one.name or payload.unit_name is distinct from clinic.name or payload.unit_address is distinct from clinic.address or payload.referrer_name <> 'Profissional teste' then raise exception 'calendar_location_or_origin_lost'; end if;
  select * into strict payload from public.claim_confirmation_email_payload(booking.id);
  if payload.unit_name is distinct from clinic.name or payload.unit_address is distinct from clinic.address then raise exception 'email_location_lost'; end if;

  select id into strict another_slot from public.get_available_slots('presencial',store_two.id) limit 1;
  update public.partner_academies set in_person_enabled=false where id=store_two.id;
  if exists(select 1 from public.get_available_slots('presencial',store_two.id)) then raise exception 'disabled_store_exposes_slots'; end if;
  begin
    perform public.create_temporary_reservation(p_slot=>another_slot,p_name=>'Disabled',p_email=>'disabled@example.invalid',p_phone=>'21999999999',p_birth_date=>date '1998-05-12',p_age=>28::smallint,p_academy=>store_two.id);
    raise exception 'disabled_store_booking_accepted';
  exception when raise_exception then if sqlerrm <> 'slot_unavailable' then raise; end if; end;
  update public.partner_academies set in_person_enabled=true where id=store_two.id;
  update public.partner_academies set active=false where id=clinic.id;
  if exists(select 1 from public.get_available_slots('presencial',store_one.id)) then raise exception 'disabled_clinic_exposes_slots'; end if;
  begin
    perform public.create_temporary_reservation(p_slot=>another_slot,p_name=>'Disabled clinic',p_email=>'disabled-clinic@example.invalid',p_phone=>'21999999999',p_birth_date=>date '1998-05-12',p_age=>28::smallint,p_academy=>store_one.id);
    raise exception 'disabled_clinic_booking_accepted';
  exception when raise_exception then if sqlerrm <> 'slot_unavailable' then raise; end if; end;
  update public.partner_academies set active=true where id=clinic.id;

  select s.id into strict wrong_slot from public.get_available_slots('presencial',(select id from public.partner_academies where code='youfit-santissimo')) s limit 1;
  begin
    perform public.create_temporary_reservation(p_slot=>wrong_slot,p_name=>'Wrong location',p_email=>'wrong-location@example.invalid',p_phone=>'21999999999',p_birth_date=>date '1998-05-12',p_age=>28::smallint,p_academy=>store_two.id);
    raise exception 'wrong_clinic_booking_accepted';
  exception when raise_exception then if sqlerrm <> 'slot_unavailable' then raise; end if; end;

  booking := public.create_temporary_reservation(p_slot=>another_slot,p_name=>'Direct clinic',p_email=>'direct-clinic@example.invalid',p_phone=>'21999999999',p_birth_date=>date '1998-05-12',p_age=>28::smallint,p_academy=>null);
  if booking.academy_id is distinct from clinic.id then raise exception 'direct_clinic_booking_broken'; end if;
  select id into strict another_slot from public.get_available_slots('online',null) limit 1;
  booking := public.create_temporary_reservation(p_slot=>another_slot,p_name=>'Online store',p_email=>'online-store@example.invalid',p_phone=>'21999999999',p_birth_date=>date '1998-05-12',p_age=>28::smallint,p_academy=>store_two.id);
  if booking.academy_id is distinct from store_two.id or booking.mode <> 'online' then raise exception 'online_store_booking_broken'; end if;
  update public.reservations set status='confirmed' where id=booking.id;
  select * into strict payload from public.calendar_event_payload(booking.id);
  if payload.unit_name <> 'Zoom' or payload.unit_address is not null or payload.partner_name is distinct from store_two.name then raise exception 'online_confirmation_broken'; end if;

  if has_function_privilege('anon','public.create_temporary_reservation(uuid,text,text,text,date,smallint,uuid,text,text)','execute')
    or has_function_privilege('authenticated','public.get_available_slots(text,uuid)','execute')
  then raise exception 'booking_rpc_privileges_changed'; end if;
end;
$$;
rollback;
select 'PASS: shared slots, store origin, no duplicate reservations, physical/Zoom payloads, disabled/mismatched locations, direct clinic, YouFit, private RPCs; rolled back' as verification;
