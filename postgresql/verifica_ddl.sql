-- Rode depois de subir o banco. Não faz parte da carga (fica fora do initdb).
-- 1) Todas as constraints (nome, tipo e definição, com ON DELETE nas FKs)
SELECT conrelid::regclass AS tabela, conname, contype, pg_get_constraintdef(oid) AS definicao
  FROM pg_constraint
 WHERE connamespace = 'public'::regnamespace
 ORDER BY 1, 3, 2;

-- 2) Constraints fora da convenção de nomes (deve retornar 0 linhas)
SELECT conrelid::regclass AS tabela, conname
  FROM pg_constraint
 WHERE connamespace = 'public'::regnamespace
   AND conname !~ '^(pk|uk|fk|ck)_';

-- 3) FKs sem ON DELETE explícito (deve retornar 0 linhas; 'a' = NO ACTION é o padrão implícito)
SELECT conrelid::regclass AS tabela, conname
  FROM pg_constraint
 WHERE connamespace = 'public'::regnamespace AND contype = 'f' AND confdeltype = 'a';
