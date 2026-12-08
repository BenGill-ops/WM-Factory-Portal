-- =============================================================================
-- Factory Portal: Staff Review questionnaire (8 Dec 2026)
-- =============================================================================
-- Pay and performance review questionnaire the floor staff fill in under their
-- own logins (staff-review.html). One row per person per round.
--
-- Who can do what:
--   the person      read their own row; create it; change it until it is sent
--   admins          read every row; reopen a sent one (Ben and the Directors login)
--   managers        nothing beyond their own row (Mick, Katie)
--   logged out      nothing
-- Nobody can delete a row from the portal.
-- =============================================================================

create table if not exists public.staff_reviews (
  id             bigint generated always as identity primary key,
  team_member_id bigint not null default public.my_member_id() references public.team_members(id) on delete cascade,
  round          text not null,                       -- e.g. 'Dec 2026'
  answers        jsonb not null default '{}'::jsonb,   -- {question id: answer}; grids are "id__row": "1".."5"
  started_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  submitted_at   timestamptz,                         -- null until the person presses Send
  unique (team_member_id, round)
);

alter table public.staff_reviews enable row level security;
revoke all on public.staff_reviews from anon;
revoke all on public.staff_reviews from authenticated;
grant select, insert, update on public.staff_reviews to authenticated;

drop policy if exists staff_reviews_own_select on public.staff_reviews;
create policy staff_reviews_own_select on public.staff_reviews
  for select to authenticated
  using (team_member_id = public.my_member_id());

drop policy if exists staff_reviews_own_insert on public.staff_reviews;
create policy staff_reviews_own_insert on public.staff_reviews
  for insert to authenticated
  with check (team_member_id = public.my_member_id());

-- Their own row, and only while it has not been sent.
drop policy if exists staff_reviews_own_update on public.staff_reviews;
create policy staff_reviews_own_update on public.staff_reviews
  for update to authenticated
  using (team_member_id = public.my_member_id() and submitted_at is null)
  with check (team_member_id = public.my_member_id());

drop policy if exists staff_reviews_admin_select on public.staff_reviews;
create policy staff_reviews_admin_select on public.staff_reviews
  for select to authenticated
  using (coalesce(public.my_role() = 'admin', false));

-- Admins reopen a sent questionnaire by clearing submitted_at.
drop policy if exists staff_reviews_admin_update on public.staff_reviews;
create policy staff_reviews_admin_update on public.staff_reviews
  for update to authenticated
  using (coalesce(public.my_role() = 'admin', false))
  with check (coalesce(public.my_role() = 'admin', false));
