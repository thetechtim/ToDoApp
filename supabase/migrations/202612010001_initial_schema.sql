create extension if not exists pgcrypto;

create table if not exists public.todos (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  title text not null check (char_length(trim(title)) between 1 and 200),
  due_at timestamptz,
  priority smallint not null default 1 check (priority between 0 and 2),
  category text,
  recurrence text check (recurrence in ('daily', 'weekly', 'monthly')),
  completed boolean not null default false,
  deleted_at timestamptz,
  updated_at timestamptz not null default now()
);

create index if not exists todos_user_updated_idx
  on public.todos (user_id, updated_at desc);

alter table public.todos enable row level security;

drop policy if exists "Users can read their own todos" on public.todos;
create policy "Users can read their own todos"
  on public.todos for select
  using (auth.uid() = user_id);

drop policy if exists "Users can insert their own todos" on public.todos;
create policy "Users can insert their own todos"
  on public.todos for insert
  with check (auth.uid() = user_id);

drop policy if exists "Users can update their own todos" on public.todos;
create policy "Users can update their own todos"
  on public.todos for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1
       from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'todos'
     ) then
    alter publication supabase_realtime add table public.todos;
  end if;
end;
$$;
