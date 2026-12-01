-- Jim: friends, shared summaries and friend links.  (migration name: jim_friends)
-- Friends only ever see the small summary in jim_social.data (never jim_items).
-- Apply once in the Supabase SQL editor (or with apply_migration). New tables only; nothing existing changes.

create table public.jim_social (
  user_id uuid primary key references auth.users(id) on delete cascade default auth.uid(),
  code text not null unique check (code ~ '^[A-Z2-9]{6}$'),
  name text not null default '' check (char_length(name) <= 40),
  data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object' and pg_column_size(data) < 150000),
  updated_at timestamptz not null default now()
);
comment on table public.jim_social is 'Jim: friend code, display name and the summary friends can see. Read by friends only through jim_friends_list().';
alter table public.jim_social enable row level security;
create policy "jim_social: read own" on public.jim_social for select to authenticated using (user_id = (select auth.uid()));
-- writes go through jim_social_save() so codes can't be chosen or changed by hand

create table public.jim_friends (
  a uuid not null references auth.users(id) on delete cascade,
  b uuid not null references auth.users(id) on delete cascade,
  requested_by uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted')),
  created_at timestamptz not null default now(),
  primary key (a, b),
  check (a < b),
  check (requested_by = a or requested_by = b)
);
comment on table public.jim_friends is 'Jim: friend links (a < b). Changed only through the jim_friend_* functions.';
create index jim_friends_b_idx on public.jim_friends(b);
alter table public.jim_friends enable row level security;
create policy "jim_friends: read own" on public.jim_friends for select to authenticated using ((select auth.uid()) in (a, b));

-- create/update my row; returns my friend code
create or replace function public.jim_social_save(p_name text, p_data jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); c text; alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; i int;
begin
  if me is null then raise exception 'not signed in'; end if;
  select code into c from jim_social where user_id = me;
  if c is null then
    loop
      c := '';
      for i in 1..6 loop c := c || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1); end loop;
      exit when not exists(select 1 from jim_social where code = c);
    end loop;
    insert into jim_social(user_id, code, name, data) values (me, c, left(coalesce(p_name,''),40), coalesce(p_data,'{}'::jsonb));
  else
    update jim_social set name = left(coalesce(p_name, name),40), data = coalesce(p_data, data), updated_at = now() where user_id = me;
  end if;
  return c;
end $$;

-- add a friend by code: sends a request, or accepts theirs if they already asked you
create or replace function public.jim_friend_add(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); other uuid; other_name text; cur jim_friends%rowtype;
begin
  if me is null then raise exception 'not signed in'; end if;
  select user_id, name into other, other_name from jim_social where code = upper(regexp_replace(coalesce(p_code,''), '[^A-Za-z0-9]', '', 'g'));
  if other is null then return jsonb_build_object('status','not_found'); end if;
  if other = me then return jsonb_build_object('status','self'); end if;
  if (select count(*) from jim_friends where (a = me or b = me)) >= 200 then return jsonb_build_object('status','limit'); end if;
  select * into cur from jim_friends where a = least(me,other) and b = greatest(me,other);
  if found then
    if cur.status = 'accepted' then return jsonb_build_object('status','already','name',other_name); end if;
    if cur.requested_by = other then
      update jim_friends set status = 'accepted' where a = cur.a and b = cur.b;
      return jsonb_build_object('status','accepted','name',other_name);
    end if;
    return jsonb_build_object('status','pending','name',other_name);
  end if;
  insert into jim_friends(a, b, requested_by) values (least(me,other), greatest(me,other), me);
  return jsonb_build_object('status','requested','name',other_name);
end $$;

-- accept or decline a request someone sent you
create or replace function public.jim_friend_respond(p_user uuid, p_accept boolean) returns boolean
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  if p_accept then
    update jim_friends set status = 'accepted' where a = least(me,p_user) and b = greatest(me,p_user) and requested_by = p_user and status = 'pending';
  else
    delete from jim_friends where a = least(me,p_user) and b = greatest(me,p_user) and requested_by = p_user and status = 'pending';
  end if;
  return found;
end $$;

-- unfriend, or cancel a request you sent
create or replace function public.jim_friend_remove(p_user uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  delete from jim_friends where a = least(me,p_user) and b = greatest(me,p_user);
  return found;
end $$;

-- my friends and requests; summaries only for accepted friends
create or replace function public.jim_friends_list() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', o.other,
      'name', coalesce(nullif(s.name,''), 'Jim user'),
      'status', o.status,
      'incoming', o.requested_by <> auth.uid(),
      'since', o.created_at,
      'updated', case when o.status = 'accepted' then s.updated_at end,
      'data', case when o.status = 'accepted' then s.data end
    ) order by o.status, lower(s.name)), '[]'::jsonb)
  from (
    select case when f.a = auth.uid() then f.b else f.a end as other, f.status, f.requested_by, f.created_at
    from jim_friends f where auth.uid() in (f.a, f.b)
  ) o left join jim_social s on s.user_id = o.other;
$$;

-- stop sharing: remove my code, summary and all friend links
create or replace function public.jim_social_delete() returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  delete from jim_friends where a = me or b = me;
  delete from jim_social where user_id = me;
end $$;

revoke all on function public.jim_social_save(text,jsonb) from public, anon;
revoke all on function public.jim_friend_add(text) from public, anon;
revoke all on function public.jim_friend_respond(uuid,boolean) from public, anon;
revoke all on function public.jim_friend_remove(uuid) from public, anon;
revoke all on function public.jim_friends_list() from public, anon;
revoke all on function public.jim_social_delete() from public, anon;
grant execute on function public.jim_social_save(text,jsonb) to authenticated;
grant execute on function public.jim_friend_add(text) to authenticated;
grant execute on function public.jim_friend_respond(uuid,boolean) to authenticated;
grant execute on function public.jim_friend_remove(uuid) to authenticated;
grant execute on function public.jim_friends_list() to authenticated;
grant execute on function public.jim_social_delete() to authenticated;
revoke insert, update, delete on public.jim_social, public.jim_friends from anon, authenticated;
