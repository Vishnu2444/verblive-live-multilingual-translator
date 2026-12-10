@echo off
echo ======================================================================
echo  VerbLive - Windows Desktop Live Captions & Translation System
echo ======================================================================
echo.
echo Starting VerbLive Windows Audio Capture & Speech Engine...
echo.

set XDG_DATA_HOME=%CD%\backend\data\argos
set XDG_CONFIG_HOME=%CD%\backend\data\argos
set XDG_CACHE_HOME=%CD%\backend\data\argos

start "VerbLive AI Backend" cmd /k "python -m uvicorn backend.server:app --host 127.0.0.1 --port 8765"

timeout /t 3 >nul

echo Starting Floating Subtitle Overlay...
start "VerbLive HUD" cmd /k "python backend\desktop_overlay.py"

echo.
echo VerbLive is running!
echo - Web Dashboard: http://127.0.0.1:8765
echo - WebSocket Stream: ws://127.0.0.1:8765/ws/live
echo.
pause
