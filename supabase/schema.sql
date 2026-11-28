-- 하늘병원 회원가입·로그인용 Supabase 설정
--
-- 사용법: Supabase 대시보드 왼쪽 메뉴 SQL Editor → New query → 이 파일 내용을 모두 붙여넣고 Run
-- 여러 번 실행해도 안전하다(이미 있는 것은 건너뛰거나 새로 덮어씀).
--
-- 실행 전에 대시보드에서 할 일
-- 1) Authentication → Sign In / Providers 페이지 위쪽 "User Signups"에서 Confirm email 끄기 → Save
--    (화면 버전에 따라 같은 페이지의 Email 항목을 펼친 안쪽에 있을 수도 있음)
-- 2) 같은 페이지 Email 항목에 Minimum password length가 보이면 8로 설정

-- 회원 아이디 (이메일·비밀번호는 Supabase Auth가 auth.users에 따로 보관)
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{4,20}$'),
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
drop policy if exists "본인 프로필만 조회" on public.profiles;
create policy "본인 프로필만 조회" on public.profiles
  for select to authenticated using (id = (select auth.uid()));

-- 접속 기록: 로그인할 때마다 한 줄씩 쌓인다
create table if not exists public.login_logs (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  logged_in_at timestamptz not null default now()
);
create index if not exists login_logs_user_time on public.login_logs (user_id, logged_in_at desc);
alter table public.login_logs enable row level security;
drop policy if exists "본인 접속 기록만 조회" on public.login_logs;
create policy "본인 접속 기록만 조회" on public.login_logs
  for select to authenticated using (user_id = (select auth.uid()));
-- insert 정책은 일부러 없음: 브라우저는 기록을 쓸 수 없고 login Edge Function(service_role)만 쓴다
grant select, insert on public.login_logs to service_role;

-- 가입하면 아이디를 profiles에 저장한다.
-- 아이디가 없거나 형식이 틀리거나 중복이면 이 insert가 실패해서 가입 자체가 취소된다.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, username)
  values (new.id, lower(new.raw_user_meta_data ->> 'username'));
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 회원가입 화면의 아이디 중복 확인용 (누구나 호출 가능)
create or replace function public.username_available(_username text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select not exists (select 1 from public.profiles where username = lower(_username));
$$;
revoke execute on function public.username_available(text) from public;
grant execute on function public.username_available(text) to anon, authenticated;

-- 아이디로 이메일 찾기: login Edge Function(service_role)만 호출할 수 있다.
-- anon·authenticated에도 꼭 revoke해야 한다. Supabase 기본 권한이 새 함수를 이 둘에게 열어주기 때문이다.
create or replace function public.email_for_username(_username text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select u.email
  from public.profiles p
  join auth.users u on u.id = p.id
  where p.username = lower(_username);
$$;
revoke execute on function public.email_for_username(text) from public, anon, authenticated;
grant execute on function public.email_for_username(text) to service_role;

-- 확인: 결과가 false로 나오면 정상 (로그인 안 한 방문자는 이메일 조회 함수를 쓸 수 없음)
select has_function_privilege('anon', 'public.email_for_username(text)', 'execute') as anon_can_read_emails;
