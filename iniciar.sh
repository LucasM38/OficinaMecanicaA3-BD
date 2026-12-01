#!/usr/bin/env bash
# Sobe o banco (Docker) e abre a aplicação Java. Uso: ./iniciar.sh [teste | teste-concorrencia]
cd "$(dirname "$0")"
if command -v docker >/dev/null 2>&1; then
  docker compose up -d --wait db || { echo "[ERRO] Não consegui subir o banco. O Docker está rodando?"; exit 1; }
else
  echo "[AVISO] Docker não encontrado: assumindo um PostgreSQL já no ar em localhost:${PG_PORT:-5432}."
fi
exec ./app/executar.sh "$@"
