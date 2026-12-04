-- Payment options per session, the option used on each payment, and receipt
-- photos attached to individual items. Safe to run more than once.

-- Which ways of paying the session accepts, e.g. {Cash,GCash}. Empty = any.
alter table public.bills add column if not exists payment_methods text[] not null default '{}';

-- How a payment was made (one of the session's payment_methods).
alter table public.payments add column if not exists method text;

-- Receipt photos for a single item, e.g. a separate receipt for drinks.
-- Files live in the private `receipts` bucket under {group_id}/...
create table if not exists public.item_attachments (
  id           uuid primary key default gen_random_uuid(),
  item_id      uuid not null references public.bill_items(id) on delete cascade,
  bill_id      uuid not null references public.bills(id) on delete cascade,
  path         text not null,
  uploaded_by  uuid not null default auth.uid() references public.profiles(id),
  created_at   timestamptz not null default now()
);
create index if not exists item_attachments_bill_id_idx on public.item_attachments (bill_id);

alter table public.item_attachments enable row level security;
alter table public.item_attachments replica identity full;

drop policy if exists "members see attachments" on public.item_attachments;
create policy "members see attachments" on public.item_attachments for select
  using (public.is_member(public.bill_group(bill_id)));

-- Anyone in the group can attach a receipt to an item while the session is open.
drop policy if exists "members attach receipts" on public.item_attachments;
create policy "members attach receipts" on public.item_attachments for insert
  with check (
    uploaded_by = auth.uid()
    and public.is_member(public.bill_group(bill_id))
    and public.bill_is_open(bill_id)
    and exists (select 1 from public.bill_items i where i.id = item_id and i.bill_id = item_attachments.bill_id)
  );

-- The uploader, the session's creator or the group head can remove one.
drop policy if exists "uploader creator or head removes" on public.item_attachments;
create policy "uploader creator or head removes" on public.item_attachments for delete
  using (
    uploaded_by = auth.uid()
    or public.is_head(public.bill_group(bill_id))
    or exists (select 1 from public.bills b where b.id = bill_id and b.created_by = auth.uid())
  );

grant select, insert, delete on public.item_attachments to authenticated;

do $$ begin
  alter publication supabase_realtime add table public.item_attachments;
exception when duplicate_object then null;
end $$;
