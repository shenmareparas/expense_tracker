create schema if not exists tracker_private;
revoke all on schema tracker_private from public, anon, authenticated;

create table public.activity_events (
  id bigint generated always as identity primary key,
  happened_at timestamptz not null default clock_timestamp(),
  actor uuid, actor_name text, audience uuid[] not null,
  kind text not null, action text not null, item_id uuid,
  before_data jsonb, after_data jsonb
);
alter table public.activity_events enable row level security;
revoke all on public.activity_events from public, anon, authenticated;
grant select on public.activity_events to authenticated;
create policy own_activity on public.activity_events for select to authenticated
 using (audience @> array[(select auth.uid())] and
   not coalesce(((select auth.jwt())->>'is_anonymous')::boolean,false));
create index activity_audience on public.activity_events using gin(audience);
create index activity_item on public.activity_events(kind,item_id,id desc);

-- One locked counter per actor and bucket. Store only the last minute of hits.
create table tracker_private.limits (
  actor uuid, bucket text, hits timestamptz[] not null, primary key(actor,bucket)
);
create function tracker_private.consume(bucket_name text, max_hits int)
returns void language plpgsql set search_path='' as $$
declare n int;
begin
  insert into tracker_private.limits as l values(auth.uid(),bucket_name,array[clock_timestamp()])
  on conflict(actor,bucket) do update set hits =
    array(select h from unnest(l.hits) h where h > clock_timestamp()-interval '1 minute') || clock_timestamp()
  returning cardinality(hits) into n;
  if n > max_hits then
    raise exception 'Too many requests. Try again in a minute.' using errcode='P0001';
  end if;
end $$;

create policy related_profiles on public.profiles as restrictive for select
 using (id = (select auth.uid()) or exists (
   select 1 from public.split_expenses s where profiles.id in (s.payer_id,s.borrower_id)
   and (select auth.uid()) in (s.payer_id,s.borrower_id)));
-- Look up the verified account email, never a self-edited profile address.
create function tracker_private.find_split_partner(address text)
returns table(id uuid,email text,name text)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise insufficient_privilege;
  end if;
  perform tracker_private.consume('lookup',30);
  return query select p.id,u.email::text,p.name from auth.users u
    join public.profiles p on p.id=u.id
    where lower(u.email)=lower(trim(address)) and u.email_confirmed_at is not null
      and u.deleted_at is null and u.id<>auth.uid() limit 1;
end $$;

create function tracker_private.capture_expense() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  a uuid := auth.uid();
  b jsonb := to_jsonb(old);
  d jsonb := to_jsonb(new);
  r jsonb := coalesce(d,b);
  viewers uuid[];
  partner uuid;
  entity text := case when tg_table_name='transactions' then 'transaction' else 'split' end;
  verb text := case tg_op when 'INSERT' then 'created' when 'UPDATE' then 'edited' else 'deleted' end;
  omit text[] := array['id','user_id','created_by','created_at','borrower_id','payer_id'];
begin
  if tg_op='UPDATE' and old.id<>new.id then raise exception 'Cannot change record identity'; end if;
  if entity='split' then
    viewers:=array[(r->>'payer_id')::uuid,(r->>'borrower_id')::uuid];
    partner:=case when viewers[1]=a then viewers[2] else viewers[1] end;
    if tg_op='UPDATE' and not (viewers @> array[old.payer_id,old.borrower_id] and
        viewers <@ array[old.payer_id,old.borrower_id]) then
      raise exception 'Replace participants through the split editor';
    end if;
    if a is not null and tg_op='INSERT' then
      perform tracker_private.consume('create',10);
      perform tracker_private.consume('partner:'||partner,5);
    elsif a is not null and tg_op='UPDATE' and
        (b-'status') is distinct from (d-'status') then
      perform tracker_private.consume('edit',20);
    end if;
    if tg_op='UPDATE' and old.status<>new.status then
      verb:=case when new.status='settled' then 'settled' else 'reopened' end;
    end if;
    if b is not null then b:=b||jsonb_build_object('creator_paid',old.payer_id=old.created_by); end if;
    if d is not null then d:=d||jsonb_build_object('creator_paid',new.payer_id=new.created_by); end if;
  else
    viewers:=array[(r->>'user_id')::uuid];
  end if;
  if (b-omit) is not distinct from (d-omit) then return null; end if;
  insert into public.activity_events(actor,actor_name,audience,kind,action,item_id,before_data,after_data)
  values(a,(select name from public.profiles where id=a),viewers,entity,verb,(r->>'id')::uuid,b-omit,d-omit);
  return null;
end $$;
create trigger log_split after insert or update or delete on public.split_expenses
  for each row execute function tracker_private.capture_expense();
create trigger log_transaction after insert or update or delete on public.transactions
  for each row execute function tracker_private.capture_expense();

-- Record event types only. Never store credentials, addresses or tokens.
create function tracker_private.account_event() returns trigger
language plpgsql security definer set search_path='' as $$
declare verb text;
begin
  foreach verb in array array[
    case when old.last_sign_in_at is distinct from new.last_sign_in_at then 'signed in' end,
    case when old.encrypted_password is distinct from new.encrypted_password then 'changed password' end,
    case when old.email is distinct from new.email then 'changed email' end
  ] loop
    if verb is not null then
      insert into public.activity_events(actor,audience,kind,action)
      values(new.id,array[new.id],'account',verb);
    end if;
  end loop;
  return null;
