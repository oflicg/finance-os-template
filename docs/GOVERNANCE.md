# Governança

Estas regras permitem que agentes de IA ajudem na gestão financeira sem concentrar poder de decisão e execução.

## 1. Organizar informações é diferente de movimentar dinheiro

Os agentes leem, organizam, conciliam e preparam propostas. Pagamentos, transferências, declarações fiscais e emissão de notas fiscais ficam em sistemas separados, sob controle humano.

- O Maestro pode criar uma solicitação de pagamento pendente em `treasury.payment_requests`.
- Somente o papel humano `fos_owner` registra aprovações em `agents.approvals`.
- A aprovação vale para uma ação específica. Aprovar um lançamento contábil não aprova um pagamento.
- Este modelo não contém integração capaz de executar pagamentos, enviar declarações ou emitir notas.

## 2. Homologação, auditoria e aprovação antes de produção

Use projetos e credenciais diferentes para homologação e produção.

1. O Maestro ou o Arquiteto prepara um pacote com o conteúdo exato da mudança, usando os insumos dos especialistas.
2. O pacote é testado em homologação.
3. Se a mudança for visual no painel, o Designer do Painel registra `PASS` ou `HOLD` para a prévia. Esse parecer não substitui a auditoria.
4. O Auditor registra `PASS` ou `FAIL` para o hash daquela versão.
5. O responsável humano aprova explicitamente aquele pacote e aquela versão.
6. O Executor de Produção confere o hash e aplica exatamente o conteúdo aprovado, um passo por vez.
7. O Auditor verifica o resultado de cada passo antes do seguinte.

Qualquer alteração no conteúdo gera uma nova versão e exige nova revisão e nova aprovação. Uma instrução de outro agente nunca substitui a aprovação humana. Uma violação deve ser comunicada ao responsável no mesmo dia.

O ambiente é definido em `core.environment`. Em `production`, o gatilho `core.enforce_production_gate()` bloqueia escritas que não atendam a essas condições. Exceções restritas permitem que o Auditor registre incidentes e avaliações e que o responsável humano registre pacotes e aprovações.

### Trava técnica de aprovação

A aprovação humana para produção não é apenas um texto em uma conversa. Ela é um registro no banco, em `agents.approvals`, vinculado ao pacote e ao hash da versão, com **expiração curta** e **consumo único**. O consumo deve ser marcado de forma atômica, na mesma transação em que o pacote é aplicado, para que a mesma aprovação não possa ser reutilizada.

Antes de aplicar, o Executor de Produção confere de forma independente três coisas: o hash do pacote, a aprovação humana válida e o `PASS` do Auditor. Em seguida, faz um `dry-run` e aplica o pacote uma única vez.

Há segregação em três partes: quem registra a aprovação (o responsável humano), quem audita (o Auditor) e quem executa (o Executor de Produção) são papéis distintos. Nenhum deles acumula duas dessas funções.

### Exemplo de execução aprovada

Depois de registrar o pacote, o `PASS` e a aprovação:

```sql
begin;
set local role fos_executor;
select set_config('app.change_package_id', '<package-uuid>', true);
-- Execute aqui exatamente o conteúdo do pacote aprovado.
commit;
```

### Limites do modelo

O banco verifica se existe uma autorização válida e, quando `expires_at` está preenchido, se ela não expirou. Ele não marca a aprovação como consumida nem compara automaticamente cada comando executado com o conteúdo do pacote. Quem adotar o modelo deve registrar o consumo único na mesma transação da aplicação e bloquear a reutilização da aprovação. O Executor de Produção deve garantir que somente o conteúdo aprovado seja executado, de preferência em uma única transação e uma única vez.

Alterações de estrutura (DDL) não são bloqueadas por gatilhos de linha. Nenhum papel de agente recebe permissão para criar ou alterar objetos. O DDL deve ser aplicado por um administrador humano, após as mesmas verificações. O administrador pode conceder ao Executor de Produção um privilégio temporário, restrito à migração aprovada, e deve revogá-lo ao final. Administradores e proprietários das tabelas podem contornar controles; por isso, essas credenciais nunca devem ser entregues aos agentes.

