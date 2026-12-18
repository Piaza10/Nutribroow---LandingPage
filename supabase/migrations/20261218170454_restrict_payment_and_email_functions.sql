-- These routines are called only by trusted Edge Functions using service_role.
revoke all on function public.apply_mercado_pago_payment(uuid,text,text,integer,text) from public, anon, authenticated;
revoke all on function public.create_payment_checkout(uuid,text) from public, anon, authenticated;
revoke all on function public.complete_confirmation_email(uuid,text,text) from public, anon, authenticated;
grant execute on function public.apply_mercado_pago_payment(uuid,text,text,integer,text) to service_role;
grant execute on function public.create_payment_checkout(uuid,text) to service_role;
grant execute on function public.complete_confirmation_email(uuid,text,text) to service_role;
