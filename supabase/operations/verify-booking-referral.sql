-- Run after the referral migration. All fixture writes are rolled back.
begin;
do $$
declare
  academy uuid;
  slot_id uuid;
  first_res public.reservations;
  second_res public.reservations;
  payload record;
begin
  select id into strict academy from public.partner_academies where code = 'youfit-santissimo' and active;
  select id into strict slot_id from public.get_available_slots('presencial', academy) limit 1;
  first_res := public.create_temporary_reservation(
    p_slot => slot_id, p_name => 'Referral Verification', p_email => 'referral-verification@example.invalid',
    p_phone => '21999999999', p_birth_date => date '1998-05-12', p_age => 28::smallint,
    p_academy => academy, p_referrer_name => ' João Professor ', p_referrer_academy => ' Academia & Saúde '
  );
  if first_res.referrer_name is distinct from 'João Professor' or first_res.referrer_academy is distinct from 'Academia & Saúde' then
    raise exception 'referral_persistence_failed';
  end if;
  begin
    perform public.create_temporary_reservation(
      p_slot => slot_id, p_name => 'Duplicate Verification', p_email => 'duplicate@example.invalid',
      p_phone => '21999999999', p_birth_date => date '1998-05-12', p_age => 28::smallint, p_academy => academy
    );
    raise exception 'duplicate_slot_was_accepted';
  exception when raise_exception then
    if sqlerrm <> 'slot_unavailable' then raise; end if;
  end;
  update public.reservations set status = 'confirmed' where id = first_res.id;
  select * into strict payload from public.calendar_event_payload(first_res.id);
  if payload.referrer_name is distinct from first_res.referrer_name or payload.referrer_academy is distinct from first_res.referrer_academy then
    raise exception 'calendar_referral_failed';
  end if;
  select * into strict payload from public.claim_confirmation_email_payload(first_res.id);
  if payload.referrer_name is distinct from first_res.referrer_name or payload.referrer_academy is distinct from first_res.referrer_academy then
    raise exception 'email_referral_failed';
  end if;
  if exists(select 1 from public.claim_confirmation_email_payload(first_res.id)) then
    raise exception 'email_idempotency_failed';
  end if;
  select id into strict slot_id from public.get_available_slots('presencial', academy) limit 1;
  second_res := public.create_temporary_reservation(
    p_slot => slot_id, p_name => 'No Referral Verification', p_email => 'no-referral@example.invalid',
    p_phone => '21999999999', p_birth_date => date '1998-05-12', p_age => 28::smallint, p_academy => academy
  );
  if second_res.referrer_name is not null or second_res.referrer_academy is not null then
    raise exception 'legacy_default_failed';
  end if;
  begin
    perform public.create_temporary_reservation(
      p_slot => slot_id, p_name => 'Invalid Referral Verification', p_email => 'invalid-referral@example.invalid',
      p_phone => '21999999999', p_birth_date => date '1998-05-12', p_age => 28::smallint,
      p_academy => academy, p_referrer_name => repeat('x', 121)
    );
    raise exception 'oversized_referral_was_accepted';
  exception when raise_exception then
    if sqlerrm <> 'invalid_referral' then raise; end if;
  end;
end;
$$;
rollback;
select 'PASS: persistence, legacy defaults, length validation, slot conflict, email/calendar payloads and email idempotency; fixtures rolled back' as verification;
