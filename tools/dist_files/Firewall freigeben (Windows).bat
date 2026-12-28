@echo off
rem Erlaubt Thermik, im privaten Netzwerk Verbindungen anzunehmen (Host und Spielsuche).
rem Braucht Administratorrechte, fragt einmal nach.
net session >nul 2>&1
if %errorlevel% neq 0 (
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)
netsh advfirewall firewall delete rule name="Thermik" >nul 2>&1
netsh advfirewall firewall add rule name="Thermik" dir=in action=allow program="%~dp0Thermik.exe" enable=yes profile=private,domain
netsh advfirewall firewall add rule name="Thermik" dir=in action=allow protocol=UDP localport=47010-47011 enable=yes profile=private,domain
echo.
echo Fertig. Thermik darf jetzt im privaten Netzwerk spielen.
echo Wichtig: Das WLAN/LAN muss in Windows als "Privates Netzwerk" eingestellt sein.
pause
