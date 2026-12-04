-- The head chooses whether payments need their OK, or count as soon as
-- someone marks them paid. Safe to run more than once.

alter table public.groups
  add column if not exists payments_need_approval boolean not null default true;

-- New payments: confirmed straight away when the group doesn't need approval,
-- otherwise always start unconfirmed (nobody can approve their own payment).
create or replace function public.set_payment_confirmed() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.confirmed := not exists (
    select 1 from bills b join groups g on g.id = b.group_id
    where b.id = new.bill_id and g.payments_need_approval
  );
  return new;
end $$;

drop trigger if exists payments_set_confirmed on public.payments;
create trigger payments_set_confirmed before insert on public.payments
  for each row execute function public.set_payment_confirmed();

-- Only the head approves payments.
drop policy if exists "receiver or head confirms" on public.payments;
drop policy if exists "head confirms" on public.payments;
create policy "head confirms" on public.payments for update
  using (public.is_head(public.bill_group(bill_id)));

-- Turning approval off counts every waiting payment in the group.
create or replace function public.confirm_waiting_payments() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.payments_need_approval and not new.payments_need_approval then
    update payments p set confirmed = true
    from bills b
    where p.bill_id = b.id and b.group_id = new.id and not p.confirmed;
  end if;
  return new;
end $$;

drop trigger if exists groups_confirm_waiting on public.groups;
create trigger groups_confirm_waiting after update of payments_need_approval on public.groups
  for each row execute function public.confirm_waiting_payments();
