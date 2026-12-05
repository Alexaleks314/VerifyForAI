@echo off
cd /d "%~dp0"
python -m uvicorn server:app --host localhost --port 8001
