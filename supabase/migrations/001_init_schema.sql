-- Finance OS template: initial generic schema.
-- Requires PostgreSQL 15 or later. Contains no real data.

begin;

create schema core;
create schema raw;
create schema docs;
create schema ledger;
create schema treasury;
create schema wealth;
create schema plan;
create schema brain;
create schema agents;
create schema audit;

comment on schema core is 'Entities, ownership, accounts, chart of accounts and exchange rates.';
comment on schema raw is 'Immutable landing zone for redacted source data.';
comment on schema docs is 'Documents, extractions and categorization drafts.';
comment on schema ledger is 'Normalized transactions and double-entry accounting.';
comment on schema treasury is 'Cash positions, payables, receivables and debt.';
comment on schema wealth is 'Assets, liabilities, valuations and commitments.';
comment on schema plan is 'Asset classes, taxonomies, budgets and forecasts.';
comment on schema brain is 'Decisions, memories, lessons and playbooks.';
comment on schema agents is 'Agent registry, tasks, change packages, approvals and independent reviews.';
comment on schema audit is 'Append-only history of database changes.';

create domain core.currency_code as text check (value in ('USD', 'BRL'));

-- ---------------------------------------------------------------------------
-- core
-- ---------------------------------------------------------------------------
create table core.environment (
  singleton boolean primary key default true check (singleton),
  name text not null check (name in ('local', 'homolog', 'production')),
  updated_at timestamptz not null default now()
);
insert into core.environment (singleton, name) values (true, 'local');

