-- AI Study Platform: initial schema
create extension if not exists pgcrypto;

create table if not exists public.lectures (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 255),
  file_path text not null,
  status text not null default 'uploaded' check (status in ('uploaded','processing','completed','failed')),
  created_at timestamptz not null default now()
);

create table if not exists public.summaries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  lecture_id uuid not null references public.lectures(id) on delete cascade,
  content text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.quizzes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  lecture_id uuid not null references public.lectures(id) on delete cascade,
  title text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.questions (
  id uuid primary key default gen_random_uuid(),
  quiz_id uuid not null references public.quizzes(id) on delete cascade,
  question_text text not null,
  options jsonb not null default '[]'::jsonb,
  correct_answer text not null,
  created_at timestamptz not null default now()
);

create index if not exists lectures_user_created_idx on public.lectures(user_id, created_at desc);
create index if not exists summaries_user_idx on public.summaries(user_id);
create index if not exists quizzes_user_idx on public.quizzes(user_id);
create index if not exists questions_quiz_idx on public.questions(quiz_id);

alter table public.lectures enable row level security;
alter table public.summaries enable row level security;
alter table public.quizzes enable row level security;
alter table public.questions enable row level security;

create policy "Students manage own lectures" on public.lectures for all to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "Students manage own summaries" on public.summaries for all to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "Students manage own quizzes" on public.quizzes for all to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "Students view questions for own quizzes" on public.questions for select to authenticated using (exists (select 1 from public.quizzes q where q.id = quiz_id and q.user_id = auth.uid()));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('lectures','lectures',false,20971520,array['application/pdf'])
on conflict (id) do update set public=false, file_size_limit=20971520, allowed_mime_types=array['application/pdf'];

create policy "Students upload to own lecture folder" on storage.objects for insert to authenticated with check (bucket_id='lectures' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "Students read own lecture files" on storage.objects for select to authenticated using (bucket_id='lectures' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "Students delete own lecture files" on storage.objects for delete to authenticated using (bucket_id='lectures' and (storage.foldername(name))[1]=auth.uid()::text);
