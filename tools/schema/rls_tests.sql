-- RLS, grant and trigger checks for supabase/migrations. Run by check.sh.
-- Users: A and B, and anon.
\set ON_ERROR_STOP on
\set QUIET on

create schema tests;
grant usage on schema tests to anon, authenticated, service_role;

-- Signs in as [u] (null: anon) for the rest of the transaction, with this
-- project's token issuer, as Supabase sets it.
create function tests.login(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', case when u is null then '' else
    json_build_object('sub', u, 'iss', 'https://ref.supabase.co/auth/v1')::text end, true);
  if u is null then execute 'set local role anon'; else execute 'set local role authenticated'; end if;
end $$;

create function tests.expect_error(q text, state text) returns void language plpgsql as $$
declare ok boolean := false;
begin
  begin
    execute q;
  exception when others then
    if sqlstate = state then ok := true;
    else raise exception 'FAIL: % gave % (%), expected %', q, sqlstate, sqlerrm, state;
    end if;
  end;
  if not ok then raise exception 'FAIL: % succeeded, expected %', q, state; end if;
end $$;

create function tests.expect_count(q text, n bigint) returns void language plpgsql as $$
declare got bigint;
begin
  execute format('select count(*) from (%s) x', q) into got;
  if got <> n then raise exception 'FAIL: % returned % rows, expected %', q, got, n; end if;
end $$;

grant execute on all functions in schema tests to anon, authenticated, service_role;

-- Grants: anon gets nothing in public, authenticated writes only the name.
select tests.expect_count($$select 1 from information_schema.table_privileges
  where table_schema = 'public' and grantee = 'anon'$$, 0);
select tests.expect_count($$select 1 from information_schema.table_privileges
  where table_schema = 'public' and grantee = 'authenticated'
    and privilege_type in ('INSERT', 'DELETE', 'TRUNCATE', 'UPDATE')$$, 0);
select tests.expect_count($$select 1 from information_schema.column_privileges
  where table_schema = 'public' and grantee = 'authenticated'
    and privilege_type = 'UPDATE'$$, 1);
-- Anon runs only unregister_push_token: a signed-out device forgets itself.
select tests.expect_count($$select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public', 'private')
    and has_function_privilege('anon', p.oid, 'execute')
    and p.oid <> 'public.unregister_push_token(text)'::regprocedure$$, 0);
select tests.expect_count($$select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'private' and has_function_privilege('authenticated', p.oid, 'execute')$$, 0);

-- Sign-up makes a profile, named from the provider's metadata.
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'email@example.com', '{"full_name": "  An  "}'),
  ('00000000-0000-0000-0000-00000000000b', 'email@example.com',
   json_build_object('name', repeat('x', 50))::jsonb);
select tests.expect_count($$select 1 from public.profiles
  where id = '00000000-0000-0000-0000-00000000000a' and display_name = 'An'$$, 1);
select tests.expect_count($$select 1 from public.profiles
  where id = '00000000-0000-0000-0000-00000000000b' and char_length(display_name) = 40$$, 1);

-- A file each, uploaded as the storage API would.
insert into storage.objects (bucket_id, name, owner) values
  ('avatars', '00000000-0000-0000-0000-00000000000a/1-a.jpg', '00000000-0000-0000-0000-00000000000a'),
  ('avatars', '00000000-0000-0000-0000-00000000000b/1-b.png', '00000000-0000-0000-0000-00000000000b');

-- Anon sees and changes nothing.
begin;
select tests.login(null);
select tests.expect_error($$select 1 from public.profiles$$, '42501');
select tests.expect_error($$select public.set_avatar(null)$$, '42501');
select tests.expect_error($$insert into storage.objects (bucket_id, name)
  values ('avatars', 'x/1.jpg')$$, '42501');
rollback;

-- A reads and names only their own profile.
begin;
select tests.login('00000000-0000-0000-0000-00000000000a');
select tests.expect_count($$select 1 from public.profiles$$, 1);
update public.profiles set display_name = 'Anh';
select tests.expect_count($$select 1 from public.profiles where display_name = 'Anh'$$, 1);
select tests.expect_error($$update public.profiles set display_name = repeat('x', 41)$$, '23514');
select tests.expect_error($$update public.profiles set avatar_path = 'x/evil.png'$$, '42501');
select tests.expect_error($$update public.profiles set id = gen_random_uuid()$$, '42501');
select tests.expect_error($$insert into public.profiles (id) values (gen_random_uuid())$$, '42501');
select tests.expect_error($$delete from public.profiles$$, '42501');
update public.profiles set display_name = 'B?' where id = '00000000-0000-0000-0000-00000000000b';
reset role;
select tests.expect_count($$select 1 from public.profiles where display_name = 'B?'$$, 0);
rollback;

-- set_avatar takes only A's own uploaded file.
begin;
select tests.login('00000000-0000-0000-0000-00000000000a');
select tests.expect_error($$select public.set_avatar(
  'https://evil.example.com/00000000-0000-0000-0000-00000000000a/1-a.jpg')$$, '22023');
