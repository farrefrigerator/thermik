@echo off
rem Startet Thermik mit dem einfachen OpenGL-Renderer.
rem Fuer aeltere Laptops oder Onboard-Grafik, wenn Thermik.exe nicht startet oder ruckelt.
start "" "%~dp0Thermik.exe" --rendering-method gl_compatibility