end $$;
create trigger tracker_account_activity after update of last_sign_in_at,encrypted_password,email on auth.users
 for each row execute function tracker_private.account_event();

-- Match the same two participants across edits, even if they switch payer.
create or replace function public.replace_split_group(p_old_ids uuid[],p_rows jsonb)
returns setof public.split_expenses language plpgsql security invoker set search_path='' as $$
declare
  remaining uuid[]:=p_old_ids;
  prev public.split_expenses;
  r public.split_expenses;
begin
  perform 1 from public.split_expenses where id=any(remaining) and created_by=auth.uid() order by id for update;
  if not found or (select count(*) from public.split_expenses where id=any(remaining) and created_by=auth.uid())<>cardinality(remaining) then
    raise exception 'Split unavailable or read-only' using errcode='42501';
  end if;
  for r in select * from jsonb_populate_recordset(null::public.split_expenses,p_rows) loop
    if r.amount is null or r.amount<=0 or r.payer_id=r.borrower_id then raise exception 'Invalid share'; end if;
    select * into prev from public.split_expenses s where s.id=any(remaining)
      and ((s.payer_id=r.payer_id and s.borrower_id=r.borrower_id)
        or (s.payer_id=r.borrower_id and s.borrower_id=r.payer_id)) limit 1;
    if found then
      remaining:=array_remove(remaining,prev.id);
      return query update public.split_expenses set payer_id=r.payer_id,borrower_id=r.borrower_id,
        amount=r.amount,total_amount=r.total_amount,description=r.description,category=coalesce(r.category,'General'),
        expense_date=r.expense_date,status=case when prev.payer_id=r.payer_id and abs(prev.amount-r.amount)<0.05
          then prev.status else 'pending' end where id=prev.id returning *;
    else
      return query insert into public.split_expenses(payer_id,borrower_id,amount,total_amount,description,category,expense_date,status)
        values(r.payer_id,r.borrower_id,r.amount,r.total_amount,r.description,coalesce(r.category,'General'),r.expense_date,'pending') returning *;
    end if;
  end loop;
  delete from public.split_expenses where id=any(remaining);
end $$;

-- Only reverse a transaction generated for this specific split.
create table tracker_private.settlements (
  split_id uuid primary key, tx_id uuid unique references public.transactions(id) on delete cascade
);
create or replace function public.handle_split_expense_settlement()
returns trigger language plpgsql security definer set search_path='' as $$
declare recipient uuid; label text; tx uuid; paid boolean;
begin
  if tg_op='DELETE' or (old.status='settled' and new.status='pending') then
    delete from tracker_private.settlements where split_id=old.id returning tx_id into tx;
    delete from public.transactions where id=tx;
    return null;
  end if;
  if old.status='pending' and new.status='settled' and auth.uid() is not null then
    paid:=new.payer_id=auth.uid();
    recipient:=case when paid then new.borrower_id else new.payer_id end;
    if not exists(select from public.profiles where id=recipient) then return null; end if;
    select coalesce(name,split_part(email,'@',1)) into label from public.profiles where id=auth.uid();
    insert into public.transactions(user_id,amount,type,category,description,payment_method,transaction_date,created_at)
      values(recipient,new.amount,case when paid then 'expense' else 'income' end,'Other',
        (case when paid then 'Settlement to ' else 'Settlement from ' end)||coalesce(label,'Friend')||' for '||new.description,
        'upi',now(),now()) returning id into tx;
    insert into tracker_private.settlements values(new.id,tx);
  end if;
  return null;
end $$;
create trigger cleanup_split_settlement after delete on public.split_expenses
 for each row execute function public.handle_split_expense_settlement();

create function tracker_private.record_privacy_mode(enabled boolean)
returns void language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then raise insufficient_privilege; end if;
  perform tracker_private.consume('privacy',20);
  insert into public.activity_events(actor,audience,kind,action)
    values(auth.uid(),array[auth.uid()],'account',case when enabled then 'enabled privacy mode' else 'disabled privacy mode' end);
end $$;

-- Keep elevated functions out of the Data API schema.
revoke execute on all functions in schema tracker_private from public,anon,authenticated;
grant usage on schema tracker_private to authenticated;
revoke all on all tables in schema tracker_private from public, anon, authenticated;
grant execute on function tracker_private.find_split_partner(text),tracker_private.record_privacy_mode(boolean) to authenticated;
create function public.find_split_partner(address text) returns table(id uuid,email text,name text)
language sql security invoker set search_path='' as $$
  select * from tracker_private.find_split_partner(address);
$$;
create function public.record_privacy_mode(enabled boolean) returns void
language sql security invoker set search_path='' as $$
  select tracker_private.record_privacy_mode(enabled);
$$;
revoke execute on function public.find_split_partner(text), public.record_privacy_mode(boolean) from public,anon;
grant execute on function public.find_split_partner(text), public.record_privacy_mode(boolean) to authenticated;
