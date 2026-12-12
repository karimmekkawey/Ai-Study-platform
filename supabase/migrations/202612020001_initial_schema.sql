-- Secure existing AI Study Platform schema with Supabase Auth ownership.
-- Existing public.users and lecture/summary/quiz/question tables are preserved.
create or replace function public.handle_new_auth_user()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.users (id, name, email)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name','Student'), new.email)
  on conflict (id) do update set email = excluded.email;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute procedure public.handle_new_auth_user();

alter table public.users enable row level security;
alter table public.lectures enable row level security;
alter table public.summaries enable row level security;
alter table public.quizzes enable row level security;
alter table public.questions enable row level security;

drop policy if exists "Users read own profile" on public.users;
create policy "Users read own profile" on public.users for select to authenticated using (id = auth.uid());
drop policy if exists "Users update own profile" on public.users;
create policy "Users update own profile" on public.users for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists "Students manage own lectures" on public.lectures;
create policy "Students manage own lectures" on public.lectures for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "Students read summaries for own lectures" on public.summaries;
create policy "Students read summaries for own lectures" on public.summaries for select to authenticated using (exists (select 1 from public.lectures l where l.id = lecture_id and l.user_id = auth.uid()));

drop policy if exists "Students read quizzes for own lectures" on public.quizzes;
create policy "Students read quizzes for own lectures" on public.quizzes for select to authenticated using (exists (select 1 from public.lectures l where l.id = lecture_id and l.user_id = auth.uid()));

drop policy if exists "Students read questions for own quizzes" on public.questions;
create policy "Students read questions for own quizzes" on public.questions for select to authenticated using (exists (select 1 from public.quizzes q join public.lectures l on l.id = q.lecture_id where q.id = quiz_id and l.user_id = auth.uid()));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('lectures','lectures',false,20971520,array['application/pdf'])
on conflict (id) do update set public=false, file_size_limit=20971520, allowed_mime_types=array['application/pdf'];

drop policy if exists "Students upload to own lecture folder" on storage.objects;
create policy "Students upload to own lecture folder" on storage.objects for insert to authenticated with check (bucket_id='lectures' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Students read own lecture files" on storage.objects;
create policy "Students read own lecture files" on storage.objects for select to authenticated using (bucket_id='lectures' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Students delete own lecture files" on storage.objects;
create policy "Students delete own lecture files" on storage.objects for delete to authenticated using (bucket_id='lectures' and (storage.foldername(name))[1]=auth.uid()::text);


-- Allow signed-in students to save summaries only for their own lectures.
DROP POLICY IF EXISTS summaries_insert_own_lecture ON public.summaries;
CREATE POLICY summaries_insert_own_lecture
ON public.summaries FOR INSERT TO authenticated
WITH CHECK (EXISTS (
  SELECT 1 FROM public.lectures l
  WHERE l.id = lecture_id AND l.user_id = (SELECT auth.uid())
));
