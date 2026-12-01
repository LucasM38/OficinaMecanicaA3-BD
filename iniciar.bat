@echo off
setlocal
cd /d "%~dp0"
where docker >nul 2>nul
if errorlevel 1 (
  echo [AVISO] Docker nao encontrado. Vou assumir um PostgreSQL ja no ar em localhost:5432.
) else (
  echo Subindo o banco ^(docker compose up -d --wait db^)...
  docker compose up -d --wait db
  if errorlevel 1 (
    echo [ERRO] Nao consegui subir o banco. Abra o Docker Desktop e tente de novo.
    pause
    exit /b 1
  )
)
call app\executar.bat %*
