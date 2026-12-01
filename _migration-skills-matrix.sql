-- =============================================================================
-- Factory Portal: Skills Matrix (1 Dec 2026)
-- =============================================================================
-- Who can do what on the factory floor. Managers and admins only: every policy
-- below checks is_manager(), and nothing is granted to logged-out visitors.
--
--   skills_matrix_skills    the rows of the matrix (section + skill name)
--   skills_matrix_ratings   one level per person per skill
--                           0 not rated, 1 interested in learning, 2 learning,
--                           3 can do under supervision, 4 competent without
--                           supervision, 5 can train others
--   skills_matrix_people    people hidden from the matrix (default is shown)
--   skills_matrix_reviews   a saved copy of the matrix per quarterly review
-- =============================================================================

create table if not exists public.skills_matrix_skills (
  id          bigint generated always as identity primary key,
  grp         text not null,
  name        text not null,
  sort_order  integer not null default 0,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now()
);

create table if not exists public.skills_matrix_ratings (
  team_member_id bigint not null references public.team_members(id) on delete cascade,
  skill_id       bigint not null references public.skills_matrix_skills(id) on delete cascade,
  level          smallint not null default 0 check (level between 0 and 5),
  updated_at     timestamptz not null default now(),
  updated_by     bigint references public.team_members(id) on delete set null,
  primary key (team_member_id, skill_id)
);
create index if not exists skills_matrix_ratings_skill_idx on public.skills_matrix_ratings(skill_id);

create table if not exists public.skills_matrix_people (
  team_member_id bigint primary key references public.team_members(id) on delete cascade,
  hidden         boolean not null default false
);

create table if not exists public.skills_matrix_reviews (
  id               bigint generated always as identity primary key,
  label            text not null unique,            -- e.g. 'Q4 2026'
  reviewed_at      timestamptz not null default now(),
  reviewed_by      bigint references public.team_members(id) on delete set null,
  reviewed_by_name text,
  ratings          jsonb not null default '{}'::jsonb,  -- {r:{"member_skill":level}, skills:{id:{g,n}}, people:{id:name}}
  summary          jsonb not null default '{}'::jsonb   -- {competent, training, gaps, single, skills, people}
);

do $$
declare t text;
begin
  foreach t in array array['skills_matrix_skills','skills_matrix_ratings','skills_matrix_people','skills_matrix_reviews'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('drop policy if exists %I on public.%I', t||'_mgr', t);
    execute format('create policy %I on public.%I for all to authenticated using (public.is_manager()) with check (public.is_manager())', t||'_mgr', t);
  end loop;
end $$;

-- Starting list. Managers change it on the page (Edit skills).
insert into public.skills_matrix_skills (grp, name, sort_order)
select v.grp, v.name, v.sort_order
from (values
  ('Fabrication stages (ESP)', 'Cut', 101),
  ('Fabrication stages (ESP)', 'Machine & Prep', 102),
  ('Fabrication stages (ESP)', 'Frame Assemble', 103),
  ('400 Series', '411 Top Hung Bifold', 201),
  ('400 Series', '400 Hinged Doors', 202),
  ('400 Series', '400 Pivot Doors', 203),
  ('400 Series', '400 Fixed Frames', 204),
  ('500 Series', '504 Sliding Window', 301),
  ('500 Series', '514 Double Hung', 302),
  ('500 Series', '516 / 517 Awning & Casement', 303),
  ('500 Series', '525 Louvres', 304),
  ('500 Series', '541 / 542 Stacker Sliding Door', 305),
  ('500 Series', '548 / 549 Hinged & Bifold', 306),
  ('600 Series', '602 Sliding Window', 401),
  ('600 Series', '613 Double Hung Window', 402),
  ('600 Series', '616 Awning & Casement Window', 403),
  ('600 Series', '618 Stacker Door', 404),
  ('Screens', 'Fly Screens', 501),
  ('Screens', 'Invisi-Gard', 502),
  ('Delivery', 'Load Truck', 601),
  ('Delivery', 'Drive Truck', 602),
  ('Delivery', 'Unload Truck', 603),
  ('Licences & safety', 'Forklift', 701),
  ('Licences & safety', 'First Aid', 702),
  ('Licences & safety', 'Emergency Response', 703)
) as v(grp, name, sort_order)
where not exists (select 1 from public.skills_matrix_skills);
