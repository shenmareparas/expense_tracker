-- Allow the net creditor (the person owed money) to settle up all pending
-- shares with a partner, including counter-shares paid by the partner, and to
-- undo that exact settlement batch. Individual share updates and direct table
-- writes remain restricted to the payer.

create or replace function tracker_private.guard_split_changes()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  allowed_partner text := coalesce(current_setting('tracker.net_settle_partner', true), '');
begin
  if tg_op = 'INSERT' then
    if new.status is distinct from 'pending' then
      raise exception 'New splits must start pending' using errcode = '42501';
    end if;
    return new;
  end if;

  if new.created_by is distinct from old.created_by or
     (actor is distinct from old.created_by and
       (to_jsonb(new) - 'status') is distinct from (to_jsonb(old) - 'status')) then
    raise exception 'Only the creator can edit this expense' using errcode = '42501';
  end if;

  if new.status is distinct from old.status and
     (new.payer_id is distinct from old.payer_id or
       (actor is distinct from old.payer_id and
         allowed_partner not in (old.payer_id::text, old.borrower_id::text))) then
    raise exception 'Only the payer can change settlement status' using errcode = '42501';
  end if;

  return new;
end $$;

revoke execute on function tracker_private.guard_split_changes() from public, anon, authenticated;

create or replace function tracker_private.set_split_status(p_ids uuid[], p_status text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  v_ids uuid[];
  v_affected int;
  v_all_actor_paid boolean;
  v_partner_count int;
  v_partner uuid;
  v_expected_count int;
  v_net_balance numeric;
  v_all_current boolean;
begin
  if actor is null or coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if p_status is distinct from 'pending' and p_status is distinct from 'settled' then
    raise exception 'Invalid settlement status' using errcode = '22023';
  end if;

  select array_agg(distinct x) into v_ids
  from unnest(coalesce(p_ids, array[]::uuid[])) as x
  where x is not null;

  if v_ids is null or cardinality(v_ids) = 0 then
    raise exception 'No split shares provided' using errcode = '22023';
  end if;

  -- Lock target rows in a stable order to prevent concurrent settle races.
  perform 1
  from public.split_expenses
  where id = any(v_ids)
  order by id
  for update;

  select
    count(*),
    bool_and(status <> p_status),
    bool_and(payer_id = actor),
    count(distinct case when payer_id = actor then borrower_id when borrower_id = actor then payer_id end),
    min(case when payer_id = actor then borrower_id::text when borrower_id = actor then payer_id::text end)::uuid,
    coalesce(sum(case when payer_id = actor then amount else -amount end), 0)
  into
    v_affected,
    v_all_current,
    v_all_actor_paid,
    v_partner_count,
    v_partner,
    v_net_balance
  from public.split_expenses
  where id = any(v_ids)
    and actor in (payer_id, borrower_id);

  if v_affected <> cardinality(v_ids) or not coalesce(v_all_current, false) then
    raise exception 'Only the payer or net creditor can settle current shares. Refresh and retry.' using errcode = '42501';
  end if;

  -- Fast path: caller is the payer on every requested share (single or bulk).
  if v_all_actor_paid then
    update public.split_expenses
    set status = p_status
    where id = any(v_ids)
      and payer_id = actor
      and status <> p_status;

    get diagnostics v_affected = row_count;
    if v_affected <> cardinality(v_ids) then
      raise exception 'Only the payer can settle current shares. Refresh and retry.' using errcode = '42501';
    end if;
    return;
  end if;

  -- Mixed-direction settle-up/undo: must be a single partner pair where the
  -- caller is strictly owed money (net balance > 0).
  if v_partner_count <> 1 or v_partner is null or v_net_balance <= 0.005 then
    raise exception 'Only the person owed money can settle up mixed expenses.' using errcode = '42501';
  end if;

  if p_status = 'settled' then
    -- Ensure the request covers every pending share between actor and partner
    -- so a borrower cannot cherry-pick a subset.
    select count(*) into v_expected_count
    from public.split_expenses
    where status = 'pending'
      and (
        (payer_id = actor and borrower_id = v_partner)
        or (borrower_id = actor and payer_id = v_partner)
      );

    if v_expected_count <> cardinality(v_ids) then
      raise exception 'Pending expenses changed. Refresh and retry.' using errcode = '42501';
    end if;
  end if;

  perform set_config('tracker.net_settle_partner', v_partner::text, true);
  update public.split_expenses
  set status = p_status
  where id = any(v_ids)
    and (
      (payer_id = actor and borrower_id = v_partner)
      or (borrower_id = actor and payer_id = v_partner)
    )
    and status <> p_status;
  get diagnostics v_affected = row_count;
  perform set_config('tracker.net_settle_partner', '', true);

  if v_affected <> cardinality(v_ids) then
    raise exception 'Settlement failed. Refresh and retry.' using errcode = '42501';
  end if;
end $$;

revoke execute on function tracker_private.set_split_status(uuid[], text) from public, anon;
grant execute on function tracker_private.set_split_status(uuid[], text) to authenticated;

create or replace function public.set_split_status(p_ids uuid[], p_status text)
returns void
language sql
security invoker
set search_path = ''
as $$
  select tracker_private.set_split_status(p_ids, p_status);
$$;

revoke execute on function public.set_split_status(uuid[], text) from public, anon;
grant execute on function public.set_split_status(uuid[], text) to authenticated;