Para preparar um ambiente de produção, aplique a migração em um banco vazio, não carregue os dados de demonstração e altere o ambiente com uma credencial administrativa:

```sql
update core.environment set name = 'production', updated_at = now();
```

### Baseline contínuo do Auditor

Além do parecer prévio à produção, o Auditor mantém um **baseline autorizado do estado de produção**, cobrindo o esquema, os objetos e a trilha de auditoria. Depois de cada aplicação, ele confere o resultado contra esse baseline e executa verificações periódicas para detectar qualquer escrita feita fora de um pacote aprovado.

## 3. Entrada imutável e histórico de auditoria

- `raw` recebe apenas novos registros. Uma correção é adicionada como outro registro.
- `audit.log` registra inserções, alterações e exclusões, com o papel que realizou a ação, os valores anteriores e os novos valores.
- Lançamentos contábeis, avaliações, decisões e aprovações também preservam o histórico. Lançamentos incorretos são corrigidos por estorno.
- Gatilhos bloqueiam `UPDATE`, `DELETE` e `TRUNCATE` nas tabelas imutáveis.
- O gatilho de auditoria usa `SECURITY DEFINER` com `search_path` fixo, exclusivamente para impedir que os agentes insiram registros falsos diretamente no histórico. Os demais gatilhos usam os privilégios de quem os aciona.

Se um dado sensível entrar no banco por engano, trate o caso como incidente. A remoção deve ser feita por um administrador, com procedimento humano documentado, considerando também o histórico de auditoria e os backups.

## 4. Privilégio mínimo, sem segredos e sem dados pessoais

O time tem nove agentes. O Maestro é o líder e o único agente operacional que conversa com o fundador. Sete especialistas reportam ao Maestro. O Auditor reporta diretamente ao fundador ou ao gestor do projeto.

As permissões de escrita abaixo valem para o ambiente local e para homologação. Em produção, somente o Executor de Produção escreve, e apenas com um pacote aprovado. As exceções são os registros do Auditor em `agents.incidents` e `agents.evals` e os registros do responsável humano em `agents.approvals` e `agents.change_packages`.

| Agente ou responsável | Papel no banco | Leitura | Escrita em local ou homologação | Escrita em produção |
| --- | --- | --- | --- | --- |
| Maestro | `fos_maestro` | Todos os schemas | Insere e atualiza `agents.tasks`, `agents.runs`; insere `agents.change_packages`, `brain.memories`, `brain.decisions`, `brain.lessons`, `treasury.payment_requests` | Nenhuma |
| Guardião de Acessos | `fos_guardiao` | `core.environment`, `core.entities`, `core.financial_accounts`, `agents.registry`, `agents.tasks`, `agents.access_inventory` | Insere e atualiza `agents.access_inventory` | Nenhuma |
| Arquiteto | `fos_arquiteto` | `core`, `plan`, `brain`, `agents.registry`, `agents.tasks`, `agents.runs`, `agents.change_packages`, `agents.approvals`, `agents.evals`, `agents.dashboard_reviews` | Insere `agents.change_packages` e `brain.playbooks` | Nenhuma |
| Conector | `fos_conector` | `core`, `raw` e controle de tarefas e pacotes | Insere `raw.sources`, `raw.source_runs`, `raw.records`, `raw.coverage_events` e `core.fx_rates` | Nenhuma |
| Leitor | `fos_leitor` | `core`, `raw`, `docs`, `plan` e controle de tarefas e pacotes | Insere e atualiza `docs.documents` e `docs.categorization_drafts`; insere `docs.extractions` e `docs.statement_lines` | Nenhuma |
| Executor de Produção | `fos_executor` | Todos os schemas | Insere e atualiza `core` (exceto `core.environment`), `raw`, `docs`, `ledger`, `treasury`, `wealth`, `plan`, `brain` e `agents.access_inventory`, respeitando as tabelas imutáveis | As mesmas operações, somente com `PASS` do Auditor e aprovação humana para a mesma versão |
| Designer do Painel | `fos_designer` | `wealth.current_assets`, `wealth.current_liabilities`, `wealth.net_worth`; suas tabelas de origem `core.entities`, `core.fx_rates`, `plan.asset_classes`, `treasury.cash_positions`, `wealth.assets`, `wealth.liabilities`, `wealth.valuations`; `core.environment`, `agents.registry`, `agents.tasks`, `agents.dashboard_reviews` | Insere `agents.dashboard_reviews` | Nenhuma |
| Assistente de Finanças Pessoais | `fos_financas` | `core`, `docs`, `ledger`, `treasury`, `wealth`, `plan`, `brain`, `agents.registry`, `agents.tasks` | Insere `brain.memories` | Nenhuma |
| Auditor | `fos_auditor` | Todos os schemas, inclusive `audit` | Insere somente `agents.incidents` e `agents.evals` | Insere somente `agents.incidents` e `agents.evals` |
| Responsável humano | `fos_owner` | Todos os schemas | Insere `agents.approvals` e `agents.change_packages` | Insere `agents.approvals` e `agents.change_packages` |

