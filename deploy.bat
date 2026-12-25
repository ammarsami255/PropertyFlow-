
@echo off
setlocal
title Flutter Firebase Deployment

:MENU
cls
echo ==========================================
echo       FLUTTER FIREBASE DEPLOYMENT
echo ==========================================
echo.
echo  [1] Deploy Hosting Only
echo  [2] Deploy Firestore Rules Only
echo  [3] Deploy Hosting + Firestore Rules
echo  [4] Deploy Firebase Functions Only
echo  [5] Deploy Everything
echo  [6] Build Flutter Web Only
echo  [0] Exit
echo.
set /p choice="Select an option: "

if "%choice%"=="1" goto HOSTING
if "%choice%"=="2" goto RULES
if "%choice%"=="3" goto BOTH
if "%choice%"=="4" goto FUNCTIONS
if "%choice%"=="5" goto ALL
if "%choice%"=="6" goto BUILD
if "%choice%"=="0" exit
goto MENU

:BUILD
echo.
echo Building Flutter Web...
call flutter build web --release
goto RESULT

:HOSTING
echo.
echo Building Flutter Web...
call flutter build web --release
if errorlevel 1 goto FAILED
echo.
echo Deploying Hosting...
call firebase deploy --only hosting
goto RESULT

:RULES
echo.
echo Deploying Firestore Rules...
call firebase deploy --only firestore:rules
goto RESULT

:BOTH
echo.
echo Building Flutter Web...
call flutter build web --release
if errorlevel 1 goto FAILED
echo.
echo Deploying Hosting + Firestore Rules...
call firebase deploy --only hosting,firestore:rules
goto RESULT

:FUNCTIONS
echo.
echo Deploying Functions...
call firebase deploy --only functions
goto RESULT

:ALL
echo.
echo Building Flutter Web...
call flutter build web --release
if errorlevel 1 goto FAILED
echo.
echo Deploying Everything...
call firebase deploy
goto RESULT

:FAILED
echo.
echo [ERROR] Operation failed!
pause
goto MENU

:RESULT
if errorlevel 1 (
    echo.
    echo [ERROR] Deployment failed!
) else (
    echo.
    echo [SUCCESS] Operation completed!
)
echo.
pause
goto MENU
