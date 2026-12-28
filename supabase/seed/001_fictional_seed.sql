-- Finance OS template: fictional demonstration data.
-- Horizon Family Office and all entities, accounts and amounts below are invented.
-- Load only into a local or staging database.

begin;

do $$
begin
  if (select name from core.environment where singleton) is distinct from 'local'
     and (select name from core.environment where singleton) is distinct from 'staging' then
    raise exception 'Demo seed can only be loaded into local or staging environments';
  end if;
end $$;

insert into core.entities (id, name, entity_kind, country, region, functional_currency) values
  ('00000000-0000-4000-0001-000000000001', 'Personal', 'personal', 'US', null, 'USD'),
  ('00000000-0000-4000-0001-000000000002', 'Horizon Family Trust WY', 'trust', 'US', 'WY', 'USD'),
  ('00000000-0000-4000-0001-000000000003', 'Alpha Holdings LLC DE', 'holding', 'US', 'DE', 'USD'),
  ('00000000-0000-4000-0001-000000000004', 'Beta Real Estate LLC FL', 'company', 'US', 'FL', 'USD'),
  ('00000000-0000-4000-0001-000000000005', 'Gamma Services LLC BR', 'company', 'BR', null, 'BRL');

insert into core.ownership (id, owner_entity_id, owned_entity_id, ownership_pct, effective_from) values
  ('00000000-0000-4000-0004-000000000001', '00000000-0000-4000-0001-000000000001', '00000000-0000-4000-0001-000000000002', 100, '2025-01-01'),
  ('00000000-0000-4000-0004-000000000002', '00000000-0000-4000-0001-000000000002', '00000000-0000-4000-0001-000000000003', 100, '2025-01-01'),
  ('00000000-0000-4000-0004-000000000003', '00000000-0000-4000-0001-000000000003', '00000000-0000-4000-0001-000000000004', 100, '2025-01-01'),
  ('00000000-0000-4000-0004-000000000004', '00000000-0000-4000-0001-000000000003', '00000000-0000-4000-0001-000000000005', 100, '2025-01-01');

insert into core.fx_rates (rate_date, base_currency, quote_currency, rate, source) values
  ('2026-01-31', 'USD', 'BRL', 5, 'Fictional demo rate');

insert into core.financial_accounts (id, entity_id, alias, institution_name, account_type, currency) values
  ('00000000-0000-4000-0002-000000000001', '00000000-0000-4000-0001-000000000001', 'personal-checking-usd', 'Demo Bank North', 'checking', 'USD'),
  ('00000000-0000-4000-0002-000000000002', '00000000-0000-4000-0001-000000000002', 'trust-savings-usd', 'Demo Bank North', 'savings', 'USD'),
  ('00000000-0000-4000-0002-000000000003', '00000000-0000-4000-0001-000000000003', 'alpha-checking-usd', 'Demo Bank North', 'checking', 'USD'),
  ('00000000-0000-4000-0002-000000000004', '00000000-0000-4000-0001-000000000004', 'beta-checking-usd', 'Demo Bank South', 'checking', 'USD'),
  ('00000000-0000-4000-0002-000000000005', '00000000-0000-4000-0001-000000000005', 'gamma-checking-brl', 'Example Bank', 'checking', 'BRL'),
  ('00000000-0000-4000-0002-000000000006', '00000000-0000-4000-0001-000000000001', 'personal-checking-brl', 'Example Bank', 'checking', 'BRL');

insert into plan.asset_classes (id, code, name, liquidity) values
  (1, 'cash', 'Cash and equivalents', 'immediate'),
  (2, 'fixed_income', 'Fixed income', 'high'),
  (3, 'private_credit', 'Private credit', 'low'),
  (4, 'listed_equity', 'Listed stocks and ETFs', 'high'),
  (5, 'liquid_funds', 'Liquid funds', 'high'),
  (6, 'private_equity', 'Private equity and venture capital', 'low'),
  (7, 'operating_companies', 'Privately owned businesses', 'low'),
  (8, 'real_estate', 'Completed real estate', 'low'),
  (9, 'real_estate_construction', 'Real estate under construction', 'low'),
  (10, 'vehicles', 'Vehicles', 'medium'),
  (11, 'personal_property', 'Other personal property', 'medium'),
  (12, 'insurance_retirement', 'Insurance and retirement', 'medium'),
  (13, 'crypto', 'Crypto assets', 'high'),
  (14, 'other', 'Other', 'medium');

