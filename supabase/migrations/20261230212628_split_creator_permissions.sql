alter table public.split_expenses add column created_by uuid default auth.uid();

-- Legacy custom friends belong to the account that recorded the split.
update public.split_expenses s
set created_by = coalesce((
  select f.user_id from public.custom_friends f
  where (f.id = s.payer_id and f.user_id = s.borrower_id)
     or (f.id = s.borrower_id and f.user_id = s.payer_id)
), s.payer_id);
alter table public.split_expenses alter column created_by set not null;
alter table public.split_expenses enable row level security;

-- Keep the existing participant and non-anonymous policies in effect.
create policy split_creator_insert on public.split_expenses as restrictive
  for insert with check (created_by = (select auth.uid()));
create policy split_creator_update on public.split_expenses as restrictive
  for update using (created_by = (select auth.uid()))
  with check (created_by = (select auth.uid()));
create policy split_creator_delete on public.split_expenses as restrictive
  for delete using (created_by = (select auth.uid()));

create or replace function public.replace_split_group(p_old_ids uuid[], p_rows jsonb)
returns setof public.split_expenses
language plpgsql security invoker set search_path = ''
as $$
declare
  old_rows public.split_expenses[];
begin
  with removed as (
    delete from public.split_expenses
    where id = any(p_old_ids) and created_by = auth.uid()
    returning *
  )
  select array_agg(r::public.split_expenses) into old_rows from removed r;

  -- An exception rolls back the entire deletion for mixed or stale groups.
  if old_rows is null or cardinality(old_rows) <> cardinality(p_old_ids) then
    raise exception 'Split unavailable or read-only' using errcode = '42501';
  end if;

  return query
  insert into public.split_expenses
    (payer_id, borrower_id, amount, total_amount, description, category, status, expense_date)
  select r.payer_id, r.borrower_id, r.amount, r.total_amount, r.description,
    coalesce(r.category, 'General'),
    case when exists (
      select 1 from unnest(old_rows) o
      where o.payer_id = r.payer_id and o.borrower_id = r.borrower_id
        and o.status = 'settled' and abs(o.amount - r.amount) < 0.05
    ) then 'settled' else coalesce(r.status, 'pending') end,
    r.expense_date
  from jsonb_populate_recordset(null::public.split_expenses, p_rows) r
  where r.borrower_id <> r.payer_id and r.amount > 0
  returning *;
end;
$$;
