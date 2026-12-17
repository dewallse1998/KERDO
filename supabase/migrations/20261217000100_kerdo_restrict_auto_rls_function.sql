-- Keep the Supabase event trigger active while removing direct API execution grants.
-- Event triggers execute through their registered event-trigger object; clients do not need EXECUTE.
begin;
revoke all on function public.rls_auto_enable() from public, anon, authenticated;
commit;
