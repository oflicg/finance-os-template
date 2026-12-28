# Governance

These rules let AI agents help with financial management without concentrating decision-making and execution power.

## 1. Organizing information is different from moving money

The agents read, organize, reconcile, and prepare proposals. Payments, transfers, tax filings, and invoice issuance stay in separate systems under human control.

- The Maestro may create a pending payment request in `treasury.payment_requests`.
- Only the human role `fos_owner` records approvals in `agents.approvals`.
- An approval applies to a specific action. Approving a journal entry does not approve a payment.
- This template contains no integration that can execute payments, submit filings, or issue invoices.

## 2. Staging, audit, and approval before production

Use different projects and credentials for staging and production.

1. The Maestro or the Database Architect prepares a package with the exact change content, using inputs from the specialists.
2. The package is tested in staging.
3. Deterministic SQL checks run next: double-entry balance, hashes, and `ops.run_financial_invariants()`. Any failing `blocking` invariant **halts the deployment package** before the Financial Auditor LLM reviews it.
4. If the change is visual on the dashboard, the Dashboard Designer records `PASS` or `HOLD` for the preview. That opinion does not replace the audit.
5. The Financial Auditor records `PASS` or `FAIL` for the hash of that version.
6. The human owner explicitly approves that package and that version.
7. The Production Executor checks the hash and applies exactly the approved content, one step at a time.
8. The Financial Auditor verifies the result of each step before the next one.

Any change to the content creates a new version and requires a new review and a new approval. An instruction from another agent never replaces human approval. A violation must be reported to the owner the same day.

The environment is defined in `core.environment`. In `production`, the trigger `core.enforce_production_gate()` blocks writes that do not meet these conditions. Narrow exceptions allow the Financial Auditor to record incidents and evaluations, and allow the human owner to record packages and approvals.

### Technical approval lock

Human approval for production is not just text in a conversation. It is a database record in `agents.approvals`, bound to the package and the version hash, with **short expiration** and **single use**. Consumption must be marked atomically, in the same transaction that applies the package, so the same approval cannot be reused.

Before applying, the Production Executor independently checks three things: the package hash, a valid human approval, and the Financial Auditor `PASS`. Then it runs a `dry-run` and applies the package once.

There is three-way segregation of duties: the person who records the approval (the human owner), the person who audits (the Financial Auditor), and the person who executes (the Production Executor) are distinct roles. None of them holds two of those functions.

### Example of an approved execution

After recording the package, the `PASS`, and the approval:

```sql
begin;
set local role fos_executor;
select set_config('app.change_package_id', '<package-uuid>', true);
-- Execute here exactly the content of the approved package.
commit;
```

### Schema caveats

The database checks whether a valid authorization exists and, when `expires_at` is set, whether it has not expired. It does not mark the approval as consumed and does not automatically compare each executed command with the package content. Anyone adopting the template must record single-use consumption in the same transaction as the apply and block reuse of the approval. The Production Executor must ensure that only the approved content is executed, preferably in a single transaction and only once.

Schema changes (DDL) are not blocked by row triggers. No agent role receives permission to create or alter objects. DDL must be applied by a human administrator after the same checks. The administrator may grant the Production Executor a temporary privilege limited to the approved migration, and must revoke it at the end. Administrators and table owners can bypass controls, so those credentials must never be given to the agents.

To prepare a production environment, apply the migration to an empty database, do not load the demonstration data, and change the environment with an administrative credential:

```sql
update core.environment set name = 'production', updated_at = now();
```

### Deterministic SQL layer

The database is the first auditor. These checks are arithmetic and structural. They do not depend on an LLM.

- Every journal entry must have at least two lines, and `SUM(debit)` must equal `SUM(credit)` **per journal entry and currency**. The deferred constraint triggers `e_balanced_entry` and `e_balanced_line` enforce that rule on commit, so an unbalanced entry cannot land silently.
- Journal line currency must match the parent entry currency.
- Package hashes, approval hashes, and document hashes are compared as exact SHA-256 values.
- `ops.run_financial_invariants()` returns `(check_name, passed, severity, details)` for:
  - double-entry balance
  - active assets and liabilities that have country or jurisdiction and currency
  - net worth identity (`total_assets - total_liabilities = net_worth` per currency)
  - zero double counting of holdings, subsidiaries, or intercompany loans
  - valid FX rates for multi-currency conversion
