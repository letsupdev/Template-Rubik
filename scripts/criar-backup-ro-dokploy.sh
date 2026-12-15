#!/bin/sh
# CÓPIA ADAPTADA. A fonte da verdade é o repositório central letsupdev/migracao-dokploy,
# scripts/criar-backup-ro-dokploy.sh (commit 19bac27, 14/12/2026). Mudança de lógica vai primeiro lá
# e depois é copiada para cá; aqui muda só um comentário (sem as ferramentas de migração do central).
# Os caminhos docs/... e scripts/sql/... abaixo são do repositório central; o passo a passo do
# projeto novo está em docs/projeto-novo.md deste repositório.
#
# Cria (ou atualiza) os usuários só de leitura de cada banco, sem SSH: "backup_ro" (o Databasus)
# e, se CONSULTA_SENHA vier, "consulta" (o time). Roda na Application "usuarios-db" do projeto
# (imagem postgres:<versão mais nova>, rede dokploy-network), apagada depois de rodar:
# docs/11-comandos.md, seção 2, "Usuário backup_ro".
#
# Variáveis (aba Environment da Application, coladas pela pessoa):
#   BACKUP_RO_SENHA  senha do backup_ro (a mesma em todos os bancos desta rodada); vai para o cofre
#                    e para o cadastro de cada banco no Databasus
#   CONSULTA_SENHA   senha do consulta (opcional; vazia, o consulta não é criado nem mexido)
#   BANCO_1..BANCO_20  Internal Connection URL de cada banco (usuário administrador do Postgres
#                    do Dokploy). Linhas vazias são puladas.
#
# Idempotente: o CREATE ROLE só roda se o usuário não existir; as permissões e a senha são
# reaplicadas a cada execução. Mesmo SQL de scripts/sql/criar-usuario-backup.sql e
# criar-usuario-consulta.sql: pg_read_all_data (leitura em tudo, inclusive tabelas novas) e sessão
# só de leitura; o backup_ro tem BYPASSRLS (sem ele, tabelas com RLS saem vazias no dump) e o
# consulta, statement_timeout de 60 s.
set -u
: "${BACKUP_RO_SENHA:?defina BACKUP_RO_SENHA}"
CONSULTA_SENHA="${CONSULTA_SENHA:-}"

criar_backup_ro() {
  psql "$1" -X -q -v ON_ERROR_STOP=1 -v senha="$BACKUP_RO_SENHA" <<'SQL'
DO $$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'backup_ro') THEN
    CREATE ROLE backup_ro LOGIN;
  END IF;
END
$$;
GRANT pg_read_all_data TO backup_ro;
ALTER ROLE backup_ro BYPASSRLS;
ALTER ROLE backup_ro SET default_transaction_read_only = on;
ALTER ROLE backup_ro PASSWORD :'senha';
SQL
}

criar_consulta() {
  psql "$1" -X -q -v ON_ERROR_STOP=1 -v senha="$CONSULTA_SENHA" <<'SQL'
DO $$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'consulta') THEN
    CREATE ROLE consulta LOGIN;
  END IF;
END
$$;
GRANT pg_read_all_data TO consulta;
ALTER ROLE consulta SET default_transaction_read_only = on;
ALTER ROLE consulta SET statement_timeout = '60s';
ALTER ROLE consulta PASSWORD :'senha';
SQL
}

# Banco recém-criado pode ainda estar subindo: até 120 s por banco.
esperar_banco() {
  n=0
  until pg_isready -q -d "$1"; do
    n=$((n + 1))
    [ "$n" -ge 60 ] && return 1
    sleep 2
  done
}

falhas=0
feitos=0
i=1
while [ "$i" -le 20 ]; do
  eval "url=\${BANCO_$i:-}"
  i=$((i + 1))
  [ -z "$url" ] && continue
  host=$(printf '%s' "$url" | sed -E 's#^[a-z]+://[^@]*@([^:/?]+).*#\1#')
  if ! esperar_banco "$url"; then
    echo "[FALHA] $host (não aceitou conexão em 120 s)"
    falhas=$((falhas + 1))
    continue
  fi
  usuarios="backup_ro"
  ok=1
  criar_backup_ro "$url" || ok=0
  if [ -n "$CONSULTA_SENHA" ]; then
    usuarios="$usuarios e consulta"
    criar_consulta "$url" || ok=0
  fi
  if [ "$ok" -eq 1 ]; then
    echo "[ok] $host ($usuarios)"
    feitos=$((feitos + 1))
  else
    echo "[FALHA] $host ($usuarios)"
    falhas=$((falhas + 1))
  fi
done

echo "== FIM: $feitos banco(s) ok, $falhas falha(s) =="
[ "$falhas" -eq 0 ]
