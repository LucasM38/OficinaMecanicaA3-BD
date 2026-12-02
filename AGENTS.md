# AGENTS.md — memória do projeto para o agente de IA

## Projeto
Oficina Mecânica — Projeto Integrador A3 de Banco de Dados. Sistema de uso interno da oficina (atendente e mecânicos): clientes, veículos, mecânicos, catálogo de serviços e peças, e ordens de serviço (OS) com estoque, garantia e regras de negócio **dentro do banco**.

## SGBD e linguagem (declarados)
- **SGBD: PostgreSQL 17** (imagem `postgres:17`). Dialeto PostgreSQL / PL/pgSQL. Nada de `VARCHAR2`, `NUMBER`, `DUAL`, `NVL` ou `MERGE` de Oracle.
- **Linguagem da aplicação: Java 21 (JDBC)**, pasta `app/`, driver `postgresql-42.7.2.jar`.
- Tudo roda pelo Docker. Quem avalia só instala o Docker.

## Comandos
```bash
docker compose up -d --wait        # banco com esquema, dados, procedures e índices
docker compose run --rm testes     # verificação automatizada (Java): 45 verificações
docker compose run --rm app        # menu em modo texto
docker compose down -v             # recria do zero (os testes gravam dados)
```

## Estrutura
- `postgresql/01_ddl.sql`, `02_inserts.sql`, `03_consultas.sql`, `04_indices.sql`, `verifica_ddl.sql`
- `postgresql/procedures/procedures.sql` (trigger + 6 procedures) e `testes_procedures.sql` (25 testes em SQL)
- `postgresql/performance/medir_indices.sql` e `explain_antes_depois.txt`
- `app/` (Java), `der/` (PlantUML, Mermaid, PNG), `docs/prints/`, `docker-compose.yml`
- Ordem de carga no compose: 01_ddl → 02_inserts → procedures → 04_indices (o seed vem antes do trigger de propósito).

## Regras de negócio (RN)
RN-01 garantia de 90 dias (retorno cobrado 0,00) · RN-02 estoque de peça nunca negativo (trigger + CHECK) · RN-03 máximo de 3 OS em execução por mecânico · RN-04 10% de desconto na mão de obra para cliente com 5 ou mais OS concluídas · RN-05 OS só conclui com pelo menos 1 serviço; cancelada devolve as peças.

## Convenções
- Constraints nomeadas: `pk_`, `uk_`, `fk_`, `ck_`. `ON DELETE` explícito em toda FK.
- Erros de negócio nas procedures: `RAISE EXCEPTION ... USING ERRCODE = 'BL001'` (regra violada) ou `'BL002'` (estoque insuficiente). A aplicação lê o SQLSTATE.
- Procedures **não fazem COMMIT**: quem chama controla a transação.
- Aplicação: sempre bind (`?`), nunca SQL por concatenação; `commit` ou `rollback` por operação.
- Dados de exemplo fictícios; datas relativas a `CURRENT_DATE`.

## Regras para o agente
1. **SQL escrito pelo agente só vale depois de executado no PostgreSQL** pelo grupo. O agente não executa o banco do grupo.
2. Nunca inventar tempos ou planos: o `EXPLAIN` do README é texto colado de execução do grupo.
3. `DROP`, `TRUNCATE` e `DELETE`/`UPDATE` sem `WHERE` só aparecem nos scripts de laboratório (`01_ddl.sql`, `02_inserts.sql`, `performance/medir_indices.sql`), revisados pelo grupo, e nunca contra outro banco que não seja o do laboratório.
4. Nenhum dado pessoal real (CPF, e-mail, telefone), credencial ou chave de API em prompts, dados de teste ou no Git. As senhas do `docker-compose.yml` são **de laboratório**.
5. `git push` e a publicação são do grupo (negado no `opencode.json`). O agente propõe, a equipe decide.
6. Antes de entregar: conferir README × arquivos × compose (nomes de arquivos e números citados).
