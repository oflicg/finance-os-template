# Finance OS Template

Um modelo de sistema financeiro em que **agentes de IA trabalham como funcionários de um time financeiro**. Cada agente tem uma função, permissões limitadas e um responsável. Eles coletam, leem, organizam e conferem informações. As decisões sobre dinheiro continuam com uma pessoa.

O exemplo deste repositório é o **Horizonte Family Office**, uma organização totalmente fictícia que consolida patrimônio pessoal, um trust e empresas nos Estados Unidos e no Brasil, em dólares (USD) e reais (BRL).

> Este é um modelo de referência: contém o banco de dados, dados fictícios e instruções para os agentes. Ele não inclui integrações bancárias, um serviço de execução de agentes nem qualquer mecanismo de pagamento.

## English summary

Finance OS Template is a reference architecture for using AI agents as finance employees. Nine agents divide the work: one lead (Maestro), who talks to the founder, and eight internal specialists and quality-control agents. Seven specialists handle access, data architecture, data connections, documents, production execution, dashboard design, and day-to-day personal finances. The independent auditor reports directly to the founder or the project manager. Data flows from an immutable landing zone through document extraction and draft categorization into the ledger, treasury, wealth, and planning layers. Production changes require a staging rehearsal, a PASS from the independent auditor, and explicit human approval for the same package version. Payments, tax filings, and invoice issuance remain separate and require human approval. All included data is fictional.

## Agentes de IA como funcionários financeiros

Pense no sistema como um pequeno departamento financeiro com **9 agentes: 1 líder e 8 agentes internos de especialidade e controle de qualidade**.

| Nº | Agente | Função no time | Responsabilidade |
| --- | --- | --- | --- |
| 1 | [Maestro](agents/maestro.md) | Líder, no papel de CFO | Conversa com o fundador, distribui tarefas, consolida resultados e reúne decisões |
| 2 | [Guardião de Acessos](agents/guardiao-de-acessos.md) | Gestão de acessos | Mantém o inventário de acessos, solicita permissões mínimas e acompanha renovações e revogações |
| 3 | [Arquiteto](agents/arquiteto.md) | Responsável pela estrutura de dados | Desenha o banco, implementa as telas e prepara migrações, sempre testadas antes em homologação |
| 4 | [Conector](agents/conector.md) | Assistente de coleta | Importa dados das fontes e taxas de câmbio e registra períodos sem informação |
| 5 | [Leitor](agents/leitor.md) | Analista de documentos | Lê extratos e notas, extrai campos e propõe categorias |
| 6 | [Executor de Produção](agents/executor-de-producao.md) | Execução controlada | Aplica em produção somente pacotes com parecer positivo do Auditor e aprovação humana |
| 7 | [Designer do Painel](agents/designer-do-painel.md) | Design e controle de experiência do usuário | Desenha as telas e aprova ou retém cada versão do painel |
| 8 | [Assistente de Finanças Pessoais](agents/financas-pessoais.md) | Acompanhamento financeiro | Acompanha vencimentos, assinaturas, impostos, crédito e custos de imóveis pessoais |
| 9 | [Auditor](agents/auditor.md) | Auditoria independente | Confere a integridade dos dados e o cumprimento das regras |

Dos 9 papéis, 8 operam o núcleo de dados, painel e auditoria. O 9º, o [Assistente de Finanças Pessoais](agents/financas-pessoais.md), cobre o acompanhamento financeiro pessoal recorrente: contas a pagar, vencimentos, assinaturas, alertas de crédito, imóveis pessoais e apoio ao contador, escrevendo somente em `brain.memories`.

O fundador conversa com o Maestro, que reúne as decisões pendentes em uma única mensagem. Os sete especialistas coordenados pelo Maestro encaminham a ele tudo o que depender do fundador. O Auditor tem um canal próprio com o fundador ou com o gestor do projeto, para que possa apontar problemas sem depender de quem executou o trabalho. Veja o fluxo de colaboração em [agents/README.md](agents/README.md).

## Organização e separação de funções

