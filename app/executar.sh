#!/usr/bin/env bash
# Compila e roda a Main. Uso: ./executar.sh [teste | teste-concorrencia]   (sem argumentos abre a aplicação)
cd "$(dirname "$0")"
JAR=lib/postgresql-42.7.2.jar
mkdir -p out
javac -encoding UTF-8 -cp "$JAR" -d out src/oficina/*.java || exit 1
exec java -cp "$JAR:out" oficina.Main "$@"