insert into core.chart_of_accounts (id, code, name, account_type) values
  ('00000000-0000-4000-0005-000000000001', '1000', 'Cash', 'asset'),
  ('00000000-0000-4000-0005-000000000002', '2000', 'Liabilities', 'liability'),
  ('00000000-0000-4000-0005-000000000003', '3000', 'Opening equity', 'equity'),
  ('00000000-0000-4000-0005-000000000004', '4000', 'Revenue', 'revenue'),
  ('00000000-0000-4000-0005-000000000005', '5000', 'Operating expenses', 'expense');

insert into plan.categories (id, code, name, chart_account_id) values
  ('00000000-0000-4000-0006-000000000001', 'rental_income', 'Rental income', '00000000-0000-4000-0005-000000000004'),
  ('00000000-0000-4000-0006-000000000002', 'service_revenue', 'Service revenue', '00000000-0000-4000-0005-000000000004'),
  ('00000000-0000-4000-0006-000000000003', 'operating_expense', 'Operating expenses', '00000000-0000-4000-0005-000000000005');

insert into core.periods (id, entity_id, period_start, period_end, status) values
  ('00000000-0000-4000-0007-000000000001', '00000000-0000-4000-0001-000000000001', '2026-01-01', '2026-01-31', 'open'),
  ('00000000-0000-4000-0007-000000000002', '00000000-0000-4000-0001-000000000002', '2026-01-01', '2026-01-31', 'open'),
  ('00000000-0000-4000-0007-000000000003', '00000000-0000-4000-0001-000000000003', '2026-01-01', '2026-01-31', 'open'),
  ('00000000-0000-4000-0007-000000000004', '00000000-0000-4000-0001-000000000004', '2026-01-01', '2026-01-31', 'open'),
  ('00000000-0000-4000-0007-000000000005', '00000000-0000-4000-0001-000000000005', '2026-01-01', '2026-01-31', 'open');

insert into agents.registry (id, slug, display_name, responsibility, reports_to, db_role) values
  ('00000000-0000-4000-0003-000000000001', 'maestro', 'Maestro / Chief of Staff', 'Coordinates work and prepares decisions for the founder', 'founder', 'fos_maestro'),
  ('00000000-0000-4000-0003-000000000002', 'database-architect', 'Database Architect', 'Designs schemas and prepares migration packages', 'maestro', 'fos_architect'),
  ('00000000-0000-4000-0003-000000000003', 'data-connector', 'Data Connector', 'Collects source data and tracks coverage', 'maestro', 'fos_connector'),
  ('00000000-0000-4000-0003-000000000004', 'document-reader', 'Document Reader', 'Extracts documents and drafts categorizations', 'maestro', 'fos_reader'),
  ('00000000-0000-4000-0003-000000000005', 'financial-auditor', 'Financial Auditor', 'Independently verifies data and governance', 'founder', 'fos_auditor'),
  ('00000000-0000-4000-0003-000000000006', 'access-guardian', 'Access Guardian', 'Maintains the access inventory and least-privilege requests', 'maestro', 'fos_guardian'),
  ('00000000-0000-4000-0003-000000000007', 'production-executor', 'Production Executor', 'Applies only audited and human-approved packages to production', 'maestro', 'fos_executor'),
  ('00000000-0000-4000-0003-000000000008', 'dashboard-designer', 'Dashboard Designer', 'Designs dashboard screens and reviews usability', 'maestro', 'fos_designer'),
  ('00000000-0000-4000-0003-000000000009', 'personal-finance-assistant', 'Personal Finance Assistant', 'Tracks personal bills, subscriptions, taxes and financial alerts', 'maestro', 'fos_personal');

insert into raw.sources (id, code, entity_id, source_type, description) values
  ('00000000-0000-4000-0008-000000000001', 'demo-beta-bank', '00000000-0000-4000-0001-000000000004', 'bank_api', 'Fictional bank feed'),
  ('00000000-0000-4000-0008-000000000002', 'demo-gamma-bank', '00000000-0000-4000-0001-000000000005', 'file', 'Fictional statement import');

