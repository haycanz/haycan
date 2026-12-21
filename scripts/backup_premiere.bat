@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul

echo ===============================================
echo   BACKUP DE CONFIGURACOES DO ADOBE PREMIERE PRO
echo ===============================================
echo.
echo Isso ira copiar: perfil (preferencias, workspaces,
echo atalhos de teclado, presets de efeitos), templates
echo de Motion Graphics, LUTs, presets de exportacao,
echo extensoes e plug-ins.
echo.

set "DESTINO=%~dp0PR_Backup"
if not exist "%DESTINO%" mkdir "%DESTINO%"

set "RC_OPCOES=/E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS"

echo Backup sera salvo em: %DESTINO%
echo.

REM ================================================
REM 1. Perfil do usuario: preferencias, workspaces,
REM    atalhos de teclado e presets de efeitos
REM    (ficam em Documentos\Adobe\Premiere Pro\<versao>)
REM ================================================
set "ORIGEM_DOCS=%USERPROFILE%\Documents\Adobe\Premiere Pro"
if exist "%ORIGEM_DOCS%" (
    echo [1/6] Copiando perfil: preferencias, workspaces, atalhos e presets de efeitos...
    robocopy "%ORIGEM_DOCS%" "%DESTINO%\Documentos_PremierePro" %RC_OPCOES% /XD AMERequestDB "Adobe Premiere Pro Video Previews" "Adobe Premiere Pro Audio Previews" /XF *.log
) else (
    echo [AVISO] Pasta Documentos\Adobe\Premiere Pro nao encontrada.
)
echo.

REM ================================================
REM 2. Configuracoes do AppData
REM    (%APPDATA%\Adobe\Premiere Pro\<versao>)
REM ================================================
set "ORIGEM_APPDATA=%APPDATA%\Adobe\Premiere Pro"
if exist "%ORIGEM_APPDATA%" (
    echo [2/6] Copiando configuracoes do AppData...
    robocopy "%ORIGEM_APPDATA%" "%DESTINO%\AppData_PremierePro" %RC_OPCOES% /XD Logs logs SystemCompatibilityReport /XF *.log
) else (
    echo [AVISO] Pasta de configuracoes do AppData nao encontrada.
)
echo.

REM ================================================
REM 3. Itens comuns da Adobe: Motion Graphics Templates
REM    (.mogrt), Essential Graphics, LUTs do usuario e
REM    configuracoes de exportacao.
REM    (NAO copia Media Cache, que e so cache)
REM ================================================
echo [3/6] Copiando MOGRTs, Essential Graphics, LUTs e ExportSettings...
for %%P in ("Motion Graphics Templates" "Essential Graphics" "LUTs" "ExportSettings") do (
    if exist "%APPDATA%\Adobe\Common\%%~P" (
        echo   - %%~P
        robocopy "%APPDATA%\Adobe\Common\%%~P" "%DESTINO%\Common\%%~P" %RC_OPCOES%
    )
)
echo.

REM ================================================
REM 4. Presets de exportacao (ficam na pasta do
REM    Adobe Media Encoder, usados pelo Premiere)
REM ================================================
set "ORIGEM_AME=%USERPROFILE%\Documents\Adobe\Adobe Media Encoder"
if exist "%ORIGEM_AME%" (
    echo [4/6] Copiando presets de exportacao do Media Encoder...
    robocopy "%ORIGEM_AME%" "%DESTINO%\Documentos_MediaEncoder" %RC_OPCOES% /XF *.log
) else (
    echo [AVISO] Pasta do Adobe Media Encoder nao encontrada.
)
echo.

REM ================================================
REM 5. Plug-ins e LUTs de cada versao instalada
REM    (Program Files\Adobe\Adobe Premiere Pro <versao>)
REM ================================================
echo [5/6] Procurando instalacoes do Premiere Pro...
for /d %%V in ("%ProgramFiles%\Adobe\Adobe Premiere Pro*") do (
    set "VERSAO=%%~nxV"
    echo   Encontrada instalacao: !VERSAO!

    if exist "%%V\PlugIns" (
        echo     - Copiando Plug-ins...
        robocopy "%%V\PlugIns" "%DESTINO%\!VERSAO!\PlugIns" %RC_OPCOES%
    )
    if exist "%%V\Lumetri\LUTs" (
        echo     - Copiando LUTs do Lumetri...
        robocopy "%%V\Lumetri\LUTs" "%DESTINO%\!VERSAO!\Lumetri_LUTs" %RC_OPCOES%
    )
)
echo.

REM ================================================
REM 6. Extensoes (paineis CEP) e plug-ins compartilhados
REM    da Adobe (usados por Premiere, After, Media Encoder)
REM ================================================
echo [6/6] Copiando extensoes e plug-ins compartilhados...
if exist "%APPDATA%\Adobe\CEP\extensions" (
    echo   - Extensoes CEP do usuario
    robocopy "%APPDATA%\Adobe\CEP\extensions" "%DESTINO%\CEP_extensions" %RC_OPCOES%
)
set "COMMON_PLUGINS=%ProgramFiles%\Common Files\Adobe\Plug-ins\7.0\MediaCore"
if exist "%COMMON_PLUGINS%" (
    echo   - Plug-ins MediaCore compartilhados
    robocopy "%COMMON_PLUGINS%" "%DESTINO%\Common_MediaCore_Plugins" %RC_OPCOES%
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
echo   pagos (Red Giant, Boris FX, FilmConvert etc), pois
echo   eles costumam precisar ser reativados depois.
echo ===============================================
pause