select tests.expect_error($$select public.set_avatar(
  '00000000-0000-0000-0000-00000000000b/1-b.png')$$, '22023');
select tests.expect_error($$select public.set_avatar(
  '00000000-0000-0000-0000-00000000000a/2-a.jpg')$$, '22023');
select tests.expect_error($$select public.set_avatar(
  '00000000-0000-0000-0000-00000000000a/../x.jpg')$$, '22023');
select public.set_avatar('00000000-0000-0000-0000-00000000000a/1-a.jpg');
select tests.expect_count($$select 1 from public.profiles where avatar_path like '%/1-a.jpg'$$, 1);
select public.set_avatar(null);
select tests.expect_count($$select 1 from public.profiles where avatar_path is null$$, 1);
rollback;

-- Storage: A uploads, lists and deletes only in their own folder.
begin;
select tests.login('00000000-0000-0000-0000-00000000000a');
insert into storage.objects (bucket_id, name)
  values ('avatars', '00000000-0000-0000-0000-00000000000a/2-a.jpg');
select tests.expect_error($$insert into storage.objects (bucket_id, name)
  values ('avatars', '00000000-0000-0000-0000-00000000000b/2-a.jpg')$$, '42501');
select tests.expect_error($$insert into storage.objects (bucket_id, name)
  values ('other', '00000000-0000-0000-0000-00000000000a/2-a.jpg')$$, '42501');
select tests.expect_error($$insert into storage.objects (bucket_id, name)
  values ('avatars', '00000000-0000-0000-0000-00000000000a/sub/2-a.jpg')$$, '42501');
select tests.expect_count($$select 1 from storage.objects$$, 2);
delete from storage.objects where name like '00000000-0000-0000-0000-00000000000b/%';
reset role;
select tests.expect_count($$select 1 from storage.objects
  where name like '00000000-0000-0000-0000-00000000000b/%'$$, 1);
rollback;

-- Deleting the user deletes the profile, and their token, still valid
-- until it expires, uploads nothing more.
delete from auth.users where id = '00000000-0000-0000-0000-00000000000a';
select tests.expect_count($$select 1 from public.profiles
  where id = '00000000-0000-0000-0000-00000000000a'$$, 0);
begin;
select tests.login('00000000-0000-0000-0000-00000000000a');
select tests.expect_error($$insert into storage.objects (bucket_id, name)
  values ('avatars', '00000000-0000-0000-0000-00000000000a/3-a.jpg')$$, '42501');
rollback;

-- Push tokens: only through the functions.
begin;
select tests.login(null);
select tests.expect_error($$select 1 from public.push_tokens$$, '42501');
select tests.expect_error($$select public.register_push_token(repeat('t', 30), 'ios')$$, '42501');
rollback;

begin;
select tests.login('00000000-0000-0000-0000-00000000000b');
select tests.expect_error($$select 1 from public.push_tokens$$, '42501');
select tests.expect_error($$insert into public.push_tokens (token, user_id, platform)
  values (repeat('t', 30), '00000000-0000-0000-0000-00000000000b', 'ios')$$, '42501');
select tests.expect_error($$select public.register_push_token('short', 'ios')$$, '22023');
select tests.expect_error($$select public.register_push_token(repeat('t', 30), 'web')$$, '22023');
select public.register_push_token(repeat('t', 30), 'ios');
select public.register_push_token(repeat('t', 30), 'ios');
reset role;
select tests.expect_count($$select 1 from public.push_tokens
  where user_id = '00000000-0000-0000-0000-00000000000b'$$, 1);
rollback;

-- A shared device: the token moves to whoever signed in last, and anon
-- (signed out) forgets it.
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000c', 'email@example.com');
begin;
select tests.login('00000000-0000-0000-0000-00000000000b');
select public.register_push_token(repeat('s', 30), 'android');
select tests.login('00000000-0000-0000-0000-00000000000c');
select public.register_push_token(repeat('s', 30), 'android');
reset role;
select tests.expect_count($$select 1 from public.push_tokens
  where user_id = '00000000-0000-0000-0000-00000000000c'$$, 1);
select tests.expect_count($$select 1 from public.push_tokens
  where user_id = '00000000-0000-0000-0000-00000000000b'$$, 0);
select tests.login(null);
select public.unregister_push_token(repeat('s', 30));
reset role;
select tests.expect_count($$select 1 from public.push_tokens$$, 0);
rollback;

-- A user keeps the newest 10 devices.
begin;
select tests.login('00000000-0000-0000-0000-00000000000b');
select public.register_push_token(repeat('d', 20) || i, 'android')
from generate_series(1, 12) i;
reset role;
select tests.expect_count($$select 1 from public.push_tokens$$, 10);
select tests.expect_count($$select 1 from public.push_tokens
  where token = repeat('d', 20) || 12$$, 1);
rollback;

-- Deleting the user deletes their tokens.
begin;
select tests.login('00000000-0000-0000-0000-00000000000c');
select public.register_push_token(repeat('u', 30), 'ios');
reset role;
delete from auth.users where id = '00000000-0000-0000-0000-00000000000c';
select tests.expect_count($$select 1 from public.push_tokens$$, 0);
rollback;
