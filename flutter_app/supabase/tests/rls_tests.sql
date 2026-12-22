-- Executable security tests for the Couple Zone schema (plain PostgreSQL + stubs).
-- Usage: psql -v ON_ERROR_STOP=1 -f tests/00_supabase_stubs.sql -f migrations/*.sql -f tests/rls_tests.sql
-- Each block raises an exception when an expectation fails.
\set ON_ERROR_STOP on
create schema if not exists t;
create or replace function t.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role','authenticated')::text, false);
  execute 'set role authenticated';
end $$;
create or replace function t.as_root() returns void language plpgsql as $$
begin execute 'reset role'; perform set_config('request.jwt.claims','',false); end $$;
create or replace function t.expect_fail(sql text, why text) returns void language plpgsql as $$
begin
  begin execute sql; exception when others then return; end;
  raise exception 'EXPECTED FAILURE BUT SUCCEEDED: %', why;
end $$;
create or replace function t.expect_rows(sql text, n int, why text) returns void language plpgsql as $$
declare c int;
begin execute sql; get diagnostics c = row_count;
  if c <> n then raise exception 'ROWS % <> % : %', c, n, why; end if; end $$;
grant usage on schema t to authenticated, anon;
grant execute on all functions in schema t to authenticated, anon;

-- fixtures -------------------------------------------------------------------
insert into auth.users (id, email, raw_user_meta_data) values
 ('aaaaaaaa-0000-0000-0000-000000000001','ann@x.com','{"display_name":"Ann"}'),
 ('bbbbbbbb-0000-0000-0000-000000000002','ben@x.com','{"display_name":"Ben"}'),
 ('cccccccc-0000-0000-0000-000000000003','cat@x.com','{"display_name":"Cat"}'),
 ('dddddddd-0000-0000-0000-000000000004','dan@x.com','{"display_name":"Dan"}');
insert into public.app_admins values ('dddddddd-0000-0000-0000-000000000004');
insert into public.categories (slug,name_en,name_sw) values ('romance','Romance','Mapenzi');
insert into public.activities (slug,category_id,title_en,title_sw,description_en,description_sw)
  select 'a1', id, 'T','T','D','D' from public.categories where slug='romance';
insert into public.games (slug,game_type,text_en,text_sw) values ('g1','truth','q','q');

do $$ begin
  assert (select count(*) from public.profiles)=4, 'profiles bootstrap trigger';
  assert (select count(*) from public.user_settings)=4, 'settings bootstrap trigger';
end $$;

-- 1. anon has no table access --------------------------------------------------
set role anon;
select t.expect_fail('select * from public.profiles','anon read profiles');
select t.expect_fail('select * from public.activities','anon read activities');
reset role;

-- 2. couple creation + invitation flow ---------------------------------------
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select t.expect_fail($$insert into public.couples(name,created_by) values ('x','aaaaaaaa-0000-0000-0000-000000000001')$$,'direct couple insert');
select t.expect_fail($$insert into public.couple_members(couple_id,user_id) select id,'aaaaaaaa-0000-0000-0000-000000000001' from public.couples limit 1$$,'direct member insert');
select public.create_couple('Ann & Ben');
select t.expect_fail($$select public.create_couple('again')$$,'second couple for same user');
create temp table inv as select code from public.create_invite();
grant all on inv to authenticated;
do $$ begin assert (select count(*) from public.couple_invites)=1, 'owner sees invite'; end $$;

-- Cat (outsider) cannot see the couple, invite, or its data
select t.as_user('cccccccc-0000-0000-0000-000000000003');
do $$ begin
  assert (select count(*) from public.couples)=0, 'outsider sees couple';
  assert (select count(*) from public.couple_invites)=0, 'outsider sees invite';
  assert (select count(*) from public.profiles where id='aaaaaaaa-0000-0000-0000-000000000001')=0, 'outsider sees profile';
end $$;
select t.expect_fail($$select public.preview_invite('ZZZZZZZZ')$$,'bad code');
select t.expect_fail($$select public.respond_invite('ABCDEFGH', true)$$,'unknown code join');

-- Ann cannot accept her own invite
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select t.expect_fail($$select public.respond_invite((select code from inv), true)$$,'self-accept');

-- Cat rejects first invite -> invite dead; Ann creates new one; Ben accepts
select t.as_user('cccccccc-0000-0000-0000-000000000003');
do $$ declare r jsonb; begin
  r := public.preview_invite((select code from inv));
  assert r->>'inviter_name'='Ann', 'preview shows inviter';
  r := public.respond_invite((select code from inv), false);
  assert r->>'status'='rejected';
end $$;
select t.expect_fail($$select public.respond_invite((select code from inv), true)$$,'reuse rejected code');
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
do $$ begin assert (select count(*) from public.notifications where type='invite_rejected')=1, 'inviter notified of rejection'; end $$;
delete from inv; insert into inv select code from public.create_invite();
select t.as_user('bbbbbbbb-0000-0000-0000-000000000002');
do $$ begin assert (public.respond_invite((select code from inv), true))->>'status'='accepted'; end $$;
do $$ begin
  assert public.current_couple_id() is not null, 'ben in couple';
  assert (select count(*) from public.profiles where id='aaaaaaaa-0000-0000-0000-000000000001')=1, 'partner visible';
end $$;
-- Third person cannot join a full couple (create new invite not allowed either)
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select t.expect_fail($$select public.create_invite()$$,'invite for full couple');
-- Members cannot tamper with membership or invites
select t.expect_fail($$update public.couple_members set role='owner'$$,'member update');
select t.expect_fail($$delete from public.couple_members$$,'member delete');
select t.expect_fail($$update public.couple_invites set status='pending'$$,'invite update');
select t.expect_fail($$update public.couples set status='active', created_by=created_by$$,'couple column update');
update public.couples set name='Our Place';  -- allowed column

-- 3. memories ------------------------------------------------------------------
insert into public.memories(couple_id,created_by,title) values (public.current_couple_id(),'aaaaaaaa-0000-0000-0000-000000000001','First date');
select t.expect_fail($$insert into public.memories(couple_id,created_by,title) values (public.current_couple_id(),'bbbbbbbb-0000-0000-0000-000000000002','spoof')$$,'memory spoofed author');
select t.as_user('bbbbbbbb-0000-0000-0000-000000000002');
do $$ begin
  assert (select count(*) from public.memories)=1, 'partner sees memory';
  assert (select count(*) from public.notifications where type='partner_memory')=1, 'partner notified';
end $$;
update public.memories set is_favorite = true;
select t.expect_rows($$delete from public.memories$$, 0, 'partner cannot delete others memory');

-- 4. completed activities, favorites, notifications -----------------------------
do $$ declare a uuid := (select id from public.activities limit 1); begin
  insert into public.completed_activities(user_id,couple_id,activity_id)
    values ('bbbbbbbb-0000-0000-0000-000000000002', public.current_couple_id(), a);
  insert into public.completed_activities(user_id,couple_id,activity_id,completed_at)
    values ('bbbbbbbb-0000-0000-0000-000000000002', public.current_couple_id(), a, now() - interval '1 day');
  insert into public.favorites(user_id, activity_id) values ('bbbbbbbb-0000-0000-0000-000000000002', a);
end $$;
select t.expect_fail($$insert into public.favorites(user_id, activity_id) select 'aaaaaaaa-0000-0000-0000-000000000001', id from public.activities$$,'favorite for another user');
select t.expect_fail($$insert into public.favorites(user_id, activity_id, game_id) select 'bbbbbbbb-0000-0000-0000-000000000002', (select id from public.activities limit 1), (select id from public.games limit 1)$$,'favorite both');
select t.expect_fail($$insert into public.completed_activities(user_id,activity_id) select 'aaaaaaaa-0000-0000-0000-000000000001', id from public.activities$$,'completion for another user');
do $$ declare p jsonb; begin
  p := public.my_progress(180);
  assert (p->>'total_completed')::int = 2, 'progress total';
  assert (p->>'current_streak')::int = 2, 'streak 2 days: '||p::text;
  assert (p->'by_category'->>'romance')::int = 2, 'by category';
  assert (p->>'favorites')::int = 1;
end $$;
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
do $$ begin
  assert (select count(*) from public.completed_activities)=2, 'partner sees couple completions';
  assert (select count(*) from public.favorites)=0, 'favorites are private';
  assert (select count(*) from public.notifications where type='partner_activity')=2, 'partner activity notifications';
  assert (public.my_progress(0)->>'current_streak')::int = 2, 'shared streak counts partner days';
end $$;
select t.expect_fail($$insert into public.notifications(user_id,type) values ('aaaaaaaa-0000-0000-0000-000000000001','system')$$,'client notification insert');
select t.expect_fail($$update public.notifications set user_id='bbbbbbbb-0000-0000-0000-000000000002'$$,'notification reassign');
update public.notifications set is_read = true;

-- 5. game sessions: answers hidden until you answered -----------------------------
do $$ declare s uuid; begin
  insert into public.game_sessions(couple_id,game_type,created_by,rounds)
    values (public.current_couple_id(),'would_you_rather','aaaaaaaa-0000-0000-0000-000000000001','[{"ids":["x"]}]') returning id into s;
  insert into public.game_answers(session_id,round_index,user_id,kind,value) values (s,0,'aaaaaaaa-0000-0000-0000-000000000001','answer','A');
  create temp table sess as select s as id; grant all on sess to authenticated;
end $$;
select t.as_user('bbbbbbbb-0000-0000-0000-000000000002');
do $$ begin
  assert (select count(*) from public.game_answers)=0, 'partner answer hidden before answering';
  insert into public.game_answers(session_id,round_index,user_id,kind,value) values ((select id from sess),0,'bbbbbbbb-0000-0000-0000-000000000002','answer','B');
  assert (select count(*) from public.game_answers)=2, 'both visible after answering';
end $$;
select t.expect_fail($$insert into public.game_answers(session_id,round_index,user_id,kind) values ((select id from sess),1,'aaaaaaaa-0000-0000-0000-000000000001','answer')$$,'answer as someone else');
select t.as_user('cccccccc-0000-0000-0000-000000000003');
do $$ begin assert (select count(*) from public.game_sessions)=0 and (select count(*) from public.game_answers)=0, 'outsider sees sessions'; end $$;
select t.expect_fail($$insert into public.game_answers(session_id,round_index,user_id,kind) values ((select id from sess),0,'cccccccc-0000-0000-0000-000000000003','answer')$$,'outsider answers');

-- 6. storage policies ---------------------------------------------------------------
select t.as_root();
do $$ declare c uuid; begin
  select couple_id into c from public.couple_members where user_id='aaaaaaaa-0000-0000-0000-000000000001' limit 1;
  create temp table cid as select c as id; grant all on cid to authenticated;
end $$;
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
insert into storage.objects(bucket_id,name,owner) select 'memories', id::text||'/p.jpg', 'aaaaaaaa-0000-0000-0000-000000000001' from cid;
select t.expect_fail($$insert into storage.objects(bucket_id,name,owner) values ('memories','00000000-0000-0000-0000-000000000009/p.jpg','aaaaaaaa-0000-0000-0000-000000000001')$$,'upload into foreign couple folder');
select t.expect_fail($$insert into storage.objects(bucket_id,name,owner) values ('memories','not-a-uuid/p.jpg','aaaaaaaa-0000-0000-0000-000000000001')$$,'upload into non-uuid folder');
select t.as_user('bbbbbbbb-0000-0000-0000-000000000002');
do $$ begin assert (select count(*) from storage.objects where bucket_id='memories')=1, 'partner reads memory media'; end $$;
select t.as_user('cccccccc-0000-0000-0000-000000000003');
do $$ begin assert (select count(*) from storage.objects where bucket_id='memories')=0, 'outsider cannot read media'; end $$;
select t.expect_fail($$insert into storage.objects(bucket_id,name,owner) values ('illustrations','x.png','cccccccc-0000-0000-0000-000000000003')$$,'non-admin illustration upload');
insert into storage.objects(bucket_id,name,owner) values ('avatars','cccccccc-0000-0000-0000-000000000003/a.jpg','cccccccc-0000-0000-0000-000000000003');
select t.expect_fail($$insert into storage.objects(bucket_id,name,owner) values ('avatars','aaaaaaaa-0000-0000-0000-000000000001/a.jpg','cccccccc-0000-0000-0000-000000000003')$$,'avatar in foreign folder');

-- 7. admin -------------------------------------------------------------------------------
select t.as_user('cccccccc-0000-0000-0000-000000000003');
select t.expect_fail($$insert into public.activities(category_id,title_en,title_sw,description_en,description_sw) select id,'x','x','x','x' from public.categories$$,'non-admin add activity');
select t.expect_rows($$update public.activities set title_en='hacked'$$, 0, 'non-admin edit activity');
select t.expect_fail($$select public.admin_stats()$$,'non-admin stats');
select t.expect_fail($$insert into public.app_admins values ('cccccccc-0000-0000-0000-000000000003')$$,'self-promote');
insert into public.reports(reporter_id, activity_id, reason) select 'cccccccc-0000-0000-0000-000000000003', id, 'wrong_translation' from public.activities;
do $$ begin assert (select count(*) from public.reports)=1; end $$;
select t.expect_rows($$update public.reports set status='resolved'$$, 0, 'non-admin resolve');
select t.as_user('dddddddd-0000-0000-0000-000000000004');
insert into public.activities(category_id,title_en,title_sw,description_en,description_sw) select id,'Admin one','Moja','d','d' from public.categories;
update public.activities set title_sw = 'Imehaririwa' where title_en='Admin one';
update public.reports set status='resolved', resolved_by='dddddddd-0000-0000-0000-000000000004', resolved_at=now();
do $$ begin assert (public.admin_stats()->>'open_reports')::int = 0, 'admin stats'; end $$;

-- 8. disconnect + delete account --------------------------------------------------------
select t.as_user('bbbbbbbb-0000-0000-0000-000000000002');
select public.leave_couple();
do $$ begin
  assert public.current_couple_id() is null, 'ben freed';
  assert (select count(*) from public.couples)=0, 'disconnected couple hidden';
  assert (select count(*) from public.memories)=0, 'ben sees no memory (he did not create it)';
end $$;
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
do $$ begin
  assert public.current_couple_id() is null, 'ann freed';
  assert (select count(*) from public.memories)=1, 'creator keeps own memory after disconnect';
  assert (select count(*) from public.notifications where type='partner_disconnected')=1, 'partner told';
end $$;
select public.create_couple('New');   -- can start fresh
select public.delete_my_account();
select t.as_root();
do $$ begin
  assert (select count(*) from auth.users where id='aaaaaaaa-0000-0000-0000-000000000001')=0, 'account removed';
  assert (select count(*) from public.profiles where id='aaaaaaaa-0000-0000-0000-000000000001')=0, 'profile cascaded';
end $$;
select 'ALL RLS TESTS PASSED' as result;
