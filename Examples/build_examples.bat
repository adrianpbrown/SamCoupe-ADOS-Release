@echo off
rem Build a bootable disk for each example: Examples\NAME\NAME.mgt from NAME\NAME.asm.
rem Each disk boots ADOS, which runs the example, and has ADOX on it (OPEN "ADOX").
rem ADOS and ADOX come from the release in Release\ (run build_release.bat first).

setlocal
cd /d "%~dp0.."

set MAJOR=
set MINOR=
for /f "tokens=3" %%v in ('findstr /b /c:"ADOS_VersionMajor:" ADOS.asm') do set MAJOR=%%v
for /f "tokens=3" %%v in ('findstr /b /c:"ADOS_VersionMinor:" ADOS.asm') do set MINOR=%%v
if "%MAJOR%"=="" goto noversion
if "%MINOR%"=="" goto noversion
set RELEASE=%CD%\Release\ADOS-%MAJOR%.%MINOR%
if not exist "%RELEASE%.bin" goto norelease
if not exist "%RELEASE%.mgt" goto norelease

set PYZ80=
for /d %%d in ("%USERPROFILE%\.vscode\extensions\simonowen.pyz80-*") do set PYZ80=%%d\lib\pyz80.py
if "%PYZ80%"=="" goto nopyz80

rem pyz80 names the boot file after the file it is given
copy /y "%RELEASE%.bin" "%TEMP%\ADOS" >nul
if errorlevel 1 goto failed

for /d %%e in (Examples\*) do (
    if exist "%%e\%%~nxe.asm" (
        echo Building %%~nxe ...
        pushd "%%e"
        python "%PYZ80%" --nozip -B "%TEMP%\ADOS" -o %%~nxe.mgt %%~nxe.asm
        if errorlevel 1 goto failed
        popd
        python Tools\add_to_mgt.py "%%e\%%~nxe.mgt" "%RELEASE%.mgt" ADOX
        if errorlevel 1 goto failed
    )
)
exit /b 0

:noversion
echo Could not read ADOS_VersionMajor / ADOS_VersionMinor from ADOS.asm
exit /b 1

:norelease
echo No release in Release\ - run build_release.bat first
exit /b 1

:nopyz80
echo pyz80 not found (install the pyz80 VS Code extension)
exit /b 1

:failed
echo BUILD FAILED
exit /b 1