```mermaid
flowchart TD
    F[Fundador] <--> M[Maestro: líder]
    PM[Gestor do projeto]

    subgraph FD[Fundação e dados]
        GA[Guardião de Acessos]
        AR[Arquiteto]
        CO[Conector]
        LE[Leitor]
        EX[Executor de Produção]
    end

    subgraph AN[Análises e painel]
        DE[Designer do Painel]
        FP[Assistente de Finanças Pessoais]
    end

    subgraph QA[Controle independente]
        AU[Auditor]
    end

    M --> GA
    M --> AR
    M --> CO
    M --> LE
    M --> EX
    M --> DE
    M --> FP
    AU -. relatórios .-> PM
    AU -. relatórios .-> F

    GA -. acessos de leitura .-> CO
    GA -. acessos de leitura .-> LE
    CO --> H[(Homologação)]
    LE --> H
    AR --> H
    DE -->|especificação| AR
    DE -->|PASS ou HOLD de UX| P
    FP -->|vencimentos e alertas| M
    M --> P[Pacote de mudança versionado]
    H --> P
    P --> AU
    AU -->|PASS na mesma versão| AP[Aprovação humana]
    F --> AP
    AP --> EX
    EX --> PR[(Produção)]

    F --> PAY[Pagamentos, declarações fiscais e notas fiscais]
    PR --> LOG[(audit.log)]
```

## Fluxo dos dados

```mermaid
flowchart LR
    S[Fontes e documentos] --> R[raw: entrada imutável]
    R --> D[docs: extrações e rascunhos]
    D --> L[ledger: contabilidade]
    L --> T[treasury: caixa e dívidas]
    T --> W[wealth: patrimônio]
    W --> PL[plan: classes, orçamento e previsões]
    PL --> B[brain: decisões e aprendizados]
    B --> A[agents e audit: controle e rastreabilidade]
```

| Schema | Conteúdo |
| --- | --- |
| `core` | Entidades, participações societárias, contas identificadas por apelidos, plano de contas e câmbio |
| `raw` | Dados de origem já filtrados para remover informações sensíveis, execuções de importação e lacunas de cobertura |
| `docs` | Documentos, extrações, linhas de extrato e rascunhos de categorização |
| `ledger` | Transações normalizadas, lançamentos em partidas dobradas e conciliações |
| `treasury` | Posições de caixa, contas a pagar e a receber, parcelas de dívidas e solicitações de pagamento |
| `wealth` | Ativos, passivos, avaliações, seguros e compromissos futuros |
| `plan` | Classes de ativos, categorias, orçamentos e previsões |
| `brain` | Decisões com justificativas, memórias, lições e procedimentos |
| `agents` | Registro dos agentes, tarefas, inventário de acessos, revisões do painel, pacotes de mudança, aprovações, incidentes e avaliações |
| `audit` | Histórico imutável de inserções, alterações e exclusões |

## As 14 classes de ativos

| Nº | Classe | Liquidez típica |
| --- | --- | --- |
| 1 | Caixa e equivalentes | Imediata |
| 2 | Renda fixa | Alta |
| 3 | Crédito privado | Baixa |
| 4 | Ações e ETFs listados | Alta |
| 5 | Fundos líquidos | Alta |
| 6 | Private equity e venture | Baixa |
| 7 | Empresas próprias | Baixa |
| 8 | Imóveis prontos | Baixa |
| 9 | Imóveis em construção | Baixa |
| 10 | Veículos | Média |
| 11 | Outros bens móveis | Média |
| 12 | Seguros e previdência | Média |
| 13 | Cripto | Alta |
| 14 | Outros | Média |

Cada ativo pertence a uma única classe. As dívidas são apresentadas separadamente, e os compromissos futuros, como chamadas de capital, não entram como dívida. Um valor desconhecido permanece vazio e é contado como ausente, em vez de ser tratado como zero.

Os dados de exemplo consideram que todas as entidades são 100% controladas. A visão consolidada soma os ativos e passivos registrados diretamente em cada entidade. Para evitar dupla contagem, não registre também o valor das subsidiárias como ativo da controladora. A classe "Empresas próprias" fica disponível para participações em empresas que não são abertas item a item. As visões incluídas não fazem eliminações automáticas de saldos entre empresas nem ponderação por participação minoritária; adapte-as antes de usar uma estrutura mais complexa.

