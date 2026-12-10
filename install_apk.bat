@echo off
echo ======================================================================
echo  VerbLive - Install Production Release APK to Android Device
echo ======================================================================
echo.

where adb >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] ADB is not in your system PATH.
    echo Please make sure Android platform-tools are installed and added to PATH,
    echo or run the command directly:
    echo   $env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe install -r build\app\outputs\flutter-apk\app-release.apk
    echo.
    pause
    exit /b 1
)

echo Checking for connected Android devices...
adb devices
echo.

echo Installing VerbLive Release APK...
adb install -r build\app\outputs\flutter-apk\app-release.apk

if %ERRORLEVEL% EQU 0 (
    echo.
    echo [SUCCESS] VerbLive APK installed successfully on your device!
    echo Launch "VerbLive" from your app drawer.
) else (
    echo.
    echo [FAILED] Installation encountered an error. Please ensure your device has:
    echo   1. USB Debugging enabled in Developer Options.
    echo   2. Authorized connection with this PC.
)

pause
