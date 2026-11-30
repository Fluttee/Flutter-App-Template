-- Push (Feature.push): the FCM tokens of each signed-in device.
-- lib/src/data/push/supabase_push_token_store.dart calls the two functions;
-- functions/send-push reads and prunes the rows with the secret key.
-- Checked on plain Postgres with tools/schema/check.sh.

create table public.push_tokens (
  -- One row per device: a token that moves to another user (a shared
  -- device) moves its row, so the old user stops getting its pushes.
  token text primary key check (char_length(token) between 20 and 4096),
  user_id uuid not null references auth.users (id) on delete cascade,
  platform text not null check (platform in ('android', 'ios')),
  updated_at timestamptz not null default now()
);

create index push_tokens_user_id on public.push_tokens (user_id);

-- No policies: apps reach the table only through the functions below, and
-- send-push uses the secret key.
alter table public.push_tokens enable row level security;
revoke all on public.push_tokens from anon, authenticated;

-- Devices a user keeps at most; registering one more drops the oldest.
create function private.push_tokens_max() returns int
language sql immutable set search_path = '' as $$ select 10 $$;

-- Saves this device's token for the caller, taking it from any other user.
-- Errors: 42501 not signed in, 22023 a bad token or platform.
create function public.register_push_token(p_token text, p_platform text)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := (select auth.uid());
begin
  if me is null then
    raise exception 'not signed in' using errcode = 'insufficient_privilege';
  end if;
  if p_token is null or char_length(p_token) not between 20 and 4096
    or p_platform is null or p_platform not in ('android', 'ios') then
    raise exception 'bad token' using errcode = 'invalid_parameter_value';
  end if;
  insert into public.push_tokens (token, user_id, platform)
  values (p_token, me, p_platform)
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        updated_at = now();
  delete from public.push_tokens
  where token in (
    select token from public.push_tokens
    where user_id = me and token <> p_token
    order by updated_at desc
    offset private.push_tokens_max() - 1
  );
end $$;

-- Forgets this device's token. Open to anon: after a sign-out the app has
-- no session left, and only the device knows its token.
create function public.unregister_push_token(p_token text) returns void
language sql security definer set search_path = '' as $$
  delete from public.push_tokens where token = p_token;
$$;

revoke execute on function private.push_tokens_max() from public, anon, authenticated;
revoke execute on function public.register_push_token(text, text) from public, anon;
grant execute on function public.register_push_token(text, text) to authenticated;
revoke execute on function public.unregister_push_token(text) from public;
grant execute on function public.unregister_push_token(text) to anon, authenticated;
