-- Finance OS template: deterministic SQL audit guardrails.
-- Requires migrations 001 and 002. Contains no real data.
--
-- The database enforces double-entry balance and financial invariants
-- before any LLM review. A failing blocking invariant halts the
-- deployment package before the Financial Auditor LLM reviews it.

begin;

create schema ops;
comment on schema ops is 'Deterministic operational checks that run before any LLM review.';

-- ---------------------------------------------------------------------------
-- journal line currency
-- ---------------------------------------------------------------------------
alter table ledger.journal_lines
  add column if not exists currency core.currency_code;

alter table ledger.journal_lines disable trigger a_immutable;
update ledger.journal_lines as line
   set currency = entry.currency
  from ledger.journal_entries as entry
 where entry.id = line.entry_id
   and line.currency is null;
alter table ledger.journal_lines enable trigger a_immutable;

alter table ledger.journal_lines
  alter column currency set not null;

comment on column ledger.journal_lines.currency is
  'Currency of this journal line. Must match the parent journal entry.';

create function ledger.set_line_currency() returns trigger
language plpgsql set search_path = '' as $$
declare
  entry_currency core.currency_code;
begin
  select e.currency into entry_currency
    from ledger.journal_entries e
   where e.id = new.entry_id;
  if entry_currency is null then
    raise exception 'Journal line requires an existing journal entry' using errcode = '23503';
  end if;
  if new.currency is null then
    new.currency := entry_currency;
  elsif new.currency <> entry_currency then
    raise exception 'Journal line currency must match the journal entry currency' using errcode = '23514';
  end if;
  return new;
end $$;

create trigger d_line_currency before insert on ledger.journal_lines
for each row execute function ledger.set_line_currency();

-- Strengthen the existing deferred balance check so SUM(debit) = SUM(credit)
-- per journal entry and currency at commit time.
create or replace function ledger.check_balanced_entry() returns trigger
language plpgsql set search_path = '' as $$
declare
  target uuid;
  entry_currency text;
  total_debit numeric;
  total_credit numeric;
  line_count integer;
  mismatch integer;
  unbalanced_currencies integer;
begin
  if tg_table_name = 'journal_entries' then
    target := new.id;
  else
    target := new.entry_id;
  end if;

  select e.currency into entry_currency
    from ledger.journal_entries e
   where e.id = target;

  select coalesce(sum(debit), 0), coalesce(sum(credit), 0), count(*)
    into total_debit, total_credit, line_count
    from ledger.journal_lines
   where entry_id = target;

  if line_count < 2 or total_debit <> total_credit then
    raise exception 'Journal entry % must have at least two balanced lines', target
      using errcode = '23514';
  end if;

  select count(*) into mismatch
    from ledger.journal_lines
   where entry_id = target
     and currency is distinct from entry_currency;
  if mismatch > 0 then
    raise exception 'Journal entry % has lines whose currency does not match the entry currency', target
      using errcode = '23514';
  end if;

  select count(*) into unbalanced_currencies
    from (
      select currency
        from ledger.journal_lines
       where entry_id = target
       group by currency
      having coalesce(sum(debit), 0) <> coalesce(sum(credit), 0)
    ) unbalanced;
  if unbalanced_currencies > 0 then
    raise exception 'Journal entry % is unbalanced for one or more currencies', target
      using errcode = '23514';
  end if;

  return null;
end $$;

comment on function ledger.check_balanced_entry() is
  'Deferred constraint: each journal entry must balance SUM(debit) = SUM(credit) per currency on commit.';

-- ---------------------------------------------------------------------------
-- jurisdiction on liabilities and explicit double-count markers
-- ---------------------------------------------------------------------------
alter table wealth.liabilities
  add column if not exists country text;

update wealth.liabilities as liability
   set country = entity.country
  from core.entities as entity
 where entity.id = liability.entity_id
   and liability.country is null;

alter table wealth.liabilities
  alter column country set not null;

alter table wealth.liabilities
  drop constraint if exists liabilities_country_check;
alter table wealth.liabilities
  add constraint liabilities_country_check check (country in ('US', 'BR'));

comment on column wealth.liabilities.country is
  'Jurisdiction of the liability. Required for every active liability.';

alter table wealth.assets
  add column if not exists represents_entity_id uuid references core.entities(id);
alter table wealth.assets
  add column if not exists intercompany_counterparty_id uuid references core.entities(id);
alter table wealth.liabilities
  add column if not exists intercompany_counterparty_id uuid references core.entities(id);

comment on column wealth.assets.represents_entity_id is
  'When set, this asset is a stake in the named entity. Do not also include that entity item by item.';
comment on column wealth.assets.intercompany_counterparty_id is
  'When set, this asset is an intercompany claim against the named entity.';
