begin;

create table public.agent_office_tasks (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null check (char_length(id) between 1 and 96 and id ~ '^[a-zA-Z0-9_-]+$'),
  payload jsonb not null,
  updated_at timestamptz not null default clock_timestamp(),
  deleted_at timestamptz,
  primary key (user_id, id),
  constraint agent_office_valid_payload check (
    jsonb_typeof(payload) = 'object'
    and octet_length(payload::text) <= 65536
    and (
      (deleted_at is not null and payload = '{}'::jsonb)
      or (deleted_at is null and payload->>'id' is not distinct from id
          and coalesce(payload->>'status', '') in ('queued','running','done')
          and coalesce(payload->>'skill', '') in ('checklist','summary','analysis')
          and char_length(coalesce(payload->>'_processor_id', '')) between 1 and 128)
    )
  )
);
create index agent_office_tasks_owner_change_idx
  on public.agent_office_tasks (user_id, updated_at desc);

-- Avoid exposing privileged functions; this invoker trigger only acts on its incoming row.
create function public.agent_office_stamp_task()
returns trigger
language plpgsql security invoker set search_path = ''
as $$
begin
  if TG_OP = 'UPDATE' then
    new.updated_at := greatest(pg_catalog.clock_timestamp(), old.updated_at + interval '1 microsecond');
  else
    new.updated_at := pg_catalog.clock_timestamp();
  end if;
  if new.deleted_at is not null then
    new.deleted_at := new.updated_at;
  end if;
  return new;
end;
$$;
revoke all on function public.agent_office_stamp_task() from public, anon, authenticated;
create trigger agent_office_stamp_task before insert or update
  on public.agent_office_tasks for each row execute function public.agent_office_stamp_task();

alter table public.agent_office_tasks enable row level security;
alter table public.agent_office_tasks force row level security;
revoke all on public.agent_office_tasks from public, anon, authenticated;
grant select, insert (user_id, id, payload), update (payload, deleted_at)
  on public.agent_office_tasks to authenticated;

create policy agent_office_read_own on public.agent_office_tasks
  for select to authenticated
  using (user_id = (select auth.uid()) and coalesce((select auth.jwt())->>'is_anonymous', 'false') <> 'true');

create policy agent_office_create_own on public.agent_office_tasks
  for insert to authenticated
  with check (user_id = (select auth.uid()) and coalesce((select auth.jwt())->>'is_anonymous', 'false') <> 'true'
    and deleted_at is null);

create policy agent_office_update_live_own on public.agent_office_tasks
  for update to authenticated
  using (user_id = (select auth.uid()) and coalesce((select auth.jwt())->>'is_anonymous', 'false') <> 'true'
    and deleted_at is null)
  with check (user_id = (select auth.uid()) and coalesce((select auth.jwt())->>'is_anonymous', 'false') <> 'true');

commit;