O controle de tarefas e pacotes legível pelo Arquiteto, pelo Conector e pelo Leitor compreende `agents.registry`, `agents.tasks`, `agents.runs`, `agents.change_packages`, `agents.approvals` e `agents.evals`.

Nenhum desses papéis recebe permissão de `DELETE` ou `TRUNCATE`. Somente o responsável humano registra aprovações. Somente o Auditor registra avaliações de auditoria. As revisões do Designer do Painel são imutáveis e não liberam, por si só, uma escrita em produção.

### Separação de funções

- O Guardião de Acessos administra o inventário de acessos, mas não lê transações, documentos ou saldos. Todo novo acesso depende de aprovação humana.
- O Conector coleta dados e o Leitor prepara rascunhos. Nenhum dos dois faz lançamentos contábeis.
- O Arquiteto prepara migrações e o Designer do Painel revisa a experiência do usuário. Nenhum dos dois publica em produção.
- O Executor de Produção não prepara nem altera os pacotes que executa.
- O Assistente de Finanças Pessoais analisa e registra observações, sem alterar dados financeiros.
- O Auditor verifica todos os agentes, não corrige dados e não está subordinado ao Maestro.

Todos os papéis são criados sem login. Crie um usuário de login distinto para cada agente ou processo e conceda somente o papel necessário:

```sql
create role demo_auditor_login login noinherit;
grant fos_auditor to demo_auditor_login;
alter role demo_auditor_login set role = 'fos_auditor';
```

Configure a autenticação desse usuário pelo mecanismo seguro do seu ambiente. A conexão deve assumir o papel correspondente com `SET ROLE`; o controle de produção identifica o papel ativo. Não conceda mais de um papel ao mesmo usuário e não compartilhe credenciais entre agentes.

Todas as tabelas têm RLS habilitado. As políticas liberam operações por papel, e não por entidade: este modelo pressupõe uma única organização por banco. Se várias organizações compartilharem o banco, adicione isolamento por entidade. Ao criar tabelas em migrações futuras, repita a configuração de RLS, privilégios e gatilhos.

Nunca armazene no banco ou no repositório:

- senhas, chaves de API, tokens ou chaves privadas;
- CPF, CNPJ, SSN, EIN ou outros identificadores fiscais;
- números completos de contas bancárias ou de cartões;
- endereços, telefones e e-mails pessoais desnecessários.

Guarde credenciais em um cofre de segredos. Filtre os dados antes da importação e mantenha os documentos originais em armazenamento privado com acesso restrito. O gatilho de privacidade do banco detecta alguns formatos comuns, mas não substitui essa filtragem nem a revisão humana.

## Publicação deste modelo

Antes de tornar um repositório público, execute `scripts/privacy_check.sh`, revise manualmente todos os arquivos e confira também o histórico e os metadados do Git. Publique primeiro como repositório privado e só abra ao público depois da aprovação do responsável.