comment on column wealth.liabilities.intercompany_counterparty_id is
  'When set, this liability is an intercompany obligation to the named entity.';

create function wealth.set_liability_country() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.country is null then
    select e.country into new.country
      from core.entities e
     where e.id = new.entity_id;
  end if;
  return new;
end $$;

create trigger d_liability_country before insert or update on wealth.liabilities
for each row execute function wealth.set_liability_country();

create index if not exists assets_represents_entity_id_idx
  on wealth.assets (represents_entity_id);
create index if not exists assets_intercompany_counterparty_id_idx
  on wealth.assets (intercompany_counterparty_id);
create index if not exists liabilities_intercompany_counterparty_id_idx
  on wealth.liabilities (intercompany_counterparty_id);

-- ---------------------------------------------------------------------------
-- deterministic financial invariants
-- ---------------------------------------------------------------------------
create function ops.run_financial_invariants()
returns table (
  check_name text,
  passed boolean,
  severity text,
  details text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  unbalanced_count integer;
  missing_jurisdiction_count integer;
  identity_fail_count integer;
  missing_amount_count integer;
  double_count integer;
  invalid_fx_count integer;
  unconvertible_count integer;
  usd_identity_ok boolean;
  brl_identity_ok boolean;
begin
  -- 1. Double-entry balance: zero unbalanced journal entries per currency.
  select count(*) into unbalanced_count
    from (
      select e.id, e.currency
        from ledger.journal_entries e
        left join ledger.journal_lines l on l.entry_id = e.id
       group by e.id, e.currency
      having count(l.id) < 2
          or coalesce(sum(l.debit), 0) <> coalesce(sum(l.credit), 0)
          or count(*) filter (where l.currency is distinct from e.currency) > 0
    ) unbalanced_entries;

  check_name := 'double_entry_balance';
  passed := unbalanced_count = 0;
  severity := 'blocking';
  details := case
    when passed then 'Every journal entry balances SUM(debit) = SUM(credit) per currency.'
    else format('%s journal entry currency group(s) are unbalanced or incomplete.', unbalanced_count)
  end;
  return next;

  -- 2. Active assets and liabilities must have country/jurisdiction and currency.
  select
    (select count(*) from wealth.assets a
      where a.is_active
        and (a.country is null or btrim(a.country) = '' or a.currency is null))
    +
    (select count(*) from wealth.liabilities l
      where l.is_active
        and (l.country is null or btrim(l.country) = '' or l.currency is null))
    into missing_jurisdiction_count;

  check_name := 'jurisdiction_and_currency';
  passed := missing_jurisdiction_count = 0;
  severity := 'blocking';
  details := case
    when passed then 'Every active asset and liability has a country or jurisdiction and a currency.'
    else format('%s active asset or liability row(s) are missing country, jurisdiction, or currency.', missing_jurisdiction_count)
  end;
  return next;

  -- 3. Net worth identity: total_assets - total_liabilities = net_worth per currency.
  select count(*) into missing_amount_count
    from (
      select 1 from wealth.current_assets where amount is null or amount_usd is null or amount_brl is null
      union all
      select 1 from wealth.current_liabilities where amount is null or amount_usd is null or amount_brl is null
    ) missing_amounts;

  select count(*) into identity_fail_count
    from wealth.net_worth n
   where n.assets_usd - n.liabilities_usd <> n.net_worth_usd
      or n.assets_brl - n.liabilities_brl <> n.net_worth_brl;

  select
    (select coalesce(sum(amount_usd), 0) from wealth.current_assets)
    - (select coalesce(sum(amount_usd), 0) from wealth.current_liabilities)
    = (select coalesce(sum(net_worth_usd), 0) from wealth.net_worth)
    into usd_identity_ok;

  select
    (select coalesce(sum(amount_brl), 0) from wealth.current_assets)
    - (select coalesce(sum(amount_brl), 0) from wealth.current_liabilities)
    = (select coalesce(sum(net_worth_brl), 0) from wealth.net_worth)
    into brl_identity_ok;

  check_name := 'net_worth_identity';
  passed := missing_amount_count = 0
        and identity_fail_count = 0
        and usd_identity_ok
        and brl_identity_ok;
  severity := 'blocking';
  details := case
    when passed then 'Net worth equals total assets minus total liabilities for each entity and for USD and BRL.'
    else format(
      'Net worth identity failed: %s missing amount(s), %s entity row(s) out of balance, USD identity %s, BRL identity %s.',
      missing_amount_count,
      identity_fail_count,
      case when usd_identity_ok then 'holds' else 'fails' end,
      case when brl_identity_ok then 'holds' else 'fails' end
    )
  end;
  return next;

  -- 4. Zero double counting of holdings, subsidiaries, or intercompany loans.
  select count(*) into double_count
    from (
      -- A counted stake in an entity whose own assets or liabilities are also counted.
      select a.id
        from wealth.assets a
       where a.is_active
         and a.include_in_total
         and a.represents_entity_id is not null
         and (
           exists (
             select 1 from wealth.assets owned
              where owned.entity_id = a.represents_entity_id
                and owned.is_active
                and owned.include_in_total
           )
           or exists (
             select 1 from wealth.liabilities owned
              where owned.entity_id = a.represents_entity_id
                and owned.is_active
           )
         )
      union
      -- Intercompany claim and obligation both counted in consolidated totals.
      select a.id
        from wealth.assets a
        join wealth.liabilities l
          on l.entity_id = a.intercompany_counterparty_id
         and l.intercompany_counterparty_id = a.entity_id
         and l.is_active
         and l.currency = a.currency
       where a.is_active
         and a.include_in_total
         and a.intercompany_counterparty_id is not null
    ) duplicated;

  check_name := 'zero_double_counting';
  passed := double_count = 0;
  severity := 'blocking';
  details := case
    when passed then 'No holding, subsidiary stake, or intercompany loan is counted twice.'
    else format('%s double-counted holding, subsidiary, or intercompany pair(s) were found.', double_count)
  end;
  return next;

  -- 5. FX rates used for multi-currency conversion must be present, positive, and usable.
  select count(*) into invalid_fx_count
    from core.fx_rates f
   where f.rate is null
      or f.rate <= 0
      or f.base_currency is null
      or f.quote_currency is null
      or f.base_currency = f.quote_currency;

  select count(*) into unconvertible_count
    from (
      select distinct a.currency
        from wealth.current_assets a
       where a.amount is not null
         and (
           core.convert_currency(a.amount, a.currency, 'USD') is null
           or core.convert_currency(a.amount, a.currency, 'BRL') is null
         )
      union
      select distinct l.currency
        from wealth.current_liabilities l
       where l.amount is not null
         and (
           core.convert_currency(l.amount, l.currency, 'USD') is null
           or core.convert_currency(l.amount, l.currency, 'BRL') is null
         )
    ) missing_rates;

  check_name := 'valid_fx_rates';
  passed := invalid_fx_count = 0 and unconvertible_count = 0;
  severity := 'blocking';
  details := case
    when passed then 'Every stored FX rate is positive and every reported currency converts to USD and BRL.'
    else format('%s invalid FX rate row(s) and %s currency conversion gap(s) were found.', invalid_fx_count, unconvertible_count)
  end;
  return next;
end $$;

comment on function ops.run_financial_invariants() is
  'Deterministic SQL checks that run before the Financial Auditor LLM and inside dry-runs. Any failing blocking invariant halts the deployment package before the LLM Auditor reviews it.';

create function ops.blocking_invariants_passed() returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(bool_and(passed), false)
    from ops.run_financial_invariants()
   where severity = 'blocking';
$$;

comment on function ops.blocking_invariants_passed() is
  'Returns true only when every blocking financial invariant passes.';

create function ops.assert_blocking_invariants() returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  failed text;
begin
  select string_agg(check_name, ', ' order by check_name)
    into failed
    from ops.run_financial_invariants()
   where severity = 'blocking'
     and not passed;
  if failed is not null then
    raise exception 'Blocking financial invariants failed: %. Halt the deployment package before LLM review.', failed
      using errcode = '23514';
  end if;
end $$;

comment on function ops.assert_blocking_invariants() is
  'Raises if any blocking invariant fails. Call this during dry-run before Financial Auditor LLM review.';

-- ---------------------------------------------------------------------------
-- privileges
-- ---------------------------------------------------------------------------
revoke all on schema ops from public;
grant usage on schema ops to fos_owner, fos_executor, fos_maestro, fos_architect, fos_auditor;

revoke all on function ledger.set_line_currency() from public;
revoke all on function wealth.set_liability_country() from public;
revoke all on function ops.run_financial_invariants() from public;
revoke all on function ops.blocking_invariants_passed() from public;
revoke all on function ops.assert_blocking_invariants() from public;

grant execute on function ops.run_financial_invariants()
  to fos_owner, fos_executor, fos_maestro, fos_architect, fos_auditor;
grant execute on function ops.blocking_invariants_passed()
  to fos_owner, fos_executor, fos_maestro, fos_architect, fos_auditor;
grant execute on function ops.assert_blocking_invariants()
  to fos_owner, fos_executor, fos_maestro, fos_architect, fos_auditor;

do $$
declare r text;
begin
  foreach r in array array['anon', 'authenticated', 'service_role'] loop
    if exists (select 1 from pg_roles where rolname = r) then
      execute format('revoke all on schema ops from %I', r);
      execute format('revoke all on all functions in schema ops from %I', r);
    end if;
  end loop;
end $$;

commit;
