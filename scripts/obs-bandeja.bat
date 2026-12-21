@echo off
chcp 65001 >nul
title OBS - iniciar com o Windows na bandeja
rem O obs64.exe esta marcado "Executar como administrador"; a tarefa de logon precisa ser criada como admin.
net session >nul 2>&1 || (powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs" & exit /b)
powershell -NoProfile -ExecutionPolicy Bypass -Command "$p = (Get-Content -LiteralPath '%~f0' -Raw -Encoding UTF8) -split ('#==' + 'PS==#'); Invoke-Expression $p[1]"
echo.
pause
exit /b

#==PS==#
$ErrorActionPreference = 'Stop'

# ---------- 1. Localizar o OBS ----------
$obsDir = $null
try { $obsDir = (Get-ItemProperty 'HKLM:\SOFTWARE\OBS Studio').'(default)' } catch {}
if (-not $obsDir) { $obsDir = Join-Path $env:ProgramFiles 'obs-studio' }
$binDir = Join-Path $obsDir 'bin\64bit'
$obsExe = Join-Path $binDir 'obs64.exe'
if (-not (Test-Path -LiteralPath $obsExe)) {
    Write-Host "[ERRO] obs64.exe nao encontrado em: $obsExe" -ForegroundColor Red
    return
}
Write-Host "OBS encontrado: $obsExe" -ForegroundColor Green

# ---------- 2. O OBS precisa estar fechado (ele regrava as configs ao sair) ----------
while (Get-Process -Name obs64 -ErrorAction SilentlyContinue) {
    Write-Host "O OBS esta aberto. Feche o OBS (Arquivo > Sair) e pressione Enter..." -ForegroundColor Yellow
    [void](Read-Host)
}

# ---------- 3. Ativar as opcoes de bandeja nas configuracoes do OBS ----------
$cfgDir = Join-Path $env:APPDATA 'obs-studio'
$ini = Join-Path $cfgDir 'user.ini'              # OBS 31+
if (-not (Test-Path -LiteralPath $ini)) { $ini = Join-Path $cfgDir 'global.ini' }  # versoes antigas

function Set-IniValue([string]$Path, [string]$Section, [string]$Key, [string]$Value) {
    $raw = ''
    if (Test-Path -LiteralPath $Path) { $raw = [IO.File]::ReadAllText($Path) }
    $nl = if ($raw -match "`r`n") { "`r`n" } else { "`n" }
    $lines = New-Object System.Collections.Generic.List[string]
    if ($raw.Length) { $raw.TrimEnd("`r", "`n") -split "`r?`n" | ForEach-Object { $lines.Add($_) } }

    $start = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim() -eq "[$Section]") { $start = $i; break } }
    if ($start -lt 0) {
        if ($lines.Count) { $lines.Add('') }
        $lines.Add("[$Section]"); $lines.Add("$Key=$Value")
    } else {
        $end = $lines.Count
        for ($i = $start + 1; $i -lt $lines.Count; $i++) { if ($lines[$i].TrimStart().StartsWith('[')) { $end = $i; break } }
        $found = $false
        for ($i = $start + 1; $i -lt $end; $i++) {
            if ($lines[$i] -match "^\s*$([regex]::Escape($Key))\s*=") { $lines[$i] = "$Key=$Value"; $found = $true; break }
        }
        if (-not $found) {
            $ins = $end
            while ($ins -gt $start + 1 -and $lines[$ins - 1].Trim() -eq '') { $ins-- }
            $lines.Insert($ins, "$Key=$Value")
        }
    }
    [IO.File]::WriteAllText($Path, (($lines -join $nl) + $nl), (New-Object System.Text.UTF8Encoding($false)))
}

New-Item -ItemType Directory -Force -Path $cfgDir | Out-Null
if (Test-Path -LiteralPath $ini) { Copy-Item -LiteralPath $ini -Destination "$ini.bak" -Force }

Set-IniValue $ini 'BasicWindow' 'SysTrayEnabled'        'true'   # Ativar icone na bandeja
Set-IniValue $ini 'BasicWindow' 'SysTrayWhenStarted'    'true'   # Minimizar para a bandeja ao iniciar
Set-IniValue $ini 'BasicWindow' 'SysTrayMinimizeToTray' 'true'   # Sempre minimizar para a bandeja em vez da barra de tarefas
Write-Host "Configuracoes de bandeja ativadas em: $ini (backup: $ini.bak)" -ForegroundColor Green

# ---------- 4. Tarefa agendada no logon (elevada) ----------
# O Windows ignora a pasta Inicializar para programas marcados "Executar como administrador",
# por isso usamos uma tarefa com privilegios mais altos (abre elevado sem pedir UAC).
$obsArgs = '--minimize-to-tray --startreplaybuffer --disable-shutdown-check'
$user = (Get-CimInstance Win32_ComputerSystem).UserName   # usuario logado (mesmo rodando como admin)
$oldLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'OBS Studio (bandeja).lnk'
if (Test-Path -LiteralPath $oldLnk) { Remove-Item -LiteralPath $oldLnk -Force }
$a  = New-ScheduledTaskAction -Execute $obsExe -Argument $obsArgs -WorkingDirectory $binDir
$t  = New-ScheduledTaskTrigger -AtLogOn -User $user
$t.Delay = 'PT15S'
$st = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
$pr = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskName 'OBS Studio (bandeja)' -Action $a -Trigger $t -Settings $st -Principal $pr -Force | Out-Null
Write-Host "Tarefa de logon criada: 'OBS Studio (bandeja)'" -ForegroundColor Green

# ---------- 5. Atalhos do OBS (Area de Trabalho / Menu Iniciar) ----------
$sh = New-Object -ComObject WScript.Shell
foreach ($f in "$env:PUBLIC\Desktop\OBS Studio.lnk", "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\OBS Studio.lnk") {
    if (Test-Path -LiteralPath $f) {
        $lnk = $sh.CreateShortcut($f); $lnk.Arguments = $obsArgs; $lnk.WindowStyle = 7; $lnk.Save()
        Write-Host "Atalho ajustado: $f" -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "Pronto! O OBS abre com o Windows (e pelos atalhos) minimizado e com o Replay Buffer ativo." -ForegroundColor Cyan
Write-Host "Para desfazer: Agendador de Tarefas > 'OBS Studio (bandeja)' > Excluir." -ForegroundColor DarkGray
