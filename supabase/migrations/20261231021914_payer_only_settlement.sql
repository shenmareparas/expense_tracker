-- A payer may confirm receipt without gaining edit access.
alter policy split_creator_update on public.split_expenses
  using ((select auth.uid()) in (created_by,payer_id))
  with check ((select auth.uid()) in (created_by,payer_id));

create function tracker_private.guard_split_changes() returns trigger
language plpgsql set search_path='' as $$
declare actor uuid := auth.uid();
begin
  if tg_op='INSERT' then
    if new.status is distinct from 'pending' then
      raise exception 'New splits must start pending' using errcode='42501';
    end if;
    return new;
  end if;
  if new.created_by is distinct from old.created_by or
     (actor is distinct from old.created_by and
       (to_jsonb(new)-'status') is distinct from (to_jsonb(old)-'status')) then
    raise exception 'Only the creator can edit this expense' using errcode='42501';
  end if;
  if new.status is distinct from old.status and
     (actor is distinct from old.payer_id or new.payer_id is distinct from old.payer_id) then
    raise exception 'Only the payer can change settlement status' using errcode='42501';
  end if;
  return new;
end $$;
revoke execute on function tracker_private.guard_split_changes() from public,anon,authenticated;
create trigger guard_split_changes before insert or update on public.split_expenses
  for each row execute function tracker_private.guard_split_changes();

-- Roll back the entire batch if any share is stale or belongs to another payer.
create function public.set_split_status(p_ids uuid[],p_status text) returns void
language plpgsql security invoker set search_path='' as $$
declare affected int;
begin
  update public.split_expenses set status=p_status
    where id=any(p_ids) and payer_id=auth.uid() and status<>p_status;
  get diagnostics affected=row_count;
  if affected=0 or affected<>cardinality(p_ids) then
    raise exception 'Only the payer can settle current shares. Refresh and retry.' using errcode='42501';
  end if;
end $$;
revoke execute on function public.set_split_status(uuid[],text) from public,anon;
grant execute on function public.set_split_status(uuid[],text) to authenticated;