- Call `ops.assert_blocking_invariants()` during dry-run. Any failing `blocking` invariant **halts the deployment package before the Financial Auditor LLM even reviews it**.
- `ops.blocking_invariants_passed()` returns true only when every blocking check passes.

Run the suite with:

```sql
select * from ops.run_financial_invariants();
```

### Independent LLM Auditor layer

SQL cannot interpret a PDF contract, detect governance drift, or notice scope creep. After the deterministic SQL layer passes, the Financial Auditor LLM reviews those semantic and judgment questions. The LLM Auditor does not replace the SQL checks, and a SQL failure is never sent forward as an LLM judgment call.

The Financial Auditor still records `PASS` or `FAIL` in `agents.evals` for the package hash. A `PASS` is valid only when the blocking SQL invariants already passed for that same dry-run.

### Optional 2-tier approval model

This model is optional. It reduces approval fatigue without weakening dual control on high-risk changes.

**Tier 1: routine idempotent ingestion.** Examples: daily FX rate loads and read-only bank feeds. These may proceed when:

- the load is idempotent
- every blocking SQL invariant returns `passed = true`
- amounts stay inside documented anomaly bounds

**Tier 2: mandatory human dual-key approval.** A person must approve, and the Financial Auditor must still review, when the change involves:

- DDL, schema, or RLS
- permissions
- closed-period adjustments
- manual entries above the documented threshold
- dashboard publishing
- external messages

Tier 1 never authorizes payments, tax filings, invoice issuance, or production DDL.

### Financial Auditor continuous baseline

In addition to the pre-production opinion, the Financial Auditor maintains an **authorized baseline of the production state**, covering the schema, the objects, and the audit trail. After each apply, the Auditor checks the result against that baseline and runs periodic checks to detect any write made outside an approved package. The Auditor also reruns `ops.run_financial_invariants()` as part of that baseline.

## 3. Immutable intake and audit history

- `raw` accepts only new records. A correction is added as another record.
- `audit.log` records inserts, updates, and deletes, with the role that performed the action, the previous values, and the new values.
- Journal entries, valuations, decisions, and approvals also preserve history. Incorrect journal entries are corrected by reversal.
- Triggers block `UPDATE`, `DELETE`, and `TRUNCATE` on immutable tables.
- The audit trigger uses `SECURITY DEFINER` with a fixed `search_path`, solely to prevent agents from inserting forged records directly into the history. The other triggers use the privileges of the caller.

If sensitive data enters the database by mistake, treat the case as an incident. Removal must be done by an administrator, with a documented human procedure, also considering the audit history and backups.

## 4. Least privilege, no secrets, and no personal data

The team has nine agents. The Maestro is the lead and the only operational agent who talks with the founder. Seven specialists report to the Maestro. The Financial Auditor reports directly to the founder or the project manager.

The write permissions below apply to the local environment and to staging. In production, only the Production Executor writes, and only with an approved package. The exceptions are the Financial Auditor records in `agents.incidents` and `agents.evals`, and the human owner records in `agents.approvals` and `agents.change_packages`.

