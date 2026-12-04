-- Hatily schema. Run in the Supabase SQL editor or with `supabase db push`.
-- Enable "Anonymous sign-ins" under Authentication > Providers.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------- tables

create table public.profiles (
  id            uuid primary key references auth.users(id) on delete cascade,
  display_name  text not null default 'Friend' check (char_length(display_name) between 1 and 40),
  avatar_emoji  text not null default '🙂',
  avatar_color  bigint not null default 4283215696, -- 0xFF4CAF50 (ARGB needs more than int4)
  avatar_path   text,
  updated_at    timestamptz not null default now()
);

create table public.groups (
  id             uuid primary key default gen_random_uuid(),
  name           text not null check (char_length(name) between 1 and 60),
  head_id        uuid not null references public.profiles(id),
  invite_code    text not null unique default upper(substr(encode(gen_random_bytes(6), 'hex'), 1, 6)),
  -- 'members': everyone picks their own items and records their own payments.
  -- 'head_only': only the head user can change who owes what.
  debt_policy    text not null default 'members' check (debt_policy in ('members', 'head_only')),
  require_proof  boolean not null default false,
  created_at     timestamptz not null default now()
);

create table public.group_members (
  group_id   uuid not null references public.groups(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  joined_at  timestamptz not null default now(),
  primary key (group_id, user_id)
);

create table public.bills (
  id            uuid primary key default gen_random_uuid(),
  group_id      uuid not null references public.groups(id) on delete cascade,
  title         text not null check (char_length(title) between 1 and 80),
  created_by    uuid not null references public.profiles(id),
  paid_by       uuid not null references public.profiles(id),
  status        text not null default 'open' check (status in ('open', 'closed')),
  receipt_text  text,
  receipt_path  text,
  created_at    timestamptz not null default now(),
  closed_at     timestamptz
);

create table public.bill_items (
  id        uuid primary key default gen_random_uuid(),
  bill_id   uuid not null references public.bills(id) on delete cascade,
  name      text not null,
  price     numeric(12,2) not null check (price >= 0),
  position  int not null default 0
);

-- Who shared an item. An item's price is split equally between its sharers.
create table public.item_shares (
  item_id  uuid not null references public.bill_items(id) on delete cascade,
  bill_id  uuid not null references public.bills(id) on delete cascade,
  user_id  uuid not null references public.profiles(id) on delete cascade,
  primary key (item_id, user_id)
);

create table public.payments (
  id          uuid primary key default gen_random_uuid(),
  bill_id     uuid not null references public.bills(id) on delete cascade,
  from_user   uuid not null references public.profiles(id),
  to_user     uuid not null references public.profiles(id),
  amount      numeric(12,2) not null check (amount > 0),
  proof_path  text,
  confirmed   boolean not null default false,
  created_by  uuid not null default auth.uid() references public.profiles(id),
  created_at  timestamptz not null default now()
);

create index on public.bills (group_id);
create index on public.bill_items (bill_id);
create index on public.item_shares (bill_id);
create index on public.payments (bill_id);

-- ---------------------------------------------------------------- helpers

create or replace function public.is_member(gid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from group_members where group_id = gid and user_id = auth.uid());
$$;

create or replace function public.is_head(gid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from groups where id = gid and head_id = auth.uid());
$$;

create or replace function public.bill_group(bid uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select group_id from bills where id = bid;
$$;

create or replace function public.bill_is_open(bid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from bills where id = bid and status = 'open');
$$;

-- Can the caller change shares/payments that belong to `target` on this bill?
create or replace function public.can_edit_debt(bid uuid, target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from bills b join groups g on g.id = b.group_id
    where b.id = bid and b.status = 'open'
      and (
        g.head_id = auth.uid()
        or b.created_by = auth.uid()
        or (g.debt_policy = 'members' and target = auth.uid())
      )
  );
$$;

-- Profiles of people I share a group with.
create or replace function public.shares_group_with(other uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from group_members a join group_members b on a.group_id = b.group_id
    where a.user_id = auth.uid() and b.user_id = other
  );
$$;

-- Join with an invite code. Returns the group id.
create or replace function public.join_group(code text) returns uuid
language plpgsql security definer set search_path = public as $$
declare gid uuid;
begin
  select id into gid from groups where invite_code = upper(trim(code));
  if gid is null then raise exception 'No group with that code'; end if;
  insert into group_members (group_id, user_id) values (gid, auth.uid()) on conflict do nothing;
  return gid;
end $$;

-- Creating a group makes the creator its head and first member.
create or replace function public.add_head_as_member() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into group_members (group_id, user_id) values (new.id, new.head_id) on conflict do nothing;
  return new;
end $$;

create trigger groups_add_head after insert on public.groups
  for each row execute function public.add_head_as_member();

-- New auth user gets a profile automatically.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id) values (new.id) on conflict do nothing;
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Proof is required on payments when the group says so.
create or replace function public.check_payment_proof() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.proof_path is null and exists (
    select 1 from bills b join groups g on g.id = b.group_id
    where b.id = new.bill_id and g.require_proof
  ) then
    raise exception 'This group needs a photo of the payment';
  end if;
  return new;
end $$;

create trigger payments_require_proof before insert on public.payments
  for each row execute function public.check_payment_proof();

-- ---------------------------------------------------------------- RLS

alter table public.profiles      enable row level security;
alter table public.groups        enable row level security;
alter table public.group_members enable row level security;
alter table public.bills         enable row level security;
alter table public.bill_items    enable row level security;
alter table public.item_shares   enable row level security;
alter table public.payments      enable row level security;

create policy "see self and groupmates" on public.profiles for select
  using (id = auth.uid() or public.shares_group_with(id));
create policy "edit own profile" on public.profiles for update
  using (id = auth.uid()) with check (id = auth.uid());

create policy "members see group" on public.groups for select using (head_id = auth.uid() or public.is_member(id));
create policy "anyone creates group as head" on public.groups for insert with check (head_id = auth.uid());
create policy "head edits group" on public.groups for update using (head_id = auth.uid()) with check (head_id = auth.uid());
create policy "head deletes group" on public.groups for delete using (head_id = auth.uid());

create policy "members see members" on public.group_members for select using (public.is_member(group_id));
create policy "leave or head removes" on public.group_members for delete
  using (user_id = auth.uid() or public.is_head(group_id));

create policy "members see bills" on public.bills for select using (public.is_member(group_id));
create policy "members create bills" on public.bills for insert
  with check (created_by = auth.uid() and public.is_member(group_id));
-- Only the person who set up the bill can edit or close it.
create policy "creator edits bill" on public.bills for update using (created_by = auth.uid());
create policy "creator or head deletes bill" on public.bills for delete
  using (created_by = auth.uid() or public.is_head(group_id));

create policy "members see items" on public.bill_items for select using (public.is_member(public.bill_group(bill_id)));
create policy "creator manages items" on public.bill_items for all
  using (public.bill_is_open(bill_id) and exists (select 1 from bills b where b.id = bill_id and b.created_by = auth.uid()))
  with check (public.bill_is_open(bill_id) and exists (select 1 from bills b where b.id = bill_id and b.created_by = auth.uid()));

create policy "members see shares" on public.item_shares for select using (public.is_member(public.bill_group(bill_id)));
create policy "add share if allowed" on public.item_shares for insert
  with check (public.can_edit_debt(bill_id, user_id)
              and exists (select 1 from bill_items i where i.id = item_id and i.bill_id = item_shares.bill_id));
create policy "remove share if allowed" on public.item_shares for delete using (public.can_edit_debt(bill_id, user_id));

create policy "members see payments" on public.payments for select using (public.is_member(public.bill_group(bill_id)));
create policy "record payment if allowed" on public.payments for insert
  with check (created_by = auth.uid() and public.can_edit_debt(bill_id, from_user));
-- The person being paid, or the head, confirms a payment.
create policy "receiver or head confirms" on public.payments for update
  using (to_user = auth.uid() or public.is_head(public.bill_group(bill_id)));
create policy "payer or head removes unconfirmed" on public.payments for delete
  using (not confirmed and (created_by = auth.uid() or public.is_head(public.bill_group(bill_id))));

-- ---------------------------------------------------------------- realtime

-- Filtered realtime streams (e.g. bill_id = X) only see deletes when the
-- old row is replicated in full.
alter table public.group_members replica identity full;
alter table public.bills         replica identity full;
alter table public.bill_items    replica identity full;
alter table public.item_shares   replica identity full;
alter table public.payments      replica identity full;

alter publication supabase_realtime add table
  public.groups, public.group_members, public.bills, public.bill_items, public.item_shares, public.payments, public.profiles;

-- ---------------------------------------------------------------- storage
-- avatars: public, path {user_id}/file. receipts & proofs: private, path {group_id}/file.

insert into storage.buckets (id, name, public) values
  ('avatars', 'avatars', true), ('receipts', 'receipts', false), ('proofs', 'proofs', false)
on conflict (id) do nothing;

create policy "upload own avatar" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "replace own avatar" on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "group members read files" on storage.objects for select to authenticated
  using (bucket_id in ('receipts', 'proofs') and public.is_member(((storage.foldername(name))[1])::uuid));
create policy "group members upload files" on storage.objects for insert to authenticated
  with check (bucket_id in ('receipts', 'proofs') and public.is_member(((storage.foldername(name))[1])::uuid));
