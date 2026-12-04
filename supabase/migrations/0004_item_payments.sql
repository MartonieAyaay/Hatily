-- Paying for a single item: a payment can point at the item it covers.
-- Safe to run more than once.
alter table public.payments
  add column if not exists item_id uuid references public.bill_items(id) on delete set null;

-- One item payment per person per item.
create unique index if not exists payments_one_per_item_person
  on public.payments (item_id, from_user) where item_id is not null;
