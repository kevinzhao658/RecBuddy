-- Local stacks only: `supabase start` / `db reset` run this before the
-- migrations; `db push` skips it, so cloud projects are untouched.
--
-- The Supabase CLI no longer auto-grants new public tables, sequences and
-- functions to the Data API roles (removed 2026-10-30). Our migrations were
-- written against that legacy default and only add targeted revokes, so a
-- fresh local database would otherwise deny even service_role on most tables.
-- This restores the default the cloud projects were built with, so a fresh
-- local database matches prod grant for grant.
--
-- New migrations should still grant explicitly on any table they create:
-- a cloud project may stop auto-granting too, and this file would hide that.
alter default privileges for role postgres in schema public
  grant all on tables to anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  grant all on sequences to anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  grant all on functions to anon, authenticated, service_role;
