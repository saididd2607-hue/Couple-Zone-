-- Run after the main schema. No function is callable by anonymous users;
-- trigger/internal functions are not callable through the API at all.
revoke execute on all functions in schema public from public, anon;
revoke execute on function public.enforce_max_two_members() from authenticated;
revoke execute on function public.handle_new_user() from authenticated;
revoke execute on function public.notify_game_session() from authenticated;
revoke execute on function public.notify_partner_activity() from authenticated;
revoke execute on function public.notify_partner_memory() from authenticated;
revoke execute on function public._lookup_invite(text, boolean) from authenticated;
alter function public.set_updated_at() set search_path = public;
alter function public.safe_uuid(text) set search_path = public;
alter default privileges in schema public revoke execute on functions from public, anon;