insert into raw.source_runs (id, source_id, idempotency_key, started_at, finished_at, status, records_count) values
  ('00000000-0000-4000-0009-000000000001', '00000000-0000-4000-0008-000000000001', 'demo-beta-2026-01', '2026-01-31T12:00:00Z', '2026-01-31T12:01:00Z', 'succeeded', 2),
  ('00000000-0000-4000-0009-000000000002', '00000000-0000-4000-0008-000000000002', 'demo-gamma-2026-01', '2026-01-31T12:00:00Z', '2026-01-31T12:01:00Z', 'partial', 1);

insert into raw.records (id, source_id, source_run_id, financial_account_id, record_type, natural_key, record_date, amount, currency, payload) values
  ('00000000-0000-4000-0010-000000000001', '00000000-0000-4000-0008-000000000001', '00000000-0000-4000-0009-000000000001', '00000000-0000-4000-0002-000000000004', 'bank_transaction', 'beta-txn-001', '2026-01-10', 4000, 'USD', '{"description":"Fictional rent received"}'::jsonb),
  ('00000000-0000-4000-0010-000000000002', '00000000-0000-4000-0008-000000000001', '00000000-0000-4000-0009-000000000001', '00000000-0000-4000-0002-000000000004', 'bank_transaction', 'beta-txn-002', '2026-01-15', -600, 'USD', '{"description":"Fictional maintenance expense"}'::jsonb),
  ('00000000-0000-4000-0010-000000000003', '00000000-0000-4000-0008-000000000002', '00000000-0000-4000-0009-000000000002', '00000000-0000-4000-0002-000000000005', 'bank_transaction', 'gamma-txn-001', '2026-01-20', 15000, 'BRL', '{"description":"Fictional service revenue"}'::jsonb);

insert into raw.coverage_events (id, source_id, financial_account_id, gap_key, gap_from, gap_to, status, reason, source_run_id) values
  ('00000000-0000-4000-0011-000000000001', '00000000-0000-4000-0008-000000000002', '00000000-0000-4000-0002-000000000005', 'gamma-2026-01-29', '2026-01-29', '2026-01-31', 'open', 'Fictional import is missing the last days of the month', '00000000-0000-4000-0009-000000000002');

insert into docs.documents (id, entity_id, financial_account_id, doc_type, title, storage_path, content_sha256, period_start, period_end, status) values
  ('00000000-0000-4000-0012-000000000001', '00000000-0000-4000-0001-000000000004', '00000000-0000-4000-0002-000000000004', 'statement', 'Fictional January statement', 'demo/beta/2026-01-statement.txt', encode(sha256(convert_to('fictional beta statement 2026-01', 'UTF8')), 'hex'), '2026-01-01', '2026-01-31', 'reviewed'),
  ('00000000-0000-4000-0012-000000000002', '00000000-0000-4000-0001-000000000005', '00000000-0000-4000-0002-000000000005', 'statement', 'Fictional January statement', 'demo/gamma/2026-01-statement.txt', encode(sha256(convert_to('fictional gamma statement 2026-01', 'UTF8')), 'hex'), '2026-01-01', '2026-01-31', 'extracted');

insert into docs.extractions (id, document_id, extractor, extraction_version, method, fields, confidence, balance_check_ok) values
  ('00000000-0000-4000-0013-000000000001', '00000000-0000-4000-0012-000000000001', 'document-reader', 1, 'structured', '{"line_count":2}'::jsonb, 0.99, true),
  ('00000000-0000-4000-0013-000000000002', '00000000-0000-4000-0012-000000000002', 'document-reader', 1, 'ocr', '{"line_count":1}'::jsonb, 0.92, null);

