-- Expose a minimal, non-sensitive admin capability check for the mobile UI.
-- Approval authority remains enforced inside kerdo_review_provider_application.

begin;

create or replace function public.kerdo_is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
    select kerdo_private.current_user_has_role('admin');
$function$;

revoke all on function public.kerdo_is_admin() from public, anon, authenticated;
grant execute on function public.kerdo_is_admin() to authenticated;

commit;
