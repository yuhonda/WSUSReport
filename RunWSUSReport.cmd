@ECHO OFF
pushd "%~dp0"
chcp 65001 >NUL
echo Generate WSUS Report...
powershell -ExecutionPolicy Bypass -NoLogo -NoExit -Command "./New-WSUSReport.ps1"
GOTO END

:END
popd
