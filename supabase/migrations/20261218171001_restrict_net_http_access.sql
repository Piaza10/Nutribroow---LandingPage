-- Attempt to restrict outbound HTTP to trusted database roles.
-- On hosted Supabase these functions can be owned by supabase_admin.
-- In that case postgres cannot change their ACLs. Verify ownership and
-- privileges after applying. The net schema must remain outside the Data API.
revoke execute on function net.http_get(text,jsonb,jsonb,integer) from public, anon, authenticated;
revoke execute on function net.http_post(text,jsonb,jsonb,jsonb,integer) from public, anon, authenticated;
revoke execute on function net.http_delete(text,jsonb,jsonb,integer,jsonb) from public, anon, authenticated;
revoke execute on function net.http_collect_response(bigint,boolean) from public, anon, authenticated;
grant execute on function net.http_get(text,jsonb,jsonb,integer) to postgres, service_role;
grant execute on function net.http_post(text,jsonb,jsonb,jsonb,integer) to postgres, service_role;
grant execute on function net.http_delete(text,jsonb,jsonb,integer,jsonb) to postgres, service_role;
grant execute on function net.http_collect_response(bigint,boolean) to postgres, service_role;
