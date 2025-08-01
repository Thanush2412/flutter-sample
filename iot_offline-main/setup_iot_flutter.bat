@echo off
setlocal enabledelayedexpansion

:: Project Configuration
set "project_name=iot_app"

:: UI Header
echo.
echo ╔══════════════════════════════════════════════════════════════════════════════╗
echo ║                         🚀 Flutter IoT App Creator 🚀                       ║
echo ╚══════════════════════════════════════════════════════════════════════════════╝
echo.

:: Find Flutter
echo 🔍 Locating Flutter...
where flutter >nul 2>&1
if errorlevel 1 (
    echo.
    echo ┌─────────────────────────────────────────────────────────────────────────────┐
    echo │ ❌ ERROR: Flutter not found in system PATH                                  │
    echo │                                                                             │
    echo │ 💡 Solutions:                                                               │
    echo │    1. Install Flutter: https://flutter.dev/docs/get-started/install       │
    echo │    2. Add Flutter to your system PATH                                      │
    echo │    3. Restart your command prompt after installation                       │
    echo └─────────────────────────────────────────────────────────────────────────────┘
    echo.
    pause
    exit /b 1
)

for /f "tokens=*" %%i in ('where flutter 2^>nul') do (
    set "flutter_path=%%i"
    goto :flutter_found
)

:flutter_found
echo ✅ Flutter found: !flutter_path!
echo.

:: Check if project exists
if exist "%project_name%" (
    echo.
    echo ┌─────────────────────────────────────────────────────────────────────────────┐
    echo │ ⚠️  WARNING: Project '%project_name%' already exists!                       │
    echo └─────────────────────────────────────────────────────────────────────────────┘
    echo.
    set /p "overwrite=   Do you want to overwrite it? (y/N): "
    if /i not "!overwrite!"=="y" (
        echo.
        echo ❌ Operation cancelled by user
        echo.
        pause
        exit /b 0
    )
    echo.
    echo 🗑️  Removing existing project...
    rmdir /s /q "%project_name%"
)

:: Create Flutter project
echo.
echo ┌─────────────────────────────────────────────────────────────────────────────┐
echo │ 🚀 Creating Flutter project: %project_name%                                 │
echo └─────────────────────────────────────────────────────────────────────────────┘
echo.

flutter create "%project_name%"
if errorlevel 1 (
    echo.
    echo ┌─────────────────────────────────────────────────────────────────────────────┐
    echo │ ❌ ERROR: Failed to create Flutter project                                  │
    echo │                                                                             │
    echo │ 💡 Common causes:                                                           │
    echo │    - Network connectivity issues                                            │
    echo │    - Insufficient disk space                                               │
    echo │    - Invalid project name                                                  │
    echo │    - Antivirus interference                                                │
    echo └─────────────────────────────────────────────────────────────────────────────┘
    echo.
    pause
    exit /b 1
)

:: Navigate to project directory
cd "%project_name%"

:: Remove default files
echo.
echo ┌─────────────────────────────────────────────────────────────────────────────┐
echo │ 🔄 Cleaning up default files...                                             │
echo └─────────────────────────────────────────────────────────────────────────────┘
echo.

if exist "lib" (
    echo    📁 Removing lib folder...
    rmdir /s /q "lib"
    if not exist "lib" (
        echo    ✅ lib folder removed successfully
    ) else (
        echo    ❌ Failed to remove lib folder
    )
)

if exist "pubspec.yaml" (
    echo    📄 Removing pubspec.yaml...
    del "pubspec.yaml"
    if not exist "pubspec.yaml" (
        echo    ✅ pubspec.yaml removed successfully
    ) else (
        echo    ❌ Failed to remove pubspec.yaml
    )
)

:: Success message and instructions
echo.
echo ╔══════════════════════════════════════════════════════════════════════════════╗
echo ║                           ✅ SUCCESS! PROJECT READY                          ║
echo ╚══════════════════════════════════════════════════════════════════════════════╝
echo.
echo ┌─────────────────────────────────────────────────────────────────────────────┐
echo │ 📂 Project Location: %cd%
echo └─────────────────────────────────────────────────────────────────────────────┘
echo.
echo ┌─────────────────────────────────────────────────────────────────────────────┐
echo │ 📋 NEXT STEPS:                                                              │
echo │                                                                             │
echo │ 1️⃣  Add your custom 'lib' folder to this directory                          │
echo │ 2️⃣  Add your custom 'pubspec.yaml' file to this directory                   │
echo │                                                                             │
echo │ 3️⃣  Then run the following commands:                                         │
echo │    ┌─────────────────────────────────────────────────────────────────────┐  │
echo │    │ flutter pub get                                                     │  │
echo │    └─────────────────────────────────────────────────────────────────────┘  │
echo │                                                                             │
echo │ 4️⃣  To run your app:                                                         │
echo │    ┌─────────────────────────────────────────────────────────────────────┐  │
echo │    │ flutter run                                                         │  │
echo │    └─────────────────────────────────────────────────────────────────────┘  │
echo └─────────────────────────────────────────────────────────────────────────────┘
echo.
echo ┌─────────────────────────────────────────────────────────────────────────────┐
echo │ 🛠️  USEFUL COMMANDS:                                                         │
echo │                                                                             │
echo │ flutter doctor          - Check Flutter installation                        │
echo │ flutter devices         - List available devices                           │
echo │ flutter clean           - Clean build cache                                │
echo │ flutter pub deps        - Show dependency tree                             │
echo └─────────────────────────────────────────────────────────────────────────────┘
echo.
echo ┌─────────────────────────────────────────────────────────────────────────────┐
echo │ 💡 TIP: Keep this command prompt open to run Flutter commands in this      │
echo │     directory, or navigate here using: cd "%cd%"           │
echo └─────────────────────────────────────────────────────────────────────────────┘
echo.
echo Press any key to exit...
pause >nul