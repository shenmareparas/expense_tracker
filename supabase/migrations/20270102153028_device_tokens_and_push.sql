-- Per-device FCM tokens for background split and settlement push notifications.
create table if not exists public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  token text not null unique,
  platform text not null check (platform in ('android', 'ios')),
  updated_at timestamptz not null default now()
);

create index if not exists device_tokens_user_id_idx
  on public.device_tokens (user_id);

alter table public.device_tokens enable row level security;
revoke all on public.device_tokens from public, anon, authenticated;
grant select, insert, update, delete on public.device_tokens to authenticated;

create policy "Users view own device tokens"
  on public.device_tokens
  for select
  to authenticated
  using (
    user_id = (select auth.uid())
    and coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false) = false
  );

create policy "Users insert own device tokens"
  on public.device_tokens
  for insert
  to authenticated
  with check (
    user_id = (select auth.uid())
    and coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false) = false
  );

create policy "Users update own device tokens"
  on public.device_tokens
  for update
  to authenticated
  using (
    user_id = (select auth.uid())
    and coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false) = false
  )
  with check (
    user_id = (select auth.uid())
    and coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false) = false
  );

create policy "Users delete own device tokens"
  on public.device_tokens
  for delete
  to authenticated
  using (
    user_id = (select auth.uid())
    and coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false) = false
  );

-- Enable pg_net for asynchronous Edge Function dispatch.
create extension if not exists pg_net with schema extensions;

create or replace function tracker_private.notify_split_activity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_secret text;
  v_description text;
begin
  if new.kind <> 'split' or new.action not in ('created', 'settled', 'reopened') then
    return null;
  end if;

  select decrypted_secret into v_url
  from vault.decrypted_secrets
  where name = 'push_webhook_url'
  limit 1;

  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name = 'push_webhook_secret'
  limit 1;

  -- Skip gracefully until vault secrets are configured.
  if v_url is null or v_secret is null or v_url = '' or v_secret = '' then
    return null;
  end if;

  v_description := coalesce(new.after_data ->> 'description', new.before_data ->> 'description', 'a shared expense');

  perform net.http_post(
    url := v_url,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-webhook-secret', v_secret
    ),
    body := jsonb_build_object(
      'event_id', new.id,
      'actor', new.actor,
      'actor_name', coalesce(nullif(trim(new.actor_name), ''), 'Someone'),
      'audience', new.audience,
      'action', new.action,
      'item_id', new.item_id,
      'description', v_description
    )
  );

  return null;
end $$;

revoke execute on function tracker_private.notify_split_activity() from public, anon, authenticated;

drop trigger if exists notify_split_activity on public.activity_events;
create trigger notify_split_activity
  after insert on public.activity_events
  for each row
  execute function tracker_private.notify_split_activity();
