@echo off
cd /d "%~dp0"
if not exist .env.local (
 echo Missing .env.local. Configure database credentials first.
 exit /b 1
)
start "Tractopia API" cmd /k npm run api
start "Tractopia Website" cmd /k npm run dev -- --strictPort