insert into docs.statement_lines (id, document_id, extraction_id, line_number, txn_date, description, amount, currency, raw_record_id) values
  ('00000000-0000-4000-0014-000000000001', '00000000-0000-4000-0012-000000000001', '00000000-0000-4000-0013-000000000001', 1, '2026-01-10', 'Fictional rent received', 4000, 'USD', '00000000-0000-4000-0010-000000000001'),
  ('00000000-0000-4000-0014-000000000002', '00000000-0000-4000-0012-000000000001', '00000000-0000-4000-0013-000000000001', 2, '2026-01-15', 'Fictional maintenance expense', -600, 'USD', '00000000-0000-4000-0010-000000000002'),
  ('00000000-0000-4000-0014-000000000003', '00000000-0000-4000-0012-000000000002', '00000000-0000-4000-0013-000000000002', 1, '2026-01-20', 'Fictional service revenue', 15000, 'BRL', '00000000-0000-4000-0010-000000000003');

insert into docs.categorization_drafts (id, entity_id, raw_record_id, statement_line_id, category_id, amount, currency, confidence, justification, status, idempotency_key) values
  ('00000000-0000-4000-0015-000000000001', '00000000-0000-4000-0001-000000000004', '00000000-0000-4000-0010-000000000001', '00000000-0000-4000-0014-000000000001', '00000000-0000-4000-0006-000000000001', 4000, 'USD', 0.98, 'Matches fictional rental agreement', 'submitted', 'draft-001'),
  ('00000000-0000-4000-0015-000000000002', '00000000-0000-4000-0001-000000000004', '00000000-0000-4000-0010-000000000002', '00000000-0000-4000-0014-000000000002', '00000000-0000-4000-0006-000000000003', -600, 'USD', 0.95, 'Matches fictional maintenance invoice', 'submitted', 'draft-002'),
  ('00000000-0000-4000-0015-000000000003', '00000000-0000-4000-0001-000000000005', '00000000-0000-4000-0010-000000000003', '00000000-0000-4000-0014-000000000003', '00000000-0000-4000-0006-000000000002', 15000, 'BRL', 0.92, 'Matches fictional service invoice', 'submitted', 'draft-003');

insert into agents.approvals (id, kind, subject_ref, subject_sha256, decision, approver_label, reason) values
  ('00000000-0000-4000-0016-000000000001', 'ledger_posting', '00000000-0000-4000-0018-000000000001', encode(sha256(convert_to('fictional journal entry 1', 'UTF8')), 'hex'), 'approved', 'Demo founder', 'Fictional approval for demonstration only'),
  ('00000000-0000-4000-0016-000000000002', 'ledger_posting', '00000000-0000-4000-0018-000000000002', encode(sha256(convert_to('fictional journal entry 2', 'UTF8')), 'hex'), 'approved', 'Demo founder', 'Fictional approval for demonstration only'),
  ('00000000-0000-4000-0016-000000000003', 'ledger_posting', '00000000-0000-4000-0018-000000000003', encode(sha256(convert_to('fictional journal entry 3', 'UTF8')), 'hex'), 'approved', 'Demo founder', 'Fictional approval for demonstration only');

insert into ledger.transactions (id, entity_id, financial_account_id, raw_record_id, document_id, draft_id, txn_date, description, amount, currency, category_id) values
  ('00000000-0000-4000-0017-000000000001', '00000000-0000-4000-0001-000000000004', '00000000-0000-4000-0002-000000000004', '00000000-0000-4000-0010-000000000001', '00000000-0000-4000-0012-000000000001', '00000000-0000-4000-0015-000000000001', '2026-01-10', 'Fictional rent received', 4000, 'USD', '00000000-0000-4000-0006-000000000001'),
  ('00000000-0000-4000-0017-000000000002', '00000000-0000-4000-0001-000000000004', '00000000-0000-4000-0002-000000000004', '00000000-0000-4000-0010-000000000002', '00000000-0000-4000-0012-000000000001', '00000000-0000-4000-0015-000000000002', '2026-01-15', 'Fictional maintenance expense', -600, 'USD', '00000000-0000-4000-0006-000000000003'),
  ('00000000-0000-4000-0017-000000000003', '00000000-0000-4000-0001-000000000005', '00000000-0000-4000-0002-000000000005', '00000000-0000-4000-0010-000000000003', '00000000-0000-4000-0012-000000000002', '00000000-0000-4000-0015-000000000003', '2026-01-20', 'Fictional service revenue', 15000, 'BRL', '00000000-0000-4000-0006-000000000002');

