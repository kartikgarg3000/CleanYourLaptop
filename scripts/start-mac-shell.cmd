@echo off
REM CleanYourLaptop - start MacDock after sign-in (survives reboot until restore.ps1)
set "MACDOCK=%LOCALAPPDATA%\MacDock\bin\MacDock.exe"
if not exist "%MACDOCK%" exit /b 0
timeout /t 12 /nobreak >nul
start "" "%MACDOCK%"
exit /b 0
