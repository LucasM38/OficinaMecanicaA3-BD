@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
echo ============================================
echo   Oficina Mecanica - aplicacao Java
echo ============================================

where javac >nul 2>nul
if errorlevel 1 (
  echo [ERRO] O comando javac nao foi encontrado.
  echo        Instale o JDK 17 ou superior ^(nao basta o JRE^) e abra um novo terminal.
  pause
  exit /b 1
)

if not exist out mkdir out
echo Compilando...
javac -encoding UTF-8 -cp "lib\postgresql-42.7.2.jar" -d out src\oficina\Main.java src\oficina\ConsoleApp.java src\oficina\OficinaApp.java src\oficina\OficinaRepositorio.java src\oficina\TesteRegras.java src\oficina\UiSmoke.java
if errorlevel 1 (
  echo [ERRO] Falha na compilacao.
  pause
  exit /b 1
)

echo Iniciando... as caixas de dialogo abrem a frente; se nao aparecerem, olhe a barra de tarefas.
java -cp "lib\postgresql-42.7.2.jar;out" oficina.Main %*
if errorlevel 1 echo [ERRO] A aplicacao terminou com erro. Veja as mensagens acima.
pause