-- Balanced double-entry rows. Each entry has SUM(debit) = SUM(credit) in one currency.
insert into ledger.journal_entries (id, entity_id, entry_date, memo, currency, transaction_id, approval_id) values
  ('00000000-0000-4000-0018-000000000001', '00000000-0000-4000-0001-000000000004', '2026-01-10', 'Fictional rent received', 'USD', '00000000-0000-4000-0017-000000000001', '00000000-0000-4000-0016-000000000001'),
  ('00000000-0000-4000-0018-000000000002', '00000000-0000-4000-0001-000000000004', '2026-01-15', 'Fictional maintenance expense', 'USD', '00000000-0000-4000-0017-000000000002', '00000000-0000-4000-0016-000000000002'),
  ('00000000-0000-4000-0018-000000000003', '00000000-0000-4000-0001-000000000005', '2026-01-20', 'Fictional service revenue', 'BRL', '00000000-0000-4000-0017-000000000003', '00000000-0000-4000-0016-000000000003');

insert into ledger.journal_lines (id, entry_id, chart_account_id, debit, credit, currency) values
  ('00000000-0000-4000-0019-000000000001', '00000000-0000-4000-0018-000000000001', '00000000-0000-4000-0005-000000000001', 4000, 0, 'USD'),
  ('00000000-0000-4000-0019-000000000002', '00000000-0000-4000-0018-000000000001', '00000000-0000-4000-0005-000000000004', 0, 4000, 'USD'),
  ('00000000-0000-4000-0019-000000000003', '00000000-0000-4000-0018-000000000002', '00000000-0000-4000-0005-000000000005', 600, 0, 'USD'),
  ('00000000-0000-4000-0019-000000000004', '00000000-0000-4000-0018-000000000002', '00000000-0000-4000-0005-000000000001', 0, 600, 'USD'),
  ('00000000-0000-4000-0019-000000000005', '00000000-0000-4000-0018-000000000003', '00000000-0000-4000-0005-000000000001', 15000, 0, 'BRL'),
  ('00000000-0000-4000-0019-000000000006', '00000000-0000-4000-0018-000000000003', '00000000-0000-4000-0005-000000000004', 0, 15000, 'BRL');

insert into treasury.cash_positions (id, financial_account_id, as_of, amount, available_amount, currency) values
  ('00000000-0000-4000-0020-000000000001', '00000000-0000-4000-0002-000000000001', '2026-01-31', 20000, 20000, 'USD'),
  ('00000000-0000-4000-0020-000000000002', '00000000-0000-4000-0002-000000000002', '2026-01-31', 50000, 50000, 'USD'),
  ('00000000-0000-4000-0020-000000000003', '00000000-0000-4000-0002-000000000003', '2026-01-31', 80000, 80000, 'USD'),
  ('00000000-0000-4000-0020-000000000004', '00000000-0000-4000-0002-000000000004', '2026-01-31', 30000, 30000, 'USD'),
  ('00000000-0000-4000-0020-000000000005', '00000000-0000-4000-0002-000000000005', '2026-01-31', 100000, 100000, 'BRL'),
  ('00000000-0000-4000-0020-000000000006', '00000000-0000-4000-0002-000000000006', '2026-01-31', 25000, 25000, 'BRL');

