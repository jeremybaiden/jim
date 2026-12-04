-- Jim: 4-digit invite codes (migration name: jim_invites_4digit). Applied after jim_friends.sql.
-- A code is unique among codes that still work (not used, not cancelled, not expired); old codes can come back later.
-- With only 10,000 codes, wrong guesses are limited: 10 wrong codes per person per hour.

alter table public.jim_invites drop constraint jim_invites_pkey;
alter table public.jim_invites drop constraint jim_invites_code_check;
alter table public.jim_invites add column id bigint generated always as identity primary key;
alter table public.jim_invites add constraint jim_invites_code_check check (code ~ '^[0-9]{4}$');
create index jim_invites_code_idx on public.jim_invites(code) where used_by is null and not cancelled;
comment on table public.jim_invites is 'Jim: private one-time 4-digit friend invite codes. A code is unique among codes that still work, works once for one person, and expires after 24 hours or when cancelled. Changed only through the jim_invite_* functions.';

create table public.jim_code_tries (
  user_id uuid not null references auth.users(id) on delete cascade,
  at timestamptz not null default now()
);
comment on table public.jim_code_tries is 'Jim: wrong invite-code attempts, to stop people guessing 4-digit codes (10 per hour). Rows older than a day are cleared as new ones come in.';
create index jim_code_tries_user_idx on public.jim_code_tries(user_id, at);
alter table public.jim_code_tries enable row level security;
revoke all on public.jim_code_tries from anon, authenticated;

create or replace function public.jim_invite_new(p_replace text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); c text; exp timestamptz; n int := 0;
begin
  if me is null then raise exception 'not signed in'; end if;
  if not exists(select 1 from jim_social where user_id = me) then insert into jim_social(user_id) values (me); end if;
  if p_replace is not null then update jim_invites set cancelled = true where code = p_replace and owner = me and used_by is null and not cancelled; end if;
  loop
    c := lpad(floor(random() * 10000)::int::text, 4, '0');
    exit when not exists(select 1 from jim_invites where code = c and used_by is null and not cancelled and expires_at > now());
    n := n + 1; if n > 500 then return jsonb_build_object('status','busy'); end if;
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

create or replace function public.jim_friend_add(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); inv jim_invites%rowtype; other_name text; c text := regexp_replace(coalesce(p_code,''), '[^0-9]', '', 'g');
begin
  if me is null then raise exception 'not signed in'; end if;
  if not exists(select 1 from jim_social where user_id = me) then return jsonb_build_object('status','not_on'); end if;
  if (select count(*) from jim_code_tries where user_id = me and at > now() - interval '1 hour') >= 10 then return jsonb_build_object('status','too_many'); end if;
  select * into inv from jim_invites where code = c and used_by is null and not cancelled and expires_at > now() order by created_at desc limit 1 for update;
  if not found or not exists(select 1 from jim_social where user_id = inv.owner) then
    delete from jim_code_tries where user_id = me and at < now() - interval '1 day';
    insert into jim_code_tries(user_id) values (me);
    return jsonb_build_object('status','not_found');
  end if;
  select name into other_name from jim_social where user_id = inv.owner;
  if inv.owner = me then return jsonb_build_object('status','self'); end if;
  if exists(select 1 from jim_friends where a = least(me,inv.owner) and b = greatest(me,inv.owner)) then return jsonb_build_object('status','already','name',other_name); end if;
  if (select count(*) from jim_friends where a = me or b = me) >= 200 or (select count(*) from jim_friends where a = inv.owner or b = inv.owner) >= 200 then return jsonb_build_object('status','limit'); end if;
  insert into jim_friends(a, b, invited_by) values (least(me,inv.owner), greatest(me,inv.owner), inv.owner);
  update jim_invites set used_by = me, used_at = now() where id = inv.id;
  return jsonb_build_object('status','added','name',other_name);
end $$;

revoke all on function public.jim_invite_new(text) from public, anon;
revoke all on function public.jim_invite_cancel(text) from public, anon;
revoke all on function public.jim_friend_add(text) from public, anon;
grant execute on function public.jim_invite_new(text) to authenticated;
grant execute on function public.jim_invite_cancel(text) to authenticated;
grant execute on function public.jim_friend_add(text) to authenticated;