| Agent or owner | Database role | Read | Write in local or staging | Write in production |
| --- | --- | --- | --- | --- |
| Maestro / Chief of Staff | `fos_maestro` | All schemas | Inserts and updates `agents.tasks`, `agents.runs`; inserts `agents.change_packages`, `brain.memories`, `brain.decisions`, `brain.lessons`, `treasury.payment_requests` | None |
| Access Guardian | `fos_guardian` | `core.environment`, `core.entities`, `core.financial_accounts`, `agents.registry`, `agents.tasks`, `agents.access_inventory` | Inserts and updates `agents.access_inventory` | None |
| Database Architect | `fos_architect` | `core`, `plan`, `brain`, `agents.registry`, `agents.tasks`, `agents.runs`, `agents.change_packages`, `agents.approvals`, `agents.evals`, `agents.dashboard_reviews` | Inserts `agents.change_packages` and `brain.playbooks` | None |
| Data Connector | `fos_connector` | `core`, `raw`, and task and package control | Inserts `raw.sources`, `raw.source_runs`, `raw.records`, `raw.coverage_events`, and `core.fx_rates` | None |
| Document Reader | `fos_reader` | `core`, `raw`, `docs`, `plan`, and task and package control | Inserts and updates `docs.documents` and `docs.categorization_drafts`; inserts `docs.extractions` and `docs.statement_lines` | None |
| Production Executor | `fos_executor` | All schemas | Inserts and updates `core` (except `core.environment`), `raw`, `docs`, `ledger`, `treasury`, `wealth`, `plan`, `brain`, and `agents.access_inventory`, respecting immutable tables | The same operations, only with Financial Auditor `PASS` and human approval for the same version |
| Dashboard Designer | `fos_designer` | `wealth.current_assets`, `wealth.current_liabilities`, `wealth.net_worth`; their source tables `core.entities`, `core.fx_rates`, `plan.asset_classes`, `treasury.cash_positions`, `wealth.assets`, `wealth.liabilities`, `wealth.valuations`; `core.environment`, `agents.registry`, `agents.tasks`, `agents.dashboard_reviews` | Inserts `agents.dashboard_reviews` | None |
| Personal Finance Assistant | `fos_personal` | `core`, `docs`, `ledger`, `treasury`, `wealth`, `plan`, `brain`, `agents.registry`, `agents.tasks` | Inserts `brain.memories` | None |
| Financial Auditor | `fos_auditor` | All schemas, including `audit` | Inserts only `agents.incidents` and `agents.evals` | Inserts only `agents.incidents` and `agents.evals` |
| Human owner | `fos_owner` | All schemas | Inserts `agents.approvals` and `agents.change_packages` | Inserts `agents.approvals` and `agents.change_packages` |

The task and package control readable by the Database Architect, the Data Connector, and the Document Reader comprises `agents.registry`, `agents.tasks`, `agents.runs`, `agents.change_packages`, `agents.approvals`, and `agents.evals`.

None of these roles receives `DELETE` or `TRUNCATE` permission. Only the human owner records approvals. Only the Financial Auditor records audit evaluations. Dashboard Designer reviews are immutable and do not, by themselves, authorize a production write.

### Segregation of duties

- The Access Guardian administers the access inventory, but does not read transactions, documents, or balances. Every new access depends on human approval.
- The Data Connector collects data and the Document Reader prepares drafts. Neither of them posts journal entries.
- The Database Architect prepares migrations and the Dashboard Designer reviews user experience. Neither of them publishes to production.
- The Production Executor does not prepare or alter the packages it executes.
- The Personal Finance Assistant analyzes and records observations, without changing financial data.
- The Financial Auditor checks every agent, does not correct data, and is not subordinate to the Maestro.

All roles are created without login. Create a distinct login user for each agent or process and grant only the required role:

```sql
create role demo_auditor_login login noinherit;
grant fos_auditor to demo_auditor_login;
alter role demo_auditor_login set role = 'fos_auditor';
```

Configure authentication for that user with the secure mechanism of your environment. The connection must assume the matching role with `SET ROLE`; production control identifies the active role. Do not grant more than one role to the same user, and do not share credentials among agents.

All tables have RLS enabled. Policies allow operations by role, not by entity: this template assumes a single organization per database. If several organizations share the database, add isolation by entity. When creating tables in future migrations, repeat the RLS, privilege, and trigger setup.

Never store in the database or the repository:

- passwords, API keys, tokens, or private keys;
- CPF, CNPJ, SSN, EIN, or other tax identifiers;
- full bank-account or card numbers;
- unnecessary personal addresses, phone numbers, and email addresses.

Keep credentials in a secret vault. Filter data before import, and keep original documents in private storage with restricted access. The database privacy trigger detects some common formats, but it does not replace that filtering or human review.

## Publishing this template

Before making a repository public, run `scripts/privacy_check.sh`, review every file manually, and also check Git history and metadata. Publish first as a private repository, and open it to the public only after the owner approves.