insert into wealth.assets (id, entity_id, asset_class_id, name, country, currency, financial_account_id, acquired_on) values
  ('00000000-0000-4000-0021-000000000001', '00000000-0000-4000-0001-000000000001', 1, 'Personal cash USD', 'US', 'USD', '00000000-0000-4000-0002-000000000001', '2025-01-01'),
  ('00000000-0000-4000-0021-000000000002', '00000000-0000-4000-0001-000000000002', 1, 'Trust reserve USD', 'US', 'USD', '00000000-0000-4000-0002-000000000002', '2025-01-01'),
  ('00000000-0000-4000-0021-000000000003', '00000000-0000-4000-0001-000000000003', 1, 'Alpha cash USD', 'US', 'USD', '00000000-0000-4000-0002-000000000003', '2025-01-01'),
  ('00000000-0000-4000-0021-000000000004', '00000000-0000-4000-0001-000000000004', 1, 'Beta cash USD', 'US', 'USD', '00000000-0000-4000-0002-000000000004', '2025-01-01'),
  ('00000000-0000-4000-0021-000000000005', '00000000-0000-4000-0001-000000000005', 1, 'Gamma cash BRL', 'BR', 'BRL', '00000000-0000-4000-0002-000000000005', '2025-01-01'),
  ('00000000-0000-4000-0021-000000000006', '00000000-0000-4000-0001-000000000001', 1, 'Personal cash BRL', 'BR', 'BRL', '00000000-0000-4000-0002-000000000006', '2025-01-01'),
  ('00000000-0000-4000-0021-000000000007', '00000000-0000-4000-0001-000000000002', 2, 'Demo government bond portfolio', 'US', 'USD', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000008', '00000000-0000-4000-0001-000000000005', 2, 'Fictional fixed-income portfolio', 'BR', 'BRL', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000009', '00000000-0000-4000-0001-000000000003', 3, 'Demo private credit note', 'US', 'USD', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000010', '00000000-0000-4000-0001-000000000002', 4, 'Demo diversified ETF portfolio', 'US', 'USD', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000011', '00000000-0000-4000-0001-000000000005', 5, 'Fictional liquid fund', 'BR', 'BRL', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000012', '00000000-0000-4000-0001-000000000003', 6, 'Demo venture fund', 'US', 'USD', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000013', '00000000-0000-4000-0001-000000000001', 7, 'Demo minority business interest', 'BR', 'BRL', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000014', '00000000-0000-4000-0001-000000000004', 8, 'Demo rental building', 'US', 'USD', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000015', '00000000-0000-4000-0001-000000000004', 9, 'Demo construction project', 'US', 'USD', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000016', '00000000-0000-4000-0001-000000000001', 10, 'Demo vehicle', 'US', 'USD', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000017', '00000000-0000-4000-0001-000000000001', 11, 'Demo art collection', 'BR', 'BRL', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000018', '00000000-0000-4000-0001-000000000001', 12, 'Demo retirement savings', 'US', 'USD', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000019', '00000000-0000-4000-0001-000000000002', 13, 'Demo crypto assets', 'US', 'USD', null, '2025-01-01'),
  ('00000000-0000-4000-0021-000000000020', '00000000-0000-4000-0001-000000000005', 14, 'Fictional other asset', 'BR', 'BRL', null, '2025-01-01');

insert into wealth.liabilities (id, entity_id, liability_type, name, lender, currency, country, secured_by_asset_id, interest_rate, maturity_date) values
  ('00000000-0000-4000-0022-000000000001', '00000000-0000-4000-0001-000000000004', 'mortgage', 'Demo building mortgage', 'Demo Bank South', 'USD', 'US', '00000000-0000-4000-0021-000000000014', 0.05, '2035-01-31'),
  ('00000000-0000-4000-0022-000000000002', '00000000-0000-4000-0001-000000000005', 'loan', 'Fictional loan', 'Example Bank', 'BRL', 'BR', null, 0.1, '2028-01-31');

insert into wealth.valuations (id, asset_id, liability_id, valued_on, amount, currency, method, confidence) values
  ('00000000-0000-4000-0023-000000000001', '00000000-0000-4000-0021-000000000007', null, '2026-01-31', 60000, 'USD', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000002', '00000000-0000-4000-0021-000000000008', null, '2026-01-31', 150000, 'BRL', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000003', '00000000-0000-4000-0021-000000000009', null, '2026-01-31', 40000, 'USD', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000004', '00000000-0000-4000-0021-000000000010', null, '2026-01-31', 120000, 'USD', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000005', '00000000-0000-4000-0021-000000000011', null, '2026-01-31', 80000, 'BRL', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000006', '00000000-0000-4000-0021-000000000012', null, '2026-01-31', 70000, 'USD', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000007', '00000000-0000-4000-0021-000000000013', null, '2026-01-31', 200000, 'BRL', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000008', '00000000-0000-4000-0021-000000000014', null, '2026-01-31', 500000, 'USD', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000009', '00000000-0000-4000-0021-000000000015', null, '2026-01-31', 90000, 'USD', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000010', '00000000-0000-4000-0021-000000000016', null, '2026-01-31', 25000, 'USD', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000011', '00000000-0000-4000-0021-000000000017', null, '2026-01-31', 30000, 'BRL', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000012', '00000000-0000-4000-0021-000000000018', null, '2026-01-31', 110000, 'USD', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000013', '00000000-0000-4000-0021-000000000019', null, '2026-01-31', 10000, 'USD', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000014', '00000000-0000-4000-0021-000000000020', null, '2026-01-31', 10000, 'BRL', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000015', null, '00000000-0000-4000-0022-000000000001', '2026-01-31', 200000, 'USD', 'fictional', 'confirmed'),
  ('00000000-0000-4000-0023-000000000016', null, '00000000-0000-4000-0022-000000000002', '2026-01-31', 50000, 'BRL', 'fictional', 'confirmed');

