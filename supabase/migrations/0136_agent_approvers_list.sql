-- 0136: sales agents, phase 5d. platform_users can only be read by their owner (RLS), so the approver screen needs a definer list.
-- WHAT: admin_platform_approvers() (super_admin only): active platform users with email, role and whether they may decide agent bookings.
-- ROLLBACK: drop function public.admin_platform_approvers().
set search_path = public, extensions;

create function public.admin_platform_approvers() returns table (user_id uuid, email text, role text, can_decide boolean) language plpgsql stable security definer set search_path = '' as $$
begin
  perform app_private.assert_platform(array['super_admin']);
  return query select u.user_id, p.email::text, u.role, u.can_decide_agent_bookings from public.platform_users u join public.profiles p on p.id = u.user_id where u.is_active order by p.email;
end $$;
revoke all on function public.admin_platform_approvers() from public, anon;
grant execute on function public.admin_platform_approvers() to authenticated;
