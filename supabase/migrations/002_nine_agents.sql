-- Finance OS template: complete nine-agent team.
begin;

do $$
declare r text;
begin
  foreach r in array array['fos_guardian', 'fos_designer', 'fos_personal'] loop
    if not exists (select 1 from pg_roles where rolname = r) then
      execute format('create role %I nologin nosuperuser nocreatedb nocreaterole noinherit nobypassrls', r);
    end if;
  end loop;
end $$;

-- Inventory metadata only. Credentials remain in an external secret vault.
create table agents.access_inventory (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  financial_account_id uuid references core.financial_accounts(id),
  system_alias text not null unique,
  purpose text not null,
  access_level text not null check (access_level in ('none', 'read_only', 'file_import')),
  responsible_agent_id uuid references agents.registry(id),
  status text not null default 'requested' check (status in ('requested', 'active', 'expired', 'revoked')),
  priority smallint not null default 2 check (priority between 0 and 2),
  consent_expires_on date,
  review_on date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index access_inventory_entity_idx on agents.access_inventory(entity_id);
create index access_inventory_account_idx on agents.access_inventory(financial_account_id);
create index access_inventory_agent_idx on agents.access_inventory(responsible_agent_id);

-- Dashboard UX reviews are separate from the independent Auditor's evaluations.
create table agents.dashboard_reviews (
  id uuid primary key default gen_random_uuid(),
  screen text not null,
  version integer not null check (version > 0),
  content_sha256 text not null check (content_sha256 ~ '^[0-9a-f]{64}$'),
  result text not null check (result in ('PASS', 'HOLD')),
  notes text not null,
  created_at timestamptz not null default now()
);

do $$
declare t text;
begin
  foreach t in array array['agents.access_inventory', 'agents.dashboard_reviews'] loop
    execute format('alter table %s enable row level security', t);
    execute format('revoke all on table %s from public', t);
    execute format('create trigger b_privacy before insert or update on %s for each row execute function core.privacy_guard()', t);
    execute format('create trigger c_production_gate before insert or update or delete on %s for each row execute function core.enforce_production_gate()', t);
    execute format('create trigger z_audit after insert or update or delete on %s for each row execute function audit.record_change()', t);
  end loop;
end $$;

create trigger a_immutable before update or delete on agents.dashboard_reviews
for each row execute function audit.prevent_mutation();
create trigger a_no_truncate before truncate on agents.dashboard_reviews
for each statement execute function audit.prevent_mutation();

do $$
declare r text;
begin
  foreach r in array array['anon', 'authenticated', 'service_role'] loop
    if exists (select 1 from pg_roles where rolname = r) then
      execute format('revoke all on table agents.access_inventory, agents.dashboard_reviews from %I', r);
    end if;
  end loop;
end $$;

grant usage on schema core, agents to fos_guardian, fos_designer, fos_personal;
grant usage on schema treasury, wealth, plan to fos_designer, fos_personal;
grant usage on schema docs, ledger, brain to fos_personal;

create temporary table fos_grants_002 (
  role_name text not null,
  object_name text not null,
  privilege text not null
) on commit drop;

insert into fos_grants_002
select r, o, 'SELECT'
from unnest(array['fos_owner','fos_executor','fos_maestro','fos_auditor']) r
cross join unnest(array['agents.access_inventory','agents.dashboard_reviews']) o;

insert into fos_grants_002 values
  ('fos_executor','agents.access_inventory','INSERT'),
  ('fos_executor','agents.access_inventory','UPDATE');

-- Access guardian: inventory only, no transactions or financial balances.
insert into fos_grants_002
select 'fos_guardian', o, 'SELECT'
from unnest(array[
  'core.environment','core.entities','core.financial_accounts',
  'agents.registry','agents.tasks','agents.access_inventory'
]) o;
insert into fos_grants_002 values
  ('fos_guardian','agents.access_inventory','INSERT'),
  ('fos_guardian','agents.access_inventory','UPDATE');

-- Dashboard designer: reporting views and the underlying data those views use.
insert into fos_grants_002
select 'fos_designer', o, 'SELECT'
from unnest(array[
  'core.environment','core.entities','core.fx_rates',
  'plan.asset_classes','treasury.cash_positions',
  'wealth.assets','wealth.liabilities','wealth.valuations',
  'wealth.current_assets','wealth.current_liabilities','wealth.net_worth',
  'agents.registry','agents.tasks','agents.dashboard_reviews'
]) o;
insert into fos_grants_002 values
  ('fos_designer','agents.dashboard_reviews','INSERT');

-- Personal finance assistant: analysis and notes, no financial writes.
insert into fos_grants_002
select 'fos_personal', n.nspname || '.' || c.relname, 'SELECT'
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where c.relkind in ('r','v')
  and n.nspname in ('core','docs','ledger','treasury','wealth','plan','brain');
insert into fos_grants_002 values
  ('fos_personal','agents.registry','SELECT'),
  ('fos_personal','agents.tasks','SELECT'),
  ('fos_personal','brain.memories','INSERT');

-- Architect reads dashboard reviews to implement corrections.
insert into fos_grants_002 values
  ('fos_architect','agents.dashboard_reviews','SELECT');

-- Connector also loads daily exchange rates.
insert into fos_grants_002 values
  ('fos_connector','core.fx_rates','INSERT');

do $$
declare
  g record;
  k "char";
begin
  for g in select distinct * from fos_grants_002 loop
    execute format('grant %s on table %s to %I', g.privilege, g.object_name, g.role_name);
    select relkind into k from pg_class where oid = g.object_name::regclass;
    if k = 'r' then
      if g.privilege = 'SELECT' then
        execute format('create policy %I on %s for select to %I using (true)',
          g.role_name || '_select', g.object_name, g.role_name);
      elsif g.privilege = 'INSERT' then
        execute format('create policy %I on %s for insert to %I with check (true)',
          g.role_name || '_insert', g.object_name, g.role_name);
      elsif g.privilege = 'UPDATE' then
        execute format('create policy %I on %s for update to %I using (true) with check (true)',
          g.role_name || '_update', g.object_name, g.role_name);
      end if;
    end if;
  end loop;
end $$;

grant execute on function core.current_actor() to fos_guardian, fos_designer, fos_personal;
grant execute on function core.assert_no_sensitive_data(jsonb) to fos_guardian, fos_designer, fos_personal;
grant execute on function core.convert_currency(numeric, text, text) to fos_designer, fos_personal;

commit;
