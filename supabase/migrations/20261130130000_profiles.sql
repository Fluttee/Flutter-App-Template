-- Accounts (Feature.account): a profile per user and a profile photo.
-- lib/src/data/account/supabase_profile_service.dart reads and writes it.
-- Checked on plain Postgres with tools/schema/check.sh.

-- Server-only helpers live here, out of the API's reach.
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  -- Empty until the user sets one: the app shows the email instead.
  display_name text not null default '' check (char_length(display_name) <= 40),
  -- The photo in the avatars bucket, '{user id}/{file}'. Written only by
  -- set_avatar.
  avatar_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
-- Supabase grants every new table to anon and authenticated: take it back,
-- then give the user only reading their row and changing its name.
revoke all on public.profiles from anon, authenticated;
grant select, update (display_name) on public.profiles to authenticated;

create policy "profiles: user reads own" on public.profiles
  for select to authenticated
  using (id = (select auth.uid()));
create policy "profiles: user updates own" on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

create function private.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger profiles_touch before update on public.profiles
  for each row execute function private.touch_updated_at();

-- A profile for each new user, named from Google's or Apple's metadata.
create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    left(btrim(coalesce(
      new.raw_user_meta_data ->> 'full_name',
      new.raw_user_meta_data ->> 'name',
      ''
    )), 40)
  )
  on conflict (id) do nothing;
  return new;
end $$;

revoke execute on function private.touch_updated_at(), private.handle_new_user()
  from public, anon, authenticated;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

-- Profile photos: a public bucket, read by URL. The user uploads to
-- avatars/{user id}/{file}, then set_avatar points the profile at it.
-- delete-account removes the folder before the user.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 1048576, array['image/jpeg', 'image/png'])
on conflict (id) do nothing;

-- A public file needs no select policy to be read by URL; this one is for
-- the user's own list and delete.
-- Uploads: straight into the user's own folder, no subfolders, and only
-- while the profile exists. A deleted user's token works until it expires,
-- but uploads nothing.
create policy "avatars: user uploads" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and cardinality(storage.foldername(name)) = 1
    and exists (select 1 from public.profiles where id = (select auth.uid())));
create policy "avatars: user reads" on storage.objects
  for select to authenticated
  using (bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "avatars: user deletes" on storage.objects
  for delete to authenticated
  using (bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text);

-- p_path null clears the photo. Otherwise it must be a file the caller
-- uploaded to their own folder: '{user id}/{file}'. The app builds the
-- public URL from the path, so the profile never points at another host,
-- and a custom domain or a local project needs no change here.
-- Errors: 42501 not signed in, 22023 any other path or a file not uploaded.
create function public.set_avatar(p_path text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := (select auth.uid());
begin
  if me is null then
    raise exception 'not signed in' using errcode = 'insufficient_privilege';
  end if;
  if p_path is not null and (
    p_path !~ '^[0-9a-f-]{36}/[A-Za-z0-9._-]{1,80}$'
    or left(p_path, 37) <> me::text || '/'
    or not exists (
      select 1 from storage.objects where bucket_id = 'avatars' and name = p_path
    )
  ) then
    raise exception 'not a photo of yours' using errcode = 'invalid_parameter_value';
  end if;
  update public.profiles set avatar_path = p_path where id = me;
end $$;

revoke execute on function public.set_avatar(text) from public, anon;
grant execute on function public.set_avatar(text) to authenticated;
