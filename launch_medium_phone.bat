@echo off
echo ====================================================
echo Starting Medium Phone Android Emulator (Standalone)
echo ====================================================
start "" "%LOCALAPPDATA%\Android\Sdk\emulator\emulator.exe" -avd medium_phone -gpu host
echo Emulator process started!