## Memória oficial e selos de confiança

- **O banco e o cérebro são a única memória oficial.** A memória de conversa é apenas rascunho. Um número oficial nunca vem da memória: vem sempre do razão e do banco de dados.
- Toda entrega e toda extração usam um dos três selos de confiança: **confirmado**, **estimado** ou **a verificar**.

## Governança

1. **Leitura e organização são separadas da execução.** Nenhum agente paga, envia declarações fiscais ou emite notas fiscais. Essas ações exigem aprovação humana explícita.
2. **Homologação antes de produção.** Toda escrita, carga ou alteração de estrutura em produção exige um pacote testado, o resultado `PASS` do Auditor e a aprovação humana para a mesma versão.
3. **Histórico preservado.** A camada `raw` e o `audit.log` aceitam apenas novos registros. Correções contábeis são feitas por estorno.
4. **Privilégio mínimo e privacidade.** Cada agente usa seu próprio papel no banco. Segredos, documentos de identificação e números completos de contas não são armazenados.

Detalhes em [docs/GOVERNANCE.md](docs/GOVERNANCE.md).

## Como rodar localmente com Supabase

Pré-requisitos: [Supabase CLI](https://supabase.com/docs/guides/local-development), Docker e, opcionalmente, `psql`.

```bash
cp .env.example .env
supabase start
supabase db reset
```

O comando `supabase db reset` apaga o banco **local**, aplica `supabase/migrations/001_init_schema.sql` e `supabase/migrations/002_nine_agents.sql`, nessa ordem, e carrega `supabase/seed/001_fictional_seed.sql`, conforme configurado em `supabase/config.toml`. Use-o somente no ambiente local.

Para consultar os dados, use a URL local do banco mostrada por `supabase status`:

```bash
psql "postgresql://localhost:54322/postgres" -U postgres
```

Se o cliente pedir senha, use a senha local informada pela CLI. Depois, execute:

```sql
select * from wealth.net_worth order by entity_name;

select asset_class_pt, sum(amount_usd) as total_usd, sum(amount_brl) as total_brl
from wealth.current_assets
group by asset_class_id, asset_class_pt
order by asset_class_id;

select * from raw.open_coverage_gaps;
```

Também é possível usar um PostgreSQL 15 ou superior vazio:

```bash
psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/001_init_schema.sql
psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/002_nine_agents.sql
psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/seed/001_fictional_seed.sql
```

Para encerrar o ambiente local:

```bash
supabase stop
```

Os schemas deste modelo não são expostos pela API do Supabase. Os papéis `anon`, `authenticated` e `service_role` não recebem acesso a eles. Para conectar um agente, crie um usuário de login separado e conceda a ele apenas o papel correspondente. Veja [a governança](docs/GOVERNANCE.md).

## Estrutura do repositório

```text
.
├── README.md
├── LICENSE
├── .env.example
├── .gitignore
├── agents/
│   ├── README.md
│   ├── maestro.md
│   ├── guardiao-de-acessos.md
│   ├── arquiteto.md
│   ├── conector.md
│   ├── leitor.md
│   ├── executor-de-producao.md
│   ├── designer-do-painel.md
│   ├── financas-pessoais.md
│   └── auditor.md
├── docs/
│   └── GOVERNANCE.md
├── scripts/
│   └── privacy_check.sh
└── supabase/
    ├── config.toml
    ├── migrations/
    │   ├── 001_init_schema.sql
    │   └── 002_nine_agents.sql
    └── seed/
        └── 001_fictional_seed.sql
```

## Verificação de privacidade

Antes de publicar qualquer alteração:

```bash
./scripts/privacy_check.sh
```

O script procura credenciais, e-mails, identificadores pessoais e outros dados sensíveis. Você pode fornecer uma lista privada de termos adicionais, mantida fora do repositório:

```bash
PRIVACY_BLOCKLIST=/caminho/fora/do/repo/blocklist.txt ./scripts/privacy_check.sh --require-private
```

## Licença

[MIT](LICENSE).
