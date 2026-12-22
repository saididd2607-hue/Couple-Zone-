-- Grants the in-app admin role. Run in the Supabase SQL editor AFTER the person has signed up.
-- Edit the e-mail address first. Only the database owner can run this; the app cannot.
insert into public.app_admins (user_id)
select id from auth.users where lower(email) = lower('saididd2607@gmail.com')
on conflict do nothing;
-- To remove:  delete from public.app_admins where user_id = (select id from auth.users where email = '...');
