@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul

echo ================================================
echo   RESTAURAR CONFIGURACOES DO ADOBE AFTER EFFECTS
echo ================================================
echo.
echo IMPORTANTE: instale o After Effects ANTES de rodar
echo este script, de preferencia a MESMA VERSAO que voce
echo tinha antes de formatar.
echo.

set "ORIGEM=%~dp0AE_Backup"

if not exist "%ORIGEM%" (
    echo [ERRO] Pasta de backup "%ORIGEM%" nao encontrada.
    echo Coloque este .bat na mesma pasta que contem "AE_Backup"
    echo ^(a pasta gerada pelo backup_ae.bat^).
    pause
    exit /b 1
)

echo Isso ira SOBRESCREVER as configuracoes atuais do After Effects
echo com as que estao no backup.
echo.
set /p CONFIRMA="Deseja continuar? (S/N): "
if /i not "%CONFIRMA%"=="S" (
    echo Operacao cancelada.
    pause
    exit /b 0
)
echo.

REM ================================================
REM 1. Restaurar preferencias, workspaces, atalhos
REM ================================================
if exist "%ORIGEM%\AppData_AfterEffects" (
    echo [1/4] Restaurando preferencias, workspaces e atalhos...
    robocopy "%ORIGEM%\AppData_AfterEffects" "%APPDATA%\Adobe\After Effects" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
) else (
    echo [AVISO] Backup de preferencias nao encontrado.
)
echo.

REM ================================================
REM 2. Restaurar Presets, Scripts e Plug-ins, casando
REM    com as versoes do After Effects ja instaladas
REM    neste PC.
REM ================================================
echo [2/4] Restaurando Presets, Scripts e Plug-ins...
for /d %%V in ("%ProgramFiles%\Adobe\Adobe After Effects*") do (
    set "VERSAO=%%~nxV"
    if exist "%ORIGEM%\!VERSAO!" (
        echo   Restaurando: !VERSAO!
        if exist "%ORIGEM%\!VERSAO!\Presets" (
            robocopy "%ORIGEM%\!VERSAO!\Presets" "%%V\Support Files\Presets" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
        )
        if exist "%ORIGEM%\!VERSAO!\Scripts" (
            robocopy "%ORIGEM%\!VERSAO!\Scripts" "%%V\Support Files\Scripts" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
        )
        if exist "%ORIGEM%\!VERSAO!\Plug-ins" (
            robocopy "%ORIGEM%\!VERSAO!\Plug-ins" "%%V\Support Files\Plug-ins" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
        )
    ) else (
        echo   [AVISO] Nenhum backup encontrado para !VERSAO!.
    )
)
echo.

REM ================================================
REM 3. Restaurar pasta de documentos
REM ================================================
echo [3/4] Restaurando pasta de documentos...
for /d %%D in ("%ORIGEM%\Documentos_*") do (
    set "PASTA_DOC=%%~nxD"
    set "NOME_REAL=!PASTA_DOC:Documentos_=!"
    echo   Restaurando: !NOME_REAL!
    robocopy "%%D" "%USERPROFILE%\Documents\Adobe\!NOME_REAL!" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
)
echo.

REM ================================================
REM 4. Restaurar plug-ins compartilhados
REM ================================================
echo [4/4] Restaurando plug-ins compartilhados...
if exist "%ORIGEM%\Common_MediaCore_Plugins" (
    robocopy "%ORIGEM%\Common_MediaCore_Plugins" "%ProgramFiles%\Common Files\Adobe\Plug-ins\7.0\MediaCore" /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS
) else (
    echo [AVISO] Backup de plug-ins compartilhados nao encontrado.
)

echo.
echo ================================================
echo   RESTAURACAO CONCLUIDA^^!
echo.
echo   Abra o After Effects e confira se presets,
echo   workspaces, scripts e plugins voltaram.
echo   Plugins com licenca/ativacao (Trapcode, Element 3D
echo   etc) podem precisar ser reinstalados/reativados.
echo ================================================
pause
