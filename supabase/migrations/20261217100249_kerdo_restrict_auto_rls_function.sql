-- Preserve Supabase's RLS auto-enable DDL trigger but prevent direct API execution.
-- Local Supabase may not install this hosted event-trigger helper, so guard its presence.
begin;
do $migration$
begin
  if pg_catalog.to_regprocedure('public.rls_auto_enable()') is not null then
    execute 'revoke all on function public.rls_auto_enable() from public, anon, authenticated';
  end if;
end
$migration$;
commit;
