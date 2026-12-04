-- Jim: friends, shared summaries, private one-time invite codes.  (migration name: jim_friends)
-- Friends only ever see the small summary in jim_social.data (never jim_items).
-- Invite codes are private: each works once, for one friend, expires after 24 hours, and can be cancelled.
-- Both people must have turned on friends (have a jim_social row) to become friends.
-- Apply once in the Supabase SQL editor (or with apply_migration). New tables only; nothing existing changes.

create table public.jim_social (
  user_id uuid primary key references auth.users(id) on delete cascade default auth.uid(),
  name text not null default '' check (char_length(name) <= 40),
  data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object' and pg_column_size(data) < 150000),
  updated_at timestamptz not null default now()
);
comment on table public.jim_social is 'Jim: the name and summary friends can see. Read by friends only through jim_friends_list().';
alter table public.jim_social enable row level security;
create policy "jim_social: read own" on public.jim_social for select to authenticated using (user_id = (select auth.uid()));

create table public.jim_invites (
  code text primary key check (code ~ '^[A-HJ-NP-Z2-9]{8}$'),
  owner uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '24 hours',
  used_by uuid references auth.users(id) on delete set null,
  used_at timestamptz,
  cancelled boolean not null default false
);
comment on table public.jim_invites is 'Jim: private one-time friend invite codes, unique forever (used ones are kept, never reissued). A code works once, for one person, until it expires or is cancelled. Changed only through the jim_invite_* functions.';
create index jim_invites_owner_idx on public.jim_invites(owner);
alter table public.jim_invites enable row level security;
create policy "jim_invites: read own" on public.jim_invites for select to authenticated using (owner = (select auth.uid()));

create table public.jim_friends (
  a uuid not null references auth.users(id) on delete cascade,
  b uuid not null references auth.users(id) on delete cascade,
  invited_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (a, b),
  check (a < b),
  check (invited_by = a or invited_by = b)
);
comment on table public.jim_friends is 'Jim: friend links (a < b), made when someone uses a friend''s invite code. Changed only through the jim_* functions.';
create index jim_friends_b_idx on public.jim_friends(b);
alter table public.jim_friends enable row level security;
create policy "jim_friends: read own" on public.jim_friends for select to authenticated using ((select auth.uid()) in (a, b));

create or replace function public.jim_social_save(p_name text, p_data jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  insert into jim_social(user_id, name, data) values (me, left(coalesce(p_name,''),40), coalesce(p_data,'{}'::jsonb))
  on conflict (user_id) do update set name = left(coalesce(p_name, jim_social.name),40), data = coalesce(p_data, jim_social.data), updated_at = now();
end $$;

create or replace function public.jim_invite_new(p_replace text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); c text; alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; i int; exp timestamptz;
begin
  if me is null then raise exception 'not signed in'; end if;
  if not exists(select 1 from jim_social where user_id = me) then insert into jim_social(user_id) values (me); end if;
  if p_replace is not null then update jim_invites set cancelled = true where code = p_replace and owner = me and used_by is null; end if;
  loop
    c := '';
    for i in 1..8 loop c := c || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1); end loop;
    exit when not exists(select 1 from jim_invites where code = c);
  end loop;
  insert into jim_invites(code, owner) values (c, me) returning expires_at into exp;
  return jsonb_build_object('status','ok','code',c,'expires',exp);
end $$;

create or replace function public.jim_invite_cancel(p_code text) returns boolean
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  update jim_invites set cancelled = true where code = p_code and owner = me and used_by is null and not cancelled;
  return found;
end $$;

create or replace function public.jim_invites_mine() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('code', code, 'created', created_at, 'expires', expires_at) order by created_at desc), '[]'::jsonb)
  from jim_invites where owner = auth.uid() and used_by is null and not cancelled and expires_at > now();
$$;

create or replace function public.jim_friend_add(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); inv jim_invites%rowtype; other_name text;
begin
  if me is null then raise exception 'not signed in'; end if;
  select * into inv from jim_invites where code = upper(regexp_replace(coalesce(p_code,''), '[^A-Za-z0-9]', '', 'g')) for update;
  if not found or inv.cancelled or inv.used_by is not null or inv.expires_at <= now() then return jsonb_build_object('status','not_found'); end if;
  select name into other_name from jim_social where user_id = inv.owner;
  if inv.owner = me then return jsonb_build_object('status','self'); end if;
  -- both of you must have friends turned on
  if not exists(select 1 from jim_social where user_id = me) then return jsonb_build_object('status','not_on'); end if;
  if not exists(select 1 from jim_social where user_id = inv.owner) then return jsonb_build_object('status','not_found'); end if;
  if exists(select 1 from jim_friends where a = least(me,inv.owner) and b = greatest(me,inv.owner)) then return jsonb_build_object('status','already','name',other_name); end if;
  if (select count(*) from jim_friends where a = me or b = me) >= 200 or (select count(*) from jim_friends where a = inv.owner or b = inv.owner) >= 200 then return jsonb_build_object('status','limit'); end if;
  insert into jim_friends(a, b, invited_by) values (least(me,inv.owner), greatest(me,inv.owner), inv.owner);
  update jim_invites set used_by = me, used_at = now() where code = inv.code;
  return jsonb_build_object('status','added','name',other_name);
end $$;

create or replace function public.jim_friend_remove(p_user uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  delete from jim_friends where a = least(me,p_user) and b = greatest(me,p_user);
  return found;
end $$;

create or replace function public.jim_friends_list() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', o.other, 'name', coalesce(nullif(s.name,''), 'Jim user'), 'status', 'accepted',
      'since', o.created_at, 'updated', s.updated_at, 'data', s.data
    ) order by lower(s.name)), '[]'::jsonb)
  from (select case when f.a = auth.uid() then f.b else f.a end as other, f.created_at from jim_friends f where auth.uid() in (f.a, f.b)) o
  join jim_social s on s.user_id = o.other;   -- only people who still have friends turned on
$$;

create or replace function public.jim_social_delete() returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  delete from jim_friends where a = me or b = me;
  update jim_invites set cancelled = true where owner = me and used_by is null;
  delete from jim_social where user_id = me;
end $$;

revoke all on function public.jim_social_save(text,jsonb) from public, anon;
revoke all on function public.jim_invite_new(text) from public, anon;
revoke all on function public.jim_invite_cancel(text) from public, anon;
revoke all on function public.jim_invites_mine() from public, anon;
revoke all on function public.jim_friend_add(text) from public, anon;
revoke all on function public.jim_friend_remove(uuid) from public, anon;
revoke all on function public.jim_friends_list() from public, anon;
revoke all on function public.jim_social_delete() from public, anon;
grant execute on function public.jim_social_save(text,jsonb) to authenticated;
grant execute on function public.jim_invite_new(text) to authenticated;
grant execute on function public.jim_invite_cancel(text) to authenticated;
grant execute on function public.jim_invites_mine() to authenticated;
grant execute on function public.jim_friend_add(text) to authenticated;
grant execute on function public.jim_friend_remove(uuid) to authenticated;
grant execute on function public.jim_friends_list() to authenticated;
grant execute on function public.jim_social_delete() to authenticated;
revoke insert, update, delete on public.jim_social, public.jim_friends, public.jim_invites from anon, authenticated;

-- follow-up (migration jim_friends_tighten_grants): drop default grants the app doesn't need
revoke all on public.jim_social, public.jim_friends, public.jim_invites from anon;
revoke truncate, references, trigger on public.jim_social, public.jim_friends, public.jim_invites from authenticated;
