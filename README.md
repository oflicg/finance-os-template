# Finance OS Template

A financial-system template in which **AI agents work as employees on a finance team**. Each agent has a role, limited permissions, and a reporting line. They collect, read, organize, and check information. Decisions about money stay with a person.

The example in this repository is **Horizon Family Office**, a fully fictional organization that consolidates personal wealth, a trust, and companies in the United States and Brazil, in dollars (USD) and reais (BRL).

> This is a reference template: it includes the database, fictional data, and instructions for the agents. It does not include bank integrations, an agent runtime, or any payment mechanism.

## AI agents as finance employees

Think of the system as a small finance department with **9 agents: 1 lead and 8 internal specialists and quality-control agents**.

| No. | Agent | Role on the team | Responsibility |
| --- | --- | --- | --- |
| 1 | [Maestro / Chief of Staff](agents/maestro.md) | Lead, acting as CFO | Talks with the founder, assigns work, consolidates results, and gathers decisions |
| 2 | [Access Guardian](agents/access-guardian.md) | Access management | Maintains the access inventory, requests least-privilege permissions, and tracks renewals and revocations |
| 3 | [Database Architect](agents/database-architect.md) | Data structure owner | Designs the database, implements screens, and prepares migrations, always tested in staging first |
| 4 | [Data Connector](agents/data-connector.md) | Collection assistant | Imports data from sources and exchange rates, and records periods with missing information |
| 5 | [Document Reader](agents/document-reader.md) | Document analyst | Reads statements and invoices, extracts fields, and proposes categories |
| 6 | [Production Executor](agents/production-executor.md) | Controlled execution | Applies to production only packages with a positive Auditor opinion and human approval |
| 7 | [Dashboard Designer](agents/dashboard-designer.md) | Design and user-experience control | Designs the screens and approves or holds each dashboard version |
| 8 | [Personal Finance Assistant](agents/personal-finance-assistant.md) | Financial follow-up | Tracks due dates, subscriptions, taxes, credit, and personal real-estate costs |
| 9 | [Financial Auditor](agents/financial-auditor.md) | Independent audit | Checks data integrity and compliance with the rules |

Of the 9 roles, 8 operate the data core, dashboard, and audit. The 9th, the [Personal Finance Assistant](agents/personal-finance-assistant.md), covers recurring personal financial follow-up: payables, due dates, subscriptions, credit alerts, personal real estate, and support for the accountant, writing only to `brain.memories`.

The founder talks with the Maestro, who gathers pending decisions into a single message. The seven specialists coordinated by the Maestro route everything that depends on the founder to the Maestro. The Financial Auditor has a separate channel with the founder or the project manager, so problems can be raised without depending on whoever did the work. See the collaboration flow in [agents/README.md](agents/README.md).

## Organization and segregation of duties

```mermaid
flowchart TD
    F[Founder] <--> M[Maestro: lead]
    PM[Project manager]

    subgraph FD[Foundation and data]
        GA[Access Guardian]
        AR[Database Architect]
        CO[Data Connector]
        LE[Document Reader]
        EX[Production Executor]
    end

    subgraph AN[Analysis and dashboard]
        DE[Dashboard Designer]
        FP[Personal Finance Assistant]
    end

    subgraph QA[Independent control]
        AU[Financial Auditor]
    end

    M --> GA
    M --> AR
    M --> CO
    M --> LE
    M --> EX
    M --> DE
    M --> FP
    AU -. reports .-> PM
    AU -. reports .-> F

    GA -. read access .-> CO
    GA -. read access .-> LE
    CO --> H[(Staging)]
    LE --> H
    AR --> H
    DE -->|specification| AR
    DE -->|UX PASS or HOLD| P
    FP -->|due dates and alerts| M
    M --> P[Versioned change package]
    H --> P
    P --> AU
    AU -->|PASS on the same version| AP[Human approval]
    F --> AP
    AP --> EX
    EX --> PR[(Production)]

    F --> PAY[Payments, tax filings, and invoices]
    PR --> LOG[(audit.log)]
```

## Data flow

```mermaid
flowchart LR
    S[Sources and documents] --> R[raw: immutable intake]
    R --> D[docs: extractions and drafts]
    D --> L[ledger: accounting]
    L --> T[treasury: cash and debt]
    T --> W[wealth: net worth]
    W --> PL[plan: classes, budget, and forecasts]
    PL --> B[brain: decisions and lessons]
    B --> A[agents and audit: control and traceability]
```

| Schema | Contents |
| --- | --- |
| `core` | Entities, ownership stakes, accounts identified by aliases, chart of accounts, and exchange rates |
| `raw` | Source data already filtered to remove sensitive information, import runs, and coverage gaps |
| `docs` | Documents, extractions, statement lines, and categorization drafts |
| `ledger` | Normalized transactions, double-entry journal entries, and reconciliations |
| `treasury` | Cash positions, payables and receivables, debt installments, and payment requests |
| `wealth` | Assets, liabilities, valuations, insurance, and future commitments |
| `plan` | Asset classes, categories, budgets, and forecasts |
| `brain` | Decisions with rationales, memories, lessons, and procedures |
| `agents` | Agent registry, tasks, access inventory, dashboard reviews, change packages, approvals, incidents, and evaluations |
| `audit` | Immutable history of inserts, updates, and deletes |
| `ops` | Deterministic financial invariants that run before any LLM review |

## The 14 asset classes

