-- Fix: ARGB colors like 0xFF4CAF50 don't fit in int4, which made every new
-- sign-in fail when the profile row was created. Safe to run more than once.
alter table public.profiles alter column avatar_color type bigint;

-- Newer Supabase projects don't expose new tables to API roles by default.
-- Signed-in users (including anonymous sign-ins) get table access here;
-- row-level security from 0001 still decides which rows they can touch.
-- Logged-out visitors (anon) get nothing.

grant usage on schema public to authenticated;

grant select, insert, update, delete on
  public.profiles, public.groups, public.group_members, public.bills,
  public.bill_items, public.item_shares, public.payments
to authenticated;

grant execute on function
  public.join_group(text),
  public.is_member(uuid), public.is_head(uuid), public.bill_group(uuid),
  public.bill_is_open(uuid), public.can_edit_debt(uuid, uuid), public.shares_group_with(uuid)
to authenticated;

-- Only signed-in users may join groups.
revoke execute on function public.join_group(text) from anon, public;
