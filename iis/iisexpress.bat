@echo off
title IIS Express - ASP.NET Framework 4.8

"C:\Program Files\IIS Express\iisexpress.exe" ^
 /config:"D:\applicationhost.config" ^
 /site:"Demo" ^
 /trace:error

pause