| No. | Class | Typical liquidity |
| --- | --- | --- |
| 1 | Cash and equivalents | Immediate |
| 2 | Fixed income | High |
| 3 | Private credit | Low |
| 4 | Listed stocks and ETFs | High |
| 5 | Liquid funds | High |
| 6 | Private equity and venture capital | Low |
| 7 | Privately owned businesses | Low |
| 8 | Completed real estate | Low |
| 9 | Real estate under construction | Low |
| 10 | Vehicles | Medium |
| 11 | Other personal property | Medium |
| 12 | Insurance and retirement | Medium |
| 13 | Crypto assets | High |
| 14 | Other | Medium |

Each asset belongs to a single class. Debts are shown separately, and future commitments such as capital calls are not recorded as debt. An unknown value stays empty and is counted as missing, rather than treated as zero.

The sample data assumes that every entity is 100% controlled. The consolidated view sums assets and liabilities recorded directly on each entity. To avoid double counting, do not also record subsidiary values as assets of the parent. The "Privately owned businesses" class is available for stakes in companies that are not opened item by item. The included views do not automatically eliminate intercompany balances or weight minority ownership; adapt them before using a more complex structure.

## Official memory and confidence badges

- **The database and the brain are the only official memory.** Conversation memory is only a draft. An official number never comes from memory: it always comes from the ledger and the database.
- Every deliverable and every extraction uses one of three confidence badges: **confirmed**, **estimated**, or **to_verify**.

## Governance

1. **Reading and organizing are separate from execution.** No agent pays, files taxes, or issues invoices. Those actions require explicit human approval.
2. **Staging before production.** Every write, load, or schema change in production requires a tested package, a `PASS` from the Financial Auditor, and human approval for the same version.
3. **History is preserved.** The `raw` layer and `audit.log` accept only new records. Accounting corrections are made by reversal.
4. **Least privilege and privacy.** Each agent uses its own database role. Secrets, identity documents, and full account numbers are not stored.
5. **Deterministic SQL before LLM review.** Arithmetic, double-entry balance, hashes, and `ops.run_financial_invariants()` run first. Any failing `blocking` invariant halts the deployment package before the Financial Auditor LLM reviews it.

The control stack has two required layers and one optional approval model:

- **Deterministic SQL layer:** arithmetic, double-entry balance, constraints, hashes, and invariants. A deferred constraint trigger rejects any journal entry whose `SUM(debit)` does not equal `SUM(credit)` per currency on commit.
- **Independent LLM Auditor layer:** semantic and judgment checks that SQL cannot see, such as PDF contract interpretation, governance drift, and scope creep.
- **Optional 2-tier approval model:** Tier 1 covers idempotent routine ingestion, such as FX rates and read-only bank feeds, gated by 100% passing SQL invariants and anomaly bounds. Tier 2 requires mandatory human dual-key approval for DDL, schema, RLS, permissions, closed-period adjustments, manual entries above threshold, dashboard publishing, and external messages.

Details are in [docs/GOVERNANCE.md](docs/GOVERNANCE.md). See [docs/OPERATING_METHOD.md](docs/OPERATING_METHOD.md) for the agents' operating method.

## How to run locally with Supabase

Prerequisites: [Supabase CLI](https://supabase.com/docs/guides/local-development), Docker, and optionally `psql`.

```bash
cp .env.example .env
supabase start
supabase db reset
```

The `supabase db reset` command wipes the **local** database, applies `supabase/migrations/001_init_schema.sql`, `supabase/migrations/002_nine_agents.sql`, and `supabase/migrations/003_deterministic_audit.sql` in that order, and loads `supabase/seed/001_fictional_seed.sql`, as configured in `supabase/config.toml`. Use it only in the local environment.

To query the data, use the local database URL shown by `supabase status`:

```bash
psql "postgresql://localhost:54322/postgres" -U postgres
```

If the client asks for a password, use the local password reported by the CLI. Then run:

```sql
select * from wealth.net_worth order by entity_name;

select asset_class, sum(amount_usd) as total_usd, sum(amount_brl) as total_brl
from wealth.current_assets
group by asset_class_id, asset_class
order by asset_class_id;

select * from raw.open_coverage_gaps;

select * from ops.run_financial_invariants();
```

You can also use an empty PostgreSQL 15 or later database:

```bash
psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/001_init_schema.sql
psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/002_nine_agents.sql
psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/003_deterministic_audit.sql
psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/seed/001_fictional_seed.sql
```

To stop the local environment:

```bash
supabase stop
```

The schemas in this template are not exposed through the Supabase API. The `anon`, `authenticated`, and `service_role` roles do not receive access to them. To connect an agent, create a separate login user and grant it only the matching role. See [the governance notes](docs/GOVERNANCE.md).

## Repository structure

```text
.
├── README.md
├── LICENSE
├── .env.example
├── .gitignore
├── agents/
│   ├── README.md
│   ├── maestro.md
│   ├── access-guardian.md
│   ├── database-architect.md
│   ├── data-connector.md
│   ├── document-reader.md
│   ├── production-executor.md
│   ├── dashboard-designer.md
│   ├── personal-finance-assistant.md
│   └── financial-auditor.md
├── docs/
│   ├── GOVERNANCE.md
│   └── OPERATING_METHOD.md
├── scripts/
│   └── privacy_check.sh
└── supabase/
    ├── config.toml
    ├── migrations/
    │   ├── 001_init_schema.sql
    │   ├── 002_nine_agents.sql
    │   └── 003_deterministic_audit.sql
    └── seed/
        └── 001_fictional_seed.sql
```

## Privacy check

Before publishing any change:

```bash
./scripts/privacy_check.sh
```

The script looks for credentials, email addresses, personal identifiers, and other sensitive data. You can provide a private list of additional terms, kept outside the repository:

```bash
PRIVACY_BLOCKLIST=/path/outside/the/repo/blocklist.txt ./scripts/privacy_check.sh --require-private
```

## License

[MIT](LICENSE).
