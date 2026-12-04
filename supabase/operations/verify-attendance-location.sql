-- Test fixtures are visible only to this transaction and are rolled back.
begin;
do $$
declare
  academy public.partner_academies;
  store public.partner_academies;
  chosen_slot uuid;
  fake_slot uuid;
  booking public.reservations;
  payload record;
begin
  select * into strict academy from public.partner_academies where code='youfit-santissimo';
  select * into strict store from public.partner_academies where code='parceiro-05';
  if not academy.in_person_enabled or store.in_person_enabled or store.address <> '' then raise exception 'wrong_partner_configuration'; end if;
  if (select count(*) from public.partner_academies where code in ('parceiro-05','parceiro-06') and not in_person_enabled and address='')<>2 then raise exception 'wrong_store_configuration'; end if;

  select id into strict chosen_slot from public.get_available_slots('presencial',academy.id) limit 1;
  booking := public.create_temporary_reservation(p_slot=>chosen_slot,p_name=>'Location verification',p_email=>'location-verification@example.invalid',p_phone=>'21999999999',p_birth_date=>date '1998-05-12',p_age=>28::smallint,p_academy=>academy.id,p_referrer_name=>'João',p_referrer_academy=>'Academia que indicou');
  update public.reservations set status='confirmed' where id=booking.id;
  select * into strict payload from public.calendar_event_payload(booking.id);
  if payload.unit_name is distinct from academy.name or payload.unit_address is distinct from academy.address or payload.referrer_name <> 'João' then raise exception 'physical_calendar_location_failed'; end if;
  select * into strict payload from public.claim_confirmation_email_payload(booking.id);
  if payload.unit_name is distinct from academy.name or payload.unit_address is distinct from academy.address then raise exception 'physical_email_location_failed'; end if;

  select id into strict chosen_slot from public.get_available_slots('online',null) limit 1;
  booking := public.create_temporary_reservation(p_slot=>chosen_slot,p_name=>'Online store verification',p_email=>'store-verification@example.invalid',p_phone=>'21999999999',p_birth_date=>date '1998-05-12',p_age=>28::smallint,p_academy=>store.id);
  if booking.mode <> 'online' or booking.academy_id is distinct from store.id then raise exception 'store_origin_lost'; end if;
  update public.reservations set status='confirmed' where id=booking.id;
  select * into strict payload from public.calendar_event_payload(booking.id);
  if payload.unit_name <> 'Zoom' or payload.unit_address is not null or payload.partner_name <> store.name then raise exception 'online_calendar_location_failed'; end if;
  select * into strict payload from public.claim_confirmation_email_payload(booking.id);
  if payload.unit_name <> 'Zoom' or payload.unit_address is not null then raise exception 'online_email_location_failed'; end if;

  insert into public.availability_slots(mode,academy_id,starts_at,ends_at,active)
  values('presencial',store.id,now()+interval '4 days',now()+interval '4 days 45 minutes',true) returning id into fake_slot;
  if exists(select 1 from public.get_available_slots('presencial',store.id)) then raise exception 'store_physical_slot_exposed'; end if;
  begin
    perform public.create_temporary_reservation(p_slot=>fake_slot,p_name=>'Blocked verification',p_email=>'blocked-verification@example.invalid',p_phone=>'21999999999',p_birth_date=>date '1998-05-12',p_age=>28::smallint,p_academy=>store.id);
    raise exception 'store_physical_booking_accepted';
  exception when raise_exception then
    if sqlerrm <> 'slot_unavailable' then raise; end if;
  end;
end;
$$;
rollback;
select 'PASS: academy location/address, pending-partner online origin, Zoom metadata, physical pending-partner blocking; fixtures rolled back' as verification;
