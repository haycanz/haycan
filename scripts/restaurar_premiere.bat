@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul

echo ================================================
echo   RESTAURAR CONFIGURACOES DO ADOBE PREMIERE PRO
echo ================================================
echo.
echo IMPORTANTE: instale o Premiere Pro ANTES de rodar
echo este script, de preferencia a MESMA VERSAO que voce
echo tinha antes de formatar. Abra e feche o Premiere uma
echo vez antes, para ele criar as pastas dele.
echo.

set "ORIGEM=%~dp0PR_Backup"
set "RC_OPCOES=/E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS"

if not exist "%ORIGEM%" (
    echo [ERRO] Pasta de backup "%ORIGEM%" nao encontrada.
    echo Coloque este .bat na mesma pasta que contem "PR_Backup"
    echo ^(a pasta gerada pelo backup_premiere.bat^).
    pause
    exit /b 1
)

net session >nul 2>&1
if errorlevel 1 (
    echo [AVISO] Este script NAO esta rodando como administrador.
    echo Plug-ins e LUTs em "Arquivos de Programas" podem falhar.
    echo Recomendado: feche, clique com o botao direito no .bat
    echo e escolha "Executar como administrador".
    echo.
)

echo Feche o Premiere Pro e o Media Encoder antes de continuar.
echo Isso ira SOBRESCREVER as configuracoes atuais do Premiere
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
REM 1. Restaurar perfil (preferencias, workspaces,
REM    atalhos, presets de efeitos)
REM ================================================
if exist "%ORIGEM%\Documentos_PremierePro" (
    echo [1/6] Restaurando perfil: preferencias, workspaces, atalhos e presets...
    robocopy "%ORIGEM%\Documentos_PremierePro" "%USERPROFILE%\Documents\Adobe\Premiere Pro" %RC_OPCOES%
) else (
    echo [AVISO] Backup do perfil nao encontrado.
)
echo.

REM ================================================
REM 2. Restaurar configuracoes do AppData
REM ================================================
if exist "%ORIGEM%\AppData_PremierePro" (
    echo [2/6] Restaurando configuracoes do AppData...
    robocopy "%ORIGEM%\AppData_PremierePro" "%APPDATA%\Adobe\Premiere Pro" %RC_OPCOES%
) else (
    echo [AVISO] Backup do AppData nao encontrado.
)
echo.

REM ================================================
REM 3. Restaurar MOGRTs, Essential Graphics, LUTs e
REM    ExportSettings
REM ================================================
echo [3/6] Restaurando MOGRTs, Essential Graphics, LUTs e ExportSettings...
if exist "%ORIGEM%\Common" (
    robocopy "%ORIGEM%\Common" "%APPDATA%\Adobe\Common" %RC_OPCOES%
) else (
    echo [AVISO] Backup de itens comuns nao encontrado.
)
echo.

REM ================================================
REM 4. Restaurar presets de exportacao (Media Encoder)
REM ================================================
if exist "%ORIGEM%\Documentos_MediaEncoder" (
    echo [4/6] Restaurando presets de exportacao do Media Encoder...
    robocopy "%ORIGEM%\Documentos_MediaEncoder" "%USERPROFILE%\Documents\Adobe\Adobe Media Encoder" %RC_OPCOES%
) else (
    echo [AVISO] Backup do Media Encoder nao encontrado.
)
echo.

REM ================================================
REM 5. Restaurar Plug-ins e LUTs, casando com as
REM    versoes do Premiere Pro ja instaladas neste PC
REM ================================================
echo [5/6] Restaurando Plug-ins e LUTs do Lumetri...
for /d %%V in ("%ProgramFiles%\Adobe\Adobe Premiere Pro*") do (
    set "VERSAO=%%~nxV"
    if exist "%ORIGEM%\!VERSAO!" (
        echo   Restaurando: !VERSAO!
        if exist "%ORIGEM%\!VERSAO!\PlugIns" (
            robocopy "%ORIGEM%\!VERSAO!\PlugIns" "%%V\PlugIns" %RC_OPCOES%
        )
        if exist "%ORIGEM%\!VERSAO!\Lumetri_LUTs" (
            robocopy "%ORIGEM%\!VERSAO!\Lumetri_LUTs" "%%V\Lumetri\LUTs" %RC_OPCOES%
        )
    ) else (
        echo   [AVISO] Nenhum backup encontrado para !VERSAO!.
    )
)
echo.

REM ================================================
REM 6. Restaurar extensoes CEP e plug-ins compartilhados
REM ================================================
echo [6/6] Restaurando extensoes e plug-ins compartilhados...
if exist "%ORIGEM%\CEP_extensions" (
    robocopy "%ORIGEM%\CEP_extensions" "%APPDATA%\Adobe\CEP\extensions" %RC_OPCOES%
)
if exist "%ORIGEM%\Common_MediaCore_Plugins" (
    robocopy "%ORIGEM%\Common_MediaCore_Plugins" "%ProgramFiles%\Common Files\Adobe\Plug-ins\7.0\MediaCore" %RC_OPCOES%
) else (
    echo [AVISO] Backup de plug-ins compartilhados nao encontrado.
)

echo.
echo ================================================
echo   RESTAURACAO CONCLUIDA^^!
echo.
echo   Abra o Premiere Pro e confira se workspaces,
echo   atalhos, presets, MOGRTs, LUTs e plugins voltaram.
echo   Se o Premiere perguntar sobre importar configuracoes
echo   de uma versao anterior, aceite.
echo   Plugins com licenca/ativacao (Red Giant, Boris FX
echo   etc) podem precisar ser reinstalados/reativados.
echo ================================================
pause