insert into treasury.debt_installments (id, liability_id, due_date, principal, interest, currency) values
  ('00000000-0000-4000-0024-000000000001', '00000000-0000-4000-0022-000000000001', '2026-02-28', 1000, 833.33, 'USD'),
  ('00000000-0000-4000-0024-000000000002', '00000000-0000-4000-0022-000000000002', '2026-02-28', 2000, 416.67, 'BRL');

insert into treasury.bills (id, entity_id, counterparty, description, due_date, amount, currency) values
  ('00000000-0000-4000-0025-000000000001', '00000000-0000-4000-0001-000000000004', 'Demo Maintenance Co', 'Fictional building maintenance', '2026-02-10', 750, 'USD'),
  ('00000000-0000-4000-0025-000000000002', '00000000-0000-4000-0001-000000000005', 'Example Vendor', 'Fictional service', '2026-02-15', 3000, 'BRL');

insert into treasury.receivables (id, entity_id, counterparty, description, due_date, amount, currency) values
  ('00000000-0000-4000-0026-000000000001', '00000000-0000-4000-0001-000000000004', 'Demo Tenant', 'Fictional February rent', '2026-02-10', 4000, 'USD'),
  ('00000000-0000-4000-0026-000000000002', '00000000-0000-4000-0001-000000000005', 'Example Customer', 'Fictional service receivable', '2026-02-20', 12000, 'BRL');

insert into treasury.payment_requests (id, bill_id, amount, currency, requested_by_agent_id, status) values
  ('00000000-0000-4000-0027-000000000001', '00000000-0000-4000-0025-000000000001', 750, 'USD', '00000000-0000-4000-0003-000000000001', 'pending');

insert into wealth.policies (id, entity_id, asset_id, insurer, policy_type, coverage_amount, premium, currency, effective_from, effective_to) values
  ('00000000-0000-4000-0028-000000000001', '00000000-0000-4000-0001-000000000004', '00000000-0000-4000-0021-000000000014', 'Demo Insurance', 'property', 500000, 2000, 'USD', '2026-01-01', '2026-12-31');

insert into wealth.commitments (id, entity_id, asset_id, description, remaining_amount, currency, next_due_date) values
  ('00000000-0000-4000-0029-000000000001', '00000000-0000-4000-0001-000000000003', '00000000-0000-4000-0021-000000000012', 'Fictional uncalled capital', 30000, 'USD', '2026-03-31'),
  ('00000000-0000-4000-0029-000000000002', '00000000-0000-4000-0001-000000000004', '00000000-0000-4000-0021-000000000015', 'Fictional remaining construction cost', 60000, 'USD', '2026-04-30');

insert into plan.budgets (id, entity_id, category_id, period_start, period_end, amount, currency) values
  ('00000000-0000-4000-0030-000000000001', '00000000-0000-4000-0001-000000000004', '00000000-0000-4000-0006-000000000003', '2026-02-01', '2026-02-28', 1500, 'USD'),
  ('00000000-0000-4000-0030-000000000002', '00000000-0000-4000-0001-000000000005', '00000000-0000-4000-0006-000000000003', '2026-02-01', '2026-02-28', 5000, 'BRL');

insert into plan.forecasts (id, entity_id, as_of, target_date, scenario, projected_cash, currency, assumptions) values
  ('00000000-0000-4000-0031-000000000001', '00000000-0000-4000-0001-000000000004', '2026-01-31', '2026-02-28', 'base', 33250, 'USD', 'Fictional rent less maintenance; excludes debt service'),
  ('00000000-0000-4000-0031-000000000002', '00000000-0000-4000-0001-000000000005', '2026-01-31', '2026-02-28', 'base', 109000, 'BRL', 'Fictional receipts less service bill; excludes debt service');

