# Bootstrap the first Kerdo administrator

Provider applications must be approved by a trusted administrator. No user can grant themselves the admin or provider role from the mobile app.

## One-time setup

1. Create the intended administrator account through Kerdo/Supabase Auth and verify its email.
2. Open the Supabase project SQL Editor as the project owner.
3. Replace the email placeholder and run this statement:

```sql
insert into kerdo_private.user_roles (user_id, role, granted_by)
select id, 'admin', id
from auth.users
where lower(email) = lower('YOUR_ADMIN_EMAIL')
on conflict (user_id, role) do nothing;
```

4. Confirm the role is assigned:

```sql
select users.email, roles.role, roles.granted_at
from kerdo_private.user_roles as roles
join auth.users as users on users.id = roles.user_id
where roles.role = 'admin'
  and lower(users.email) = lower('YOUR_ADMIN_EMAIL');
```

5. Sign out and sign in again in Kerdo. The Profile page will show **Verifikasi penyedia** for the administrator.

Only the project owner should run the bootstrap SQL. Never grant roles through user metadata, public app screens, or client-side code. Keep the number of administrators small and revoke access promptly when an administrator no longer needs it.