create table core.entities (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  entity_kind text not null check (entity_kind in ('personal', 'trust', 'holding', 'company')),
  country text not null check (country in ('US', 'BR')),
  region text,
  functional_currency core.currency_code not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table core.ownership (
  id uuid primary key default gen_random_uuid(),
  owner_entity_id uuid not null references core.entities(id),
  owned_entity_id uuid not null references core.entities(id),
  ownership_pct numeric(5,2) not null check (ownership_pct > 0 and ownership_pct <= 100),
  effective_from date not null,
  effective_to date,
  check (owner_entity_id <> owned_entity_id),
  check (effective_to is null or effective_to >= effective_from),
  unique (owner_entity_id, owned_entity_id, effective_from)
);

create table core.financial_accounts (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  alias text not null unique,
  institution_name text not null,
  account_type text not null check (account_type in ('checking', 'savings', 'brokerage', 'credit_card', 'wallet')),
  currency core.currency_code not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
comment on table core.financial_accounts is 'Financial accounts identified only by internal aliases. Never store account numbers.';

create table core.chart_of_accounts (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  account_type text not null check (account_type in ('asset', 'liability', 'equity', 'revenue', 'expense')),
  parent_id uuid references core.chart_of_accounts(id),
  is_active boolean not null default true
);

create table core.fx_rates (
  rate_date date not null,
  base_currency core.currency_code not null,
  quote_currency core.currency_code not null,
  rate numeric(20,8) not null check (rate > 0),
  source text not null,
  primary key (rate_date, base_currency, quote_currency),
  check (base_currency <> quote_currency)
);

create table core.periods (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  period_start date not null,
  period_end date not null,
  status text not null default 'open' check (status in ('open', 'closed')),
  check (period_end >= period_start),
  unique (entity_id, period_start)
);

-- ---------------------------------------------------------------------------
-- agents and governance
-- ---------------------------------------------------------------------------
create table agents.registry (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  display_name text not null,
  responsibility text not null,
  reports_to text not null,
  db_role text not null unique,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table agents.tasks (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  owner_agent_id uuid not null references agents.registry(id),
  entity_id uuid references core.entities(id),
  status text not null default 'todo' check (status in ('todo', 'in_progress', 'blocked', 'done', 'cancelled')),
  priority integer not null default 3 check (priority between 1 and 5),
  acceptance_criteria text,
  result jsonb,
  idempotency_key text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table agents.runs (
  id uuid primary key default gen_random_uuid(),
  agent_id uuid not null references agents.registry(id),
  task_id uuid references agents.tasks(id),
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  status text not null check (status in ('running', 'succeeded', 'failed')),
  summary text,
  idempotency_key text not null unique
);

-- Every revision is a new immutable row. Reviews and approvals bind to its hash.
create table agents.change_packages (
  id uuid primary key default gen_random_uuid(),
  code text not null,
  version integer not null check (version > 0),
  kind text not null check (kind in ('ddl', 'data', 'load')),
  title text not null,
  content text not null,
  content_sha256 text not null,
  rollback_plan text not null,
  proposed_by_agent_id uuid not null references agents.registry(id),
  created_at timestamptz not null default now(),
  unique (code, version)
);

create table agents.approvals (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity unique,
  kind text not null check (kind in ('production_change', 'ledger_posting', 'payment', 'tax_filing', 'invoice_issuance')),
  package_id uuid references agents.change_packages(id),
  subject_ref text not null,
  subject_sha256 text not null check (subject_sha256 ~ '^[0-9a-f]{64}$'),
  decision text not null check (decision in ('approved', 'rejected', 'revoked')),
  approver_label text not null,
  reason text,
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  check ((kind = 'production_change') = (package_id is not null))
);
comment on table agents.approvals is 'Append-only decisions made by a human. Agents cannot insert approvals.';

create table agents.incidents (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('data_integrity', 'governance', 'privacy', 'security', 'other')),
  severity text not null check (severity in ('low', 'medium', 'high', 'critical')),
  title text not null,
  details jsonb not null default '{}'::jsonb,
  status text not null default 'open' check (status in ('open', 'resolved')),
  related_incident_id uuid references agents.incidents(id),
  created_at timestamptz not null default now()
);

create table agents.evals (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity unique,
  name text not null,
  package_id uuid references agents.change_packages(id),
  package_sha256 text check (package_sha256 is null or package_sha256 ~ '^[0-9a-f]{64}$'),
  result text not null check (result in ('PASS', 'FAIL')),
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  check ((package_id is null) = (package_sha256 is null))
);

-- ---------------------------------------------------------------------------
-- raw
-- ---------------------------------------------------------------------------
create table raw.sources (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  entity_id uuid not null references core.entities(id),
  source_type text not null check (source_type in ('bank_api', 'file', 'email', 'manual')),
  description text not null,
  created_at timestamptz not null default now()
);

create table raw.source_runs (
  id uuid primary key default gen_random_uuid(),
  source_id uuid not null references raw.sources(id),
  idempotency_key text not null unique,
  started_at timestamptz not null,
  finished_at timestamptz,
  status text not null check (status in ('succeeded', 'partial', 'failed')),
  records_count integer not null default 0 check (records_count >= 0),
  error_summary text
);

create table raw.records (
  id uuid primary key default gen_random_uuid(),
  source_id uuid not null references raw.sources(id),
  source_run_id uuid not null references raw.source_runs(id),
  financial_account_id uuid references core.financial_accounts(id),
  record_type text not null,
  natural_key text not null,
  record_date date not null,
  amount numeric(20,2),
  currency core.currency_code,
  payload jsonb not null default '{}'::jsonb,
  supersedes_id uuid references raw.records(id),
  ingested_at timestamptz not null default now(),
  unique (source_id, natural_key),
  check ((amount is null) = (currency is null))
);
comment on table raw.records is 'Append-only redacted source records. Corrections are new records that supersede earlier ones.';

create table raw.coverage_events (
  id uuid primary key default gen_random_uuid(),
  source_id uuid not null references raw.sources(id),
  financial_account_id uuid references core.financial_accounts(id),
  gap_key text not null,
  gap_from date not null,
  gap_to date not null,
  status text not null check (status in ('open', 'closed')),
  reason text not null,
  source_run_id uuid references raw.source_runs(id),
  created_at timestamptz not null default now(),
  seq bigint generated always as identity unique,
  check (gap_to >= gap_from)
);

-- ---------------------------------------------------------------------------
-- plan
-- ---------------------------------------------------------------------------
create table plan.asset_classes (
  id smallint primary key check (id between 1 and 14),
  code text not null unique,
  name_pt text not null,
  name_en text not null,
  liquidity text not null check (liquidity in ('immediate', 'high', 'medium', 'low'))
);

create table plan.categories (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name_pt text not null,
  name_en text not null,
  parent_id uuid references plan.categories(id),
  chart_account_id uuid references core.chart_of_accounts(id)
);

create table plan.budgets (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  category_id uuid not null references plan.categories(id),
  period_start date not null,
  period_end date not null,
  amount numeric(20,2) not null check (amount >= 0),
  currency core.currency_code not null,
  check (period_end >= period_start),
  unique (entity_id, category_id, period_start)
);

create table plan.forecasts (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  as_of date not null,
  target_date date not null,
  scenario text not null,
  projected_cash numeric(20,2) not null,
  currency core.currency_code not null,
  assumptions text,
  unique (entity_id, as_of, target_date, scenario, currency)
);

-- ---------------------------------------------------------------------------
-- docs
-- ---------------------------------------------------------------------------
create table docs.documents (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  financial_account_id uuid references core.financial_accounts(id),
  doc_type text not null check (doc_type in ('statement', 'invoice', 'contract', 'tax', 'valuation', 'other')),
  title text not null,
  storage_path text not null,
  content_sha256 text not null check (content_sha256 ~ '^[0-9a-f]{64}$'),
  period_start date,
  period_end date,
  status text not null default 'received' check (status in ('received', 'extracted', 'needs_review', 'reviewed', 'rejected')),
  created_at timestamptz not null default now(),
  unique (entity_id, content_sha256),
  check (period_end is null or period_start is null or period_end >= period_start)
);

create table docs.extractions (
  id uuid primary key default gen_random_uuid(),
  document_id uuid not null references docs.documents(id),
  extractor text not null,
  extraction_version integer not null check (extraction_version > 0),
  method text not null check (method in ('text', 'ocr', 'structured')),
  fields jsonb not null default '{}'::jsonb,
  confidence numeric(4,3) not null check (confidence between 0 and 1),
  balance_check_ok boolean,
  created_at timestamptz not null default now(),
  unique (document_id, extraction_version)
);

create table docs.statement_lines (
  id uuid primary key default gen_random_uuid(),
  document_id uuid not null references docs.documents(id),
  extraction_id uuid not null references docs.extractions(id),
  line_number integer not null check (line_number > 0),
  txn_date date not null,
  description text not null,
  amount numeric(20,2) not null,
  currency core.currency_code not null,
  raw_record_id uuid references raw.records(id),
  unique (extraction_id, line_number)
);

create table docs.categorization_drafts (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  raw_record_id uuid references raw.records(id),
  statement_line_id uuid references docs.statement_lines(id),
  category_id uuid not null references plan.categories(id),
  amount numeric(20,2) not null,
  currency core.currency_code not null,
  confidence numeric(4,3) not null check (confidence between 0 and 1),
  justification text not null,
  status text not null default 'draft' check (status in ('draft', 'needs_review', 'submitted', 'rejected')),
  idempotency_key text not null unique,
  created_at timestamptz not null default now(),
  check (raw_record_id is not null or statement_line_id is not null)
);

-- ---------------------------------------------------------------------------
-- ledger
-- ---------------------------------------------------------------------------
create table ledger.transactions (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  financial_account_id uuid not null references core.financial_accounts(id),
  raw_record_id uuid unique references raw.records(id),
  document_id uuid references docs.documents(id),
  draft_id uuid unique references docs.categorization_drafts(id),
  txn_date date not null,
  description text not null,
  amount numeric(20,2) not null,
  currency core.currency_code not null,
  category_id uuid references plan.categories(id),
  created_at timestamptz not null default now()
);

create table ledger.journal_entries (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  entry_date date not null,
  memo text not null,
  currency core.currency_code not null,
  transaction_id uuid references ledger.transactions(id),
  approval_id uuid not null references agents.approvals(id),
  reversal_of uuid unique references ledger.journal_entries(id),
  created_at timestamptz not null default now()
);

create table ledger.journal_lines (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references ledger.journal_entries(id),
  chart_account_id uuid not null references core.chart_of_accounts(id),
  debit numeric(20,2) not null default 0 check (debit >= 0),
  credit numeric(20,2) not null default 0 check (credit >= 0),
  memo text,
  check ((debit > 0 and credit = 0) or (credit > 0 and debit = 0))
);

create table ledger.reconciliations (
  id uuid primary key default gen_random_uuid(),
  financial_account_id uuid not null references core.financial_accounts(id),
  period_id uuid not null references core.periods(id),
  statement_balance numeric(20,2) not null,
  ledger_balance numeric(20,2) not null,
  currency core.currency_code not null,
  status text not null check (status in ('matched', 'difference')),
  created_at timestamptz not null default now(),
  check ((status = 'matched') = (statement_balance = ledger_balance)),
  unique (financial_account_id, period_id)
);

-- ---------------------------------------------------------------------------
-- treasury
-- ---------------------------------------------------------------------------
create table treasury.cash_positions (
  id uuid primary key default gen_random_uuid(),
  financial_account_id uuid not null references core.financial_accounts(id),
  as_of date not null,
  amount numeric(20,2) not null,
  available_amount numeric(20,2) not null,
  currency core.currency_code not null,
  raw_record_id uuid references raw.records(id),
  created_at timestamptz not null default now(),
  unique (financial_account_id, as_of)
);

create table treasury.bills (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  counterparty text not null,
  description text not null,
  due_date date not null,
  amount numeric(20,2) not null check (amount > 0),
  currency core.currency_code not null,
  status text not null default 'open' check (status in ('open', 'paid', 'cancelled')),
  document_id uuid references docs.documents(id),
  journal_entry_id uuid references ledger.journal_entries(id),
  created_at timestamptz not null default now()
);

create table treasury.receivables (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  counterparty text not null,
  description text not null,
  due_date date not null,
  amount numeric(20,2) not null check (amount > 0),
  currency core.currency_code not null,
  status text not null default 'open' check (status in ('open', 'received', 'cancelled')),
  document_id uuid references docs.documents(id),
  journal_entry_id uuid references ledger.journal_entries(id),
  created_at timestamptz not null default now()
);

-- A request is only a record. This template has no payment execution capability.
create table treasury.payment_requests (
  id uuid primary key default gen_random_uuid(),
  bill_id uuid not null references treasury.bills(id),
  amount numeric(20,2) not null check (amount > 0),
  currency core.currency_code not null,
  requested_by_agent_id uuid not null references agents.registry(id),
  approval_id uuid references agents.approvals(id),
  status text not null default 'pending' check (status in ('pending', 'approved', 'cancelled')),
  created_at timestamptz not null default now(),
  check (status <> 'approved' or approval_id is not null)
);

-- ---------------------------------------------------------------------------
-- wealth
-- ---------------------------------------------------------------------------
create table wealth.assets (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  asset_class_id smallint not null references plan.asset_classes(id),
  name text not null,
  country text not null check (country in ('US', 'BR')),
  currency core.currency_code not null,
  financial_account_id uuid unique references core.financial_accounts(id),
  acquired_on date,
  is_active boolean not null default true,
  include_in_total boolean not null default true,
  document_id uuid references docs.documents(id),
  created_at timestamptz not null default now(),
  check (financial_account_id is null or asset_class_id = 1)
);

create table wealth.liabilities (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  liability_type text not null check (liability_type in ('mortgage', 'loan', 'credit_card', 'other')),
  name text not null,
  lender text not null,
  currency core.currency_code not null,
  secured_by_asset_id uuid references wealth.assets(id),
  interest_rate numeric(7,4) check (interest_rate >= 0),
  maturity_date date,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table wealth.valuations (
  id uuid primary key default gen_random_uuid(),
  asset_id uuid references wealth.assets(id),
  liability_id uuid references wealth.liabilities(id),
  valued_on date not null,
  amount numeric(20,2) not null check (amount >= 0),
  currency core.currency_code not null,
  method text not null,
  confidence text not null default 'estimated' check (confidence in ('confirmed', 'estimated', 'to_verify')),
  document_id uuid references docs.documents(id),
  created_at timestamptz not null default now(),
  check (num_nonnulls(asset_id, liability_id) = 1)
);
create unique index valuations_asset_date_uq on wealth.valuations(asset_id, valued_on) where asset_id is not null;
create unique index valuations_liability_date_uq on wealth.valuations(liability_id, valued_on) where liability_id is not null;

create table wealth.policies (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  asset_id uuid references wealth.assets(id),
  insurer text not null,
  policy_type text not null,
  coverage_amount numeric(20,2) not null check (coverage_amount >= 0),
  premium numeric(20,2) not null check (premium >= 0),
  currency core.currency_code not null,
  effective_from date not null,
  effective_to date
);

create table wealth.commitments (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references core.entities(id),
  asset_id uuid references wealth.assets(id),
  description text not null,
  remaining_amount numeric(20,2) not null check (remaining_amount >= 0),
  currency core.currency_code not null,
  next_due_date date,
  is_active boolean not null default true
);
comment on table wealth.commitments is 'Future commitments, reported separately from liabilities.';

create table treasury.debt_installments (
  id uuid primary key default gen_random_uuid(),
  liability_id uuid not null references wealth.liabilities(id),
  due_date date not null,
  principal numeric(20,2) not null check (principal >= 0),
  interest numeric(20,2) not null check (interest >= 0),
  currency core.currency_code not null,
  status text not null default 'scheduled' check (status in ('scheduled', 'paid')),
  unique (liability_id, due_date)
);

-- ---------------------------------------------------------------------------
-- brain
-- ---------------------------------------------------------------------------
create table brain.memories (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid references core.entities(id),
  kind text not null check (kind in ('fact', 'preference', 'rule', 'context')),
  body text not null,
  source text not null,
  author_agent_id uuid references agents.registry(id),
  valid_until date,
  created_at timestamptz not null default now()
);

create table brain.decisions (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid references core.entities(id),
  title text not null,
  body text not null,
  rationale text not null,
  decided_by text not null,
  decided_at timestamptz not null default now(),
  supersedes_id uuid references brain.decisions(id),
  created_at timestamptz not null default now()
);

create table brain.lessons (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  incorrect_behavior text not null,
  correct_behavior text not null,
  created_at timestamptz not null default now()
);

create table brain.playbooks (
  id uuid primary key default gen_random_uuid(),
  slug text not null,
  version integer not null check (version > 0),
  title text not null,
  body text not null,
  created_at timestamptz not null default now(),
  unique (slug, version)
);

-- ---------------------------------------------------------------------------
-- audit
-- ---------------------------------------------------------------------------
create table audit.log (
  id bigint generated always as identity primary key,
  occurred_at timestamptz not null default clock_timestamp(),
  schema_name text not null,
  table_name text not null,
  operation text not null check (operation in ('INSERT', 'UPDATE', 'DELETE')),
  old_row jsonb,
  new_row jsonb,
  actor text not null,
  transaction_id bigint not null,
  change_package_id text
);
create index audit_log_table_time_idx on audit.log(schema_name, table_name, occurred_at);

-- ---------------------------------------------------------------------------
-- roles
-- ---------------------------------------------------------------------------
do $$
declare r text;
begin
  foreach r in array array[
    'fos_owner', 'fos_executor', 'fos_maestro', 'fos_arquiteto',
    'fos_conector', 'fos_leitor', 'fos_auditor'
  ] loop
    if not exists (select 1 from pg_roles where rolname = r) then
      execute format('create role %I nologin nosuperuser nocreatedb nocreaterole noinherit nobypassrls', r);
    end if;
  end loop;
end $$;

create function core.current_actor() returns text
language sql stable set search_path = '' as $$
  select coalesce(nullif(current_setting('role', true), 'none'), session_user::text)
$$;

create function agents.set_package_hash() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.content_sha256 := encode(sha256(convert_to(new.content, 'UTF8')), 'hex');
  return new;
end $$;
create trigger a_package_hash before insert on agents.change_packages
for each row execute function agents.set_package_hash();

-- ---------------------------------------------------------------------------
-- privacy checks
-- ---------------------------------------------------------------------------
create function core.assert_no_sensitive_data(j jsonb) returns void
language plpgsql set search_path = '' as $$
declare
  item record;
  k text;
  v text;
begin
  if j is null then return; end if;
  if jsonb_typeof(j) = 'object' then
    for item in select key, value from jsonb_each(j) loop
      k := lower(regexp_replace(item.key, '[^a-zA-Z0-9]', '', 'g'));
      if k = any (array[
        'ssn', 'cpf', 'cnpj', 'ein', 'taxid', 'taxidentifier',
        'accountnumber', 'bankaccountnumber', 'routingnumber', 'iban',
        'cardnumber', 'last4', 'accountlast4', 'password', 'apikey',
        'privatekey', 'accesstoken', 'clientsecret'
      ]) and jsonb_typeof(item.value) <> 'null' then
        raise exception 'Sensitive field is not allowed: %', item.key using errcode = '23514';
      end if;
      perform core.assert_no_sensitive_data(item.value);
    end loop;
  elsif jsonb_typeof(j) = 'array' then
    for item in select value from jsonb_array_elements(j) loop
      perform core.assert_no_sensitive_data(item.value);
    end loop;
  elsif jsonb_typeof(j) = 'string' then
    v := j #>> '{}';
    if v ~ '[0-9]{3}-[0-9]{2}-[0-9]{4}'
       or v ~ '[0-9]{3}\.[0-9]{3}\.[0-9]{3}-[0-9]{2}'
       or v ~ '[0-9]{2}\.[0-9]{3}\.[0-9]{3}/[0-9]{4}-[0-9]{2}'
       or v ~ '-----BEGIN [A-Z ]*PRIVATE KEY-----' then
      raise exception 'Sensitive identifier or secret detected; redact before storing' using errcode = '23514';
    end if;
  end if;
end $$;

create function core.privacy_guard() returns trigger
language plpgsql set search_path = '' as $$
begin
  perform core.assert_no_sensitive_data(to_jsonb(new));
  return new;
end $$;

-- ---------------------------------------------------------------------------
-- immutability and audit
-- ---------------------------------------------------------------------------
create function audit.prevent_mutation() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception '%.% is append-only; % is not allowed', tg_table_schema, tg_table_name, tg_op
    using errcode = '55000';
end $$;

-- The audit writer is the only privileged trigger. It prevents agents from
-- inserting forged audit entries directly.
create function audit.record_change() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into audit.log(schema_name, table_name, operation, old_row, new_row, actor, transaction_id, change_package_id)
  values (
    tg_table_schema,
    tg_table_name,
    tg_op,
    case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) else null end,
    case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) else null end,
    core.current_actor(),
    txid_current(),
    nullif(current_setting('app.change_package_id', true), '')
  );
  return null;
end $$;

-- ---------------------------------------------------------------------------
-- production gate
-- ---------------------------------------------------------------------------
create function agents.package_is_authorized(p_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists (
    select 1
    from agents.change_packages p
    join lateral (
      select e.result, e.package_sha256
      from agents.evals e
      where e.package_id = p.id
      order by e.seq desc
      limit 1
    ) review on true
    join lateral (
      select a.decision, a.subject_sha256, a.expires_at
      from agents.approvals a
      where a.package_id = p.id and a.kind = 'production_change'
      order by a.seq desc
      limit 1
    ) approval on true
    where p.id = p_id
      and review.result = 'PASS'
      and review.package_sha256 = p.content_sha256
      and approval.decision = 'approved'
      and approval.subject_sha256 = p.content_sha256
      and (approval.expires_at is null or approval.expires_at > now())
      and not exists (
        select 1 from agents.change_packages newer
        where newer.code = p.code and newer.version > p.version
      )
  )
$$;

create function core.enforce_production_gate() returns trigger
language plpgsql set search_path = '' as $$
declare
  env text;
  actor text := core.current_actor();
  pkg text := nullif(current_setting('app.change_package_id', true), '');
begin
  select e.name into env from core.environment e where e.singleton;
  if env is null then
    raise exception 'Environment is not configured';
  end if;

  if env = 'production' then
    -- Independent auditor findings and human decisions must remain possible.
    if tg_op = 'INSERT' and tg_table_schema = 'agents'
       and tg_table_name in ('incidents', 'evals') and actor = 'fos_auditor' then
      return new;
    end if;
    if tg_op = 'INSERT' and tg_table_schema = 'agents'
       and tg_table_name = 'approvals' and actor = 'fos_owner' then
      return new;
    end if;
    -- Allow the human owner to register a reviewed package in production.
    if tg_op = 'INSERT' and tg_table_schema = 'agents'
       and tg_table_name = 'change_packages' and actor = 'fos_owner' then
      return new;
    end if;

    if actor <> 'fos_executor' then
      raise exception 'Production writes require the controlled executor role' using errcode = '42501';
    end if;
    if pkg is null or not agents.package_is_authorized(pkg::uuid) then
      raise exception 'Production write requires Auditor PASS and human approval for the same package version'
        using errcode = '42501';
    end if;
    if tg_table_schema = 'core' and tg_table_name = 'environment' then
      raise exception 'Environment cannot be changed through a data package' using errcode = '42501';
    end if;
  end if;

  if tg_op = 'DELETE' then return old; else return new; end if;
end $$;

-- ---------------------------------------------------------------------------
-- accounting integrity
-- ---------------------------------------------------------------------------
create function ledger.check_entry_approval() returns trigger
language plpgsql set search_path = '' as $$
declare a agents.approvals%rowtype;
begin
  select * into a from agents.approvals where id = new.approval_id;
  if not found or a.kind <> 'ledger_posting' or a.decision <> 'approved'
     or a.subject_ref <> new.id::text
     or (a.expires_at is not null and a.expires_at <= now())
     or exists (
       select 1 from agents.approvals later
       where later.kind = a.kind and later.subject_ref = a.subject_ref and later.seq > a.seq
     ) then
    raise exception 'Journal entry requires a current human ledger posting approval' using errcode = '42501';
  end if;
  if exists (
    select 1 from core.periods p
    where p.entity_id = new.entity_id and p.status = 'closed'
      and new.entry_date between p.period_start and p.period_end
  ) then
    raise exception 'Cannot post to a closed accounting period' using errcode = '55000';
  end if;
  return new;
end $$;

create function ledger.check_balanced_entry() returns trigger
language plpgsql set search_path = '' as $$
declare
  target uuid;
  total_debit numeric;
  total_credit numeric;
  line_count integer;
begin
  if tg_table_name = 'journal_entries' then
    target := new.id;
  else
    target := new.entry_id;
  end if;
  select coalesce(sum(debit), 0), coalesce(sum(credit), 0), count(*)
    into total_debit, total_credit, line_count
    from ledger.journal_lines where entry_id = target;
  if line_count < 2 or total_debit <> total_credit then
    raise exception 'Journal entry % must have at least two balanced lines', target using errcode = '23514';
  end if;
  return null;
end $$;

-- Prevent adding lines to an entry after the transaction that created it.
create function ledger.check_line_transaction() returns trigger
language plpgsql set search_path = '' as $$
begin
  if not exists (
    select 1 from audit.log a
    where a.schema_name = 'ledger' and a.table_name = 'journal_entries'
      and a.operation = 'INSERT'
      and a.new_row ->> 'id' = new.entry_id::text
      and a.transaction_id = txid_current()
  ) then
    raise exception 'Journal lines can only be added with their new entry' using errcode = '55000';
  end if;
  return new;
end $$;

create function treasury.check_payment_request() returns trigger
language plpgsql set search_path = '' as $$
declare
  b treasury.bills%rowtype;
  a agents.approvals%rowtype;
begin
  select * into b from treasury.bills where id = new.bill_id;
  if new.amount <> b.amount or new.currency <> b.currency then
    raise exception 'Payment request must match the bill amount and currency' using errcode = '23514';
  end if;
  if new.status = 'approved' then
    select * into a from agents.approvals where id = new.approval_id;
    if not found or a.kind <> 'payment' or a.decision <> 'approved'
       or a.subject_ref <> new.id::text
       or (a.expires_at is not null and a.expires_at <= now())
       or exists (
         select 1 from agents.approvals later
         where later.kind = a.kind and later.subject_ref = a.subject_ref and later.seq > a.seq
       ) then
      raise exception 'Payment request requires a current human payment approval' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;

-- Keep account currencies and entities consistent across related records.
create function core.check_account_consistency() returns trigger
language plpgsql set search_path = '' as $$
declare
  n jsonb := to_jsonb(new);
  acct core.financial_accounts%rowtype;
  expected_currency text;
begin
  if n ->> 'financial_account_id' is not null then
    select * into acct from core.financial_accounts where id = (n ->> 'financial_account_id')::uuid;
    if n ->> 'currency' is not null and n ->> 'currency' <> acct.currency then
      raise exception 'Currency does not match financial account' using errcode = '23514';
    end if;
    if n ->> 'entity_id' is not null and (n ->> 'entity_id')::uuid <> acct.entity_id then
      raise exception 'Entity does not match financial account' using errcode = '23514';
    end if;
  end if;
  if tg_table_schema = 'wealth' and tg_table_name = 'valuations' then
    if n ->> 'asset_id' is not null then
      select currency into expected_currency from wealth.assets where id = (n ->> 'asset_id')::uuid;
    else
      select currency into expected_currency from wealth.liabilities where id = (n ->> 'liability_id')::uuid;
    end if;
    if expected_currency <> n ->> 'currency' then
      raise exception 'Valuation currency does not match the valued item' using errcode = '23514';
    end if;
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------------------
-- reporting views
-- ---------------------------------------------------------------------------
create function core.convert_currency(p_amount numeric, p_from text, p_to text) returns numeric
language plpgsql stable set search_path = '' as $$
declare r numeric;
begin
  if p_amount is null then return null; end if;
  if p_from = p_to then return p_amount; end if;
  select case when f.base_currency = p_from then f.rate else 1 / f.rate end
    into r
    from core.fx_rates f
   where (f.base_currency = p_from and f.quote_currency = p_to)
      or (f.base_currency = p_to and f.quote_currency = p_from)
   order by f.rate_date desc, (f.base_currency = p_from) desc
   limit 1;
  return round(p_amount * r, 2);
end $$;

create view wealth.current_assets with (security_invoker = true) as
select
  a.id,
  a.entity_id,
  e.name as entity_name,
  a.asset_class_id,
  c.name_pt as asset_class_pt,
  c.name_en as asset_class_en,
  a.name,
  a.country,
  a.currency,
  case when a.financial_account_id is not null then cp.amount else v.amount end as amount,
  case when a.financial_account_id is not null then cp.as_of else v.valued_on end as valued_on,
  core.convert_currency(case when a.financial_account_id is not null then cp.amount else v.amount end, a.currency, 'USD') as amount_usd,
  core.convert_currency(case when a.financial_account_id is not null then cp.amount else v.amount end, a.currency, 'BRL') as amount_brl
from wealth.assets a
join core.entities e on e.id = a.entity_id
join plan.asset_classes c on c.id = a.asset_class_id
left join lateral (
  select p.amount, p.as_of from treasury.cash_positions p
  where p.financial_account_id = a.financial_account_id
  order by p.as_of desc limit 1
) cp on a.financial_account_id is not null
left join lateral (
  select x.amount, x.valued_on from wealth.valuations x
  where x.asset_id = a.id
  order by x.valued_on desc limit 1
) v on a.financial_account_id is null
where a.is_active and a.include_in_total;

create view wealth.current_liabilities with (security_invoker = true) as
select
  l.id, l.entity_id, e.name as entity_name, l.name, l.liability_type,
  l.currency, v.amount, v.valued_on,
  core.convert_currency(v.amount, l.currency, 'USD') as amount_usd,
  core.convert_currency(v.amount, l.currency, 'BRL') as amount_brl
from wealth.liabilities l
join core.entities e on e.id = l.entity_id
left join lateral (
  select x.amount, x.valued_on from wealth.valuations x
  where x.liability_id = l.id
  order by x.valued_on desc limit 1
) v on true
where l.is_active;

create view wealth.net_worth with (security_invoker = true) as
select
  e.id as entity_id,
  e.name as entity_name,
  e.country,
  coalesce(a.usd, 0) as assets_usd,
  coalesce(l.usd, 0) as liabilities_usd,
  coalesce(a.usd, 0) - coalesce(l.usd, 0) as net_worth_usd,
  coalesce(a.brl, 0) as assets_brl,
  coalesce(l.brl, 0) as liabilities_brl,
  coalesce(a.brl, 0) - coalesce(l.brl, 0) as net_worth_brl,
  coalesce(a.missing, 0) + coalesce(l.missing, 0) as missing_values
from core.entities e
left join (
  select entity_id, sum(amount_usd) as usd, sum(amount_brl) as brl,
         count(*) filter (where amount_usd is null or amount_brl is null) as missing
  from wealth.current_assets group by entity_id
) a on a.entity_id = e.id
left join (
  select entity_id, sum(amount_usd) as usd, sum(amount_brl) as brl,
         count(*) filter (where amount_usd is null or amount_brl is null) as missing
  from wealth.current_liabilities group by entity_id
) l on l.entity_id = e.id;

create view raw.open_coverage_gaps with (security_invoker = true) as
select latest.*
from (
  select distinct on (source_id, gap_key) *
  from raw.coverage_events
  order by source_id, gap_key, seq desc
) latest
where latest.status = 'open';

-- ---------------------------------------------------------------------------
-- indexes for foreign keys
-- ---------------------------------------------------------------------------
do $$
declare r record;
begin
  for r in
    select n.nspname as sch, c.relname as tbl, a.attname as col
    from pg_constraint con
    join pg_class c on c.oid = con.conrelid
    join pg_namespace n on n.oid = c.relnamespace
    join pg_attribute a on a.attrelid = c.oid and a.attnum = con.conkey[1]
    where con.contype = 'f'
      and n.nspname in ('core','raw','docs','ledger','treasury','wealth','plan','brain','agents','audit')
      and not exists (
        select 1 from pg_index i
        where i.indrelid = c.oid and i.indkey[0] = con.conkey[1]
      )
  loop
    execute format('create index if not exists %I on %I.%I (%I)',
      left(r.tbl || '_' || r.col || '_idx', 63), r.sch, r.tbl, r.col);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- attach triggers and enable RLS
-- ---------------------------------------------------------------------------
do $$
declare
  r record;
  full_name text;
  immutable text[] := array[
    'raw.sources', 'raw.source_runs', 'raw.records', 'raw.coverage_events',
    'audit.log', 'ledger.journal_entries', 'ledger.journal_lines',
    'wealth.valuations', 'brain.decisions',
    'agents.change_packages', 'agents.approvals', 'agents.incidents', 'agents.evals',
    'docs.extractions'
  ];
begin
  for r in
    select n.nspname as sch, c.relname as tbl
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where c.relkind = 'r'
      and n.nspname in ('core','raw','docs','ledger','treasury','wealth','plan','brain','agents','audit')
  loop
    full_name := r.sch || '.' || r.tbl;
    execute format('alter table %I.%I enable row level security', r.sch, r.tbl);
    execute format('revoke all on table %I.%I from public', r.sch, r.tbl);

    if full_name = any(immutable) then
      execute format('create trigger a_immutable before update or delete on %I.%I for each row execute function audit.prevent_mutation()', r.sch, r.tbl);
      execute format('create trigger a_no_truncate before truncate on %I.%I for each statement execute function audit.prevent_mutation()', r.sch, r.tbl);
    end if;

    if full_name <> 'audit.log' then
      execute format('create trigger b_privacy before insert or update on %I.%I for each row execute function core.privacy_guard()', r.sch, r.tbl);
      execute format('create trigger c_production_gate before insert or update or delete on %I.%I for each row execute function core.enforce_production_gate()', r.sch, r.tbl);
      execute format('create trigger z_audit after insert or update or delete on %I.%I for each row execute function audit.record_change()', r.sch, r.tbl);
    end if;
  end loop;
end $$;

create trigger d_entry_approval before insert on ledger.journal_entries
for each row execute function ledger.check_entry_approval();
create trigger d_line_transaction before insert on ledger.journal_lines
for each row execute function ledger.check_line_transaction();
create constraint trigger e_balanced_entry after insert on ledger.journal_entries
deferrable initially deferred for each row execute function ledger.check_balanced_entry();
create constraint trigger e_balanced_line after insert on ledger.journal_lines
deferrable initially deferred for each row execute function ledger.check_balanced_entry();
create trigger d_payment_request before insert or update on treasury.payment_requests
for each row execute function treasury.check_payment_request();

do $$
declare t text;
begin
  foreach t in array array[
    'raw.records', 'docs.documents', 'docs.categorization_drafts',
    'ledger.transactions', 'treasury.cash_positions', 'wealth.assets', 'wealth.valuations'
  ] loop
    execute format('create trigger d_account_consistency before insert or update on %s for each row execute function core.check_account_consistency()', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- least-privilege grants and RLS policies
-- ---------------------------------------------------------------------------
do $$
declare
  s text;
  r text;
  t record;
begin
  foreach s in array array['core','raw','docs','ledger','treasury','wealth','plan','brain','agents','audit'] loop
    execute format('revoke all on schema %I from public', s);
    execute format('revoke all on all functions in schema %I from public', s);
    execute format('grant usage on schema %I to fos_owner, fos_executor, fos_maestro, fos_arquiteto, fos_conector, fos_leitor, fos_auditor', s);
    foreach r in array array['anon','authenticated','service_role'] loop
      if exists (select 1 from pg_roles where rolname = r) then
        execute format('revoke all on schema %I from %I', s, r);
        execute format('revoke all on all tables in schema %I from %I', s, r);
        execute format('revoke all on all sequences in schema %I from %I', s, r);
        execute format('revoke all on all functions in schema %I from %I', s, r);
      end if;
    end loop;
  end loop;
end $$;

create temporary table fos_grants (
  role_name text not null,
  object_name text not null,
  privilege text not null
) on commit drop;

-- Broad read access for coordination, human ownership, execution and audit.
insert into fos_grants
select r.role_name, n.nspname || '.' || c.relname, 'SELECT'
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
cross join (values ('fos_owner'), ('fos_executor'), ('fos_maestro'), ('fos_auditor')) as r(role_name)
where c.relkind in ('r','v')
  and n.nspname in ('core','raw','docs','ledger','treasury','wealth','plan','brain','agents','audit');

-- Specialist read access.
insert into fos_grants
select r.role_name, n.nspname || '.' || c.relname, 'SELECT'
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
join (values
  ('fos_conector','core'), ('fos_conector','raw'),
  ('fos_leitor','core'), ('fos_leitor','raw'), ('fos_leitor','docs'), ('fos_leitor','plan'),
  ('fos_arquiteto','core'), ('fos_arquiteto','plan'), ('fos_arquiteto','brain')
) as r(role_name, sch) on r.sch = n.nspname
where c.relkind in ('r','v');

insert into fos_grants
select r.role_name, o.object_name, 'SELECT'
from (values ('fos_conector'), ('fos_leitor'), ('fos_arquiteto')) as r(role_name)
cross join (values ('agents.registry'), ('agents.tasks'), ('agents.runs'),
                   ('agents.change_packages'), ('agents.approvals'), ('agents.evals')) as o(object_name);

-- Human owner records decisions and registers packages.
insert into fos_grants values
  ('fos_owner','agents.approvals','INSERT'),
  ('fos_owner','agents.change_packages','INSERT');

-- Controlled executor writes reviewed financial data.
insert into fos_grants
select 'fos_executor', n.nspname || '.' || c.relname, p.privilege
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
cross join (values ('INSERT'), ('UPDATE')) as p(privilege)
where c.relkind = 'r'
  and (
    n.nspname in ('raw','docs','ledger','treasury','wealth','plan','brain')
    or (n.nspname = 'core' and c.relname <> 'environment')
  );

-- Maestro coordinates work and records context.
insert into fos_grants values
  ('fos_maestro','agents.tasks','INSERT'),
  ('fos_maestro','agents.tasks','UPDATE'),
  ('fos_maestro','agents.runs','INSERT'),
  ('fos_maestro','agents.runs','UPDATE'),
  ('fos_maestro','agents.change_packages','INSERT'),
  ('fos_maestro','brain.memories','INSERT'),
  ('fos_maestro','brain.decisions','INSERT'),
  ('fos_maestro','brain.lessons','INSERT'),
  ('fos_maestro','treasury.payment_requests','INSERT');

-- Architect proposes migration packages and maintains playbooks.
insert into fos_grants values
  ('fos_arquiteto','agents.change_packages','INSERT'),
  ('fos_arquiteto','brain.playbooks','INSERT');

-- Connector lands source data.
insert into fos_grants
select 'fos_conector', 'raw.' || x, 'INSERT'
from unnest(array['sources','source_runs','records','coverage_events']) as x;

-- Reader produces documents and drafts only.
insert into fos_grants values
  ('fos_leitor','docs.documents','INSERT'),
  ('fos_leitor','docs.documents','UPDATE'),
  ('fos_leitor','docs.extractions','INSERT'),
  ('fos_leitor','docs.statement_lines','INSERT'),
  ('fos_leitor','docs.categorization_drafts','INSERT'),
  ('fos_leitor','docs.categorization_drafts','UPDATE');

-- Independent auditor records findings only.
insert into fos_grants values
  ('fos_auditor','agents.incidents','INSERT'),
  ('fos_auditor','agents.evals','INSERT');

-- Do not grant updates on append-only tables.
delete from fos_grants g
where g.privilege = 'UPDATE'
  and exists (
    select 1 from pg_trigger tr
    where tr.tgrelid = g.object_name::regclass and tr.tgname = 'a_immutable'
  );

do $$
declare
  g record;
  v_kind "char";
begin
  for g in select distinct * from fos_grants loop
    execute format('grant %s on table %s to %I', g.privilege, g.object_name, g.role_name);
    select relkind into v_kind from pg_class where oid = g.object_name::regclass;
    if v_kind = 'r' then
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

-- Restrict Maestro to creating pending payment requests.
drop policy fos_maestro_insert on treasury.payment_requests;
create policy fos_maestro_insert on treasury.payment_requests
for insert to fos_maestro
with check (status = 'pending' and approval_id is null);

grant execute on function core.current_actor() to fos_owner, fos_executor, fos_maestro, fos_arquiteto, fos_conector, fos_leitor, fos_auditor;
grant execute on function core.assert_no_sensitive_data(jsonb) to fos_owner, fos_executor, fos_maestro, fos_arquiteto, fos_conector, fos_leitor, fos_auditor;
grant execute on function core.convert_currency(numeric, text, text) to fos_owner, fos_executor, fos_maestro, fos_arquiteto, fos_conector, fos_leitor, fos_auditor;
grant execute on function agents.package_is_authorized(uuid) to fos_owner, fos_executor, fos_maestro, fos_arquiteto, fos_conector, fos_leitor, fos_auditor;

-- Identity columns used by inserts need sequence privileges in some cases.
-- GENERATED ALWAYS identity columns do not require separate sequence grants.

commit;
