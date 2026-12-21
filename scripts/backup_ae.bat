@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul

echo ===============================================
echo   BACKUP DE CONFIGURACOES DO ADOBE AFTER EFFECTS
echo ===============================================
echo.
echo Isso ira copiar: preferencias, workspaces, atalhos de
echo teclado, presets do usuario, scripts e plug-ins.
echo.

set "DESTINO=%~dp0AE_Backup"
if not exist "%DESTINO%" mkdir "%DESTINO%"

echo Backup sera salvo em: %DESTINO%
echo.

REM ================================================
REM 1. Preferencias, workspaces, atalhos de teclado
REM    (ficam em %APPDATA%\Adobe\After Effects\<versao>)
REM ================================================
set "ORIGEM_APPDATA=%APPDATA%\Adobe\After Effects"
if exist "%ORIGEM_APPDATA%" (
    echo [1/4] Copiando preferencias, workspaces e atalhos...
    robocopy "%ORIGEM_APPDATA%" "%DESTINO%\AppData_AfterEffects" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
) else (
    echo [AVISO] Pasta de configuracoes do AppData nao encontrada.
)
echo.

REM ================================================
REM 2. Presets, Scripts e Plug-ins de cada versao instalada
REM    (Program Files\Adobe\Adobe After Effects <versao>)
REM ================================================
echo [2/4] Procurando instalacoes do After Effects...
for /d %%V in ("%ProgramFiles%\Adobe\Adobe After Effects*") do (
    set "VERSAO=%%~nxV"
    echo   Encontrada instalacao: !VERSAO!

    if exist "%%V\Support Files\Presets" (
        echo     - Copiando Presets...
        robocopy "%%V\Support Files\Presets" "%DESTINO%\!VERSAO!\Presets" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
    )
    if exist "%%V\Support Files\Scripts" (
        echo     - Copiando Scripts...
        robocopy "%%V\Support Files\Scripts" "%DESTINO%\!VERSAO!\Scripts" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
    )
    if exist "%%V\Support Files\Plug-ins" (
        echo     - Copiando Plug-ins...
        robocopy "%%V\Support Files\Plug-ins" "%DESTINO%\!VERSAO!\Plug-ins" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
    )
)
echo.

REM ================================================
REM 3. Pasta de documentos (versoes recentes guardam
REM    presets do usuario e afins aqui tambem)
REM ================================================
echo [3/4] Copiando pasta de documentos do usuario...
for /d %%D in ("%USERPROFILE%\Documents\Adobe\After Effects*") do (
    set "VERSAO_DOC=%%~nxD"
    echo   Copiando: !VERSAO_DOC!
    robocopy "%%D" "%DESTINO%\Documentos_!VERSAO_DOC!" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
)
echo.

REM ================================================
REM 4. Plug-ins compartilhados da Adobe (usados por
REM    varios apps, ex: alguns plugins de video/audio)
REM ================================================
echo [4/4] Copiando plug-ins compartilhados...
set "COMMON_PLUGINS=%ProgramFiles%\Common Files\Adobe\Plug-ins\7.0\MediaCore"
if exist "%COMMON_PLUGINS%" (
    robocopy "%COMMON_PLUGINS%" "%DESTINO%\Common_MediaCore_Plugins" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
) else (
    echo [AVISO] Pasta de plug-ins compartilhados nao encontrada.
)

echo.
echo ===============================================
echo   BACKUP CONCLUIDO^^!
echo.
echo   Pasta gerada: %DESTINO%
echo.
echo   IMPORTANTE: copie essa pasta inteira para um
echo   pen drive, HD externo ou nuvem ANTES de formatar.
echo   Guarde tambem os instaladores/serials de plugins
echo   pagos (Trapcode, Element 3D, etc), pois eles
echo   costumam precisar ser reativados depois.
echo ===============================================
pause