insert into brain.decisions (id, title, body, rationale, decided_by, decided_at) values
  ('00000000-0000-4000-0032-000000000001', 'Keep payments separate', 'All payments require explicit human approval.', 'Separates financial analysis from movement of money.', 'Demo founder', '2026-01-31T13:00:00Z');

insert into brain.memories (id, kind, body, source, author_agent_id) values
  ('00000000-0000-4000-0033-000000000001', 'preference', 'Horizon Family Office reports wealth in both USD and BRL.', 'Fictional demo policy', '00000000-0000-4000-0003-000000000001');

insert into brain.lessons (id, title, incorrect_behavior, correct_behavior) values
  ('00000000-0000-4000-0034-000000000001', 'Missing data', 'Treat a missing balance as zero.', 'Report the missing balance and record a coverage gap.');

insert into brain.playbooks (id, slug, version, title, body) values
  ('00000000-0000-4000-0035-000000000001', 'monthly-close', 1, 'Monthly close', 'Check source coverage, review drafts, reconcile balances, and request independent review.');

insert into agents.tasks (id, title, owner_agent_id, entity_id, status, priority, acceptance_criteria, idempotency_key) values
  ('00000000-0000-4000-0036-000000000001', 'Complete fictional Gamma statement coverage', '00000000-0000-4000-0003-000000000003', '00000000-0000-4000-0001-000000000005', 'todo', 2, 'Import the missing days or document why they are unavailable.', 'task-demo-001'),
  ('00000000-0000-4000-0036-000000000002', 'Review fictional Gamma categorization', '00000000-0000-4000-0003-000000000004', '00000000-0000-4000-0001-000000000005', 'in_progress', 3, 'Submit a categorization draft with supporting evidence.', 'task-demo-002');

insert into agents.change_packages (id, code, version, kind, title, content, rollback_plan, proposed_by_agent_id) values
  ('00000000-0000-4000-0037-000000000001', 'DEMO-001', 1, 'data', 'Add a fictional budget', 'insert into plan.budgets (entity_id, category_id, period_start, period_end, amount, currency) values (''00000000-0000-4000-0001-000000000001'', ''00000000-0000-4000-0006-000000000003'', ''2026-02-01'', ''2026-02-28'', 1000, ''USD'');', 'Remove the inserted demo budget through a separately approved package.', '00000000-0000-4000-0003-000000000001');

insert into agents.incidents (id, kind, severity, title, details) values
  ('00000000-0000-4000-0038-000000000001', 'data_integrity', 'low', 'Fictional coverage gap', '{"gap_key":"gamma-2026-01-29"}'::jsonb);

insert into agents.evals (id, name, result, details) values
  ('00000000-0000-4000-0039-000000000001', 'demo-journal-balance', 'PASS', '{"note":"Fictional example evaluation"}'::jsonb);

insert into agents.access_inventory (id, entity_id, financial_account_id, system_alias, purpose, access_level, responsible_agent_id, status, priority, consent_expires_on, review_on) values
  ('00000000-0000-4000-0040-000000000001', '00000000-0000-4000-0001-000000000004', '00000000-0000-4000-0002-000000000004', 'demo-beta-bank', 'Read fictional bank transactions', 'read_only', '00000000-0000-4000-0003-000000000003', 'active', 0, '2026-04-30', '2026-04-01'),
  ('00000000-0000-4000-0040-000000000002', '00000000-0000-4000-0001-000000000005', '00000000-0000-4000-0002-000000000005', 'demo-gamma-statements', 'Import fictional bank statements', 'file_import', '00000000-0000-4000-0003-000000000003', 'active', 1, null, '2026-04-01');

insert into agents.dashboard_reviews (id, screen, version, content_sha256, result, notes) values
  ('00000000-0000-4000-0041-000000000001', 'net-worth-overview', 1, encode(sha256(convert_to('Fictional dashboard preview v1', 'UTF8')), 'hex'), 'PASS', 'Fictional preview reviewed with sample data');

commit;
