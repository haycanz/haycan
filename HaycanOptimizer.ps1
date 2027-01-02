<#
    Haycan - detecta processador, placa-mãe e placa de vídeo, baixa e instala
    os drivers oficiais (NVIDIA / AMD / Intel / Windows Update), os programas escolhidos (via winget)
    e aplica presets (Winhance e perfil NVIDIA do Counter-Strike 2) e o debloat do Windows.
    Abra pelo "Haycan.exe" (ou "Iniciar.bat") (pede permissão de administrador).
#>
param([int]$TesteFecharEm = 0, [string]$TestePagina = '', [string]$TesteCaptura = '', [string]$HaycanExe = '')

$ErrorActionPreference = 'Stop'
# Versão do programa: o build.ps1 usa este número no Haycan.exe e a release do GitHub deve ter a mesma tag (ex.: v1.1.0)
$AppVersion = '1.4.2'
$AppRepo    = 'haycanz/haycan'

# ---------------------------------------------------------------- administrador
$principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$PSCommandPath`""
    exit
}

try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# ---------------------------------------------------------------- janela de aviso (no visual do programa)
[xml]$MsgXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="460" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="NoResize" WindowStartupLocation="CenterOwner" ShowInTaskbar="False"
        FontFamily="Segoe UI Variable Text, Segoe UI" Foreground="#F5F5F5" UseLayoutRounding="True">
  <Window.Resources>
    <Style x:Key="MBtn" TargetType="Button">
      <Setter Property="Foreground" Value="#F5F5F5"/>
      <Setter Property="Background" Value="#262626"/>
      <Setter Property="Padding" Value="18,8"/>
      <Setter Property="MinWidth" Value="88"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.82"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.65"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="MPrimary" TargetType="Button" BasedOn="{StaticResource MBtn}">
      <Setter Property="Background" Value="#4F8CFF"/>
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
  </Window.Resources>
  <Border Background="#111111" CornerRadius="14" BorderBrush="#2E2E2E" BorderThickness="1" Margin="14" Padding="22,20">
    <Border.Effect><DropShadowEffect BlurRadius="24" ShadowDepth="0" Opacity="0.6" Color="Black"/></Border.Effect>
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Border x:Name="MIconBg" Width="38" Height="38" CornerRadius="19" VerticalAlignment="Top" Margin="0,0,16,0">
        <TextBlock x:Name="MIcon" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="17" HorizontalAlignment="Center" VerticalAlignment="Center"/>
      </Border>
      <StackPanel Grid.Column="1">
        <TextBlock x:Name="MTitle" FontSize="16" FontWeight="SemiBold" TextWrapping="Wrap" Margin="0,8,0,0"/>
        <TextBlock x:Name="MText" Foreground="#A9A9A9" FontSize="13" TextWrapping="Wrap" Margin="0,8,0,0" LineHeight="19"/>
        <StackPanel x:Name="MButtons" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,22,0,0"/>
      </StackPanel>
    </Grid>
  </Border>
</Window>
'@
# Mesmo uso do MessageBox do Windows: devolve 'OK', 'Cancel', 'Yes' ou 'No'
function Show-Message($Text, $Title = 'Haycan', $Buttons = 'OK', $Icon = 'Information') {
    $w = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $MsgXaml))
    $w.FontFamily = $UiFont
    $owner = Get-Variable -Name win -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    if ($owner -and $owner.IsVisible) { $w.Owner = $owner } else { $w.WindowStartupLocation = 'CenterScreen'; $w.Topmost = $true }
    $w.Title = [string]$Title
    $w.FindName('MTitle').Text = [string]$Title
    $w.FindName('MText').Text = [string]$Text
    $ic = switch ([string]$Icon) {
        'Question' { @([char]0xE9CE, '#4F8CFF', '#262626') }
        'Warning'  { @([char]0xE7BA, '#F5B451', '#3A2A10') }
        'Error'    { @([char]0xEA39, '#F87171', '#3A1618') }
        default    { @([char]0xE946, '#4F8CFF', '#262626') }
    }
    $w.FindName('MIcon').Text = [string]$ic[0]; $w.FindName('MIcon').Foreground = $ic[1]; $w.FindName('MIconBg').Background = $ic[2]
    $all = @{
        OKCancel    = @(@('Cancelar', 'Cancel'), @('OK', 'OK'))
        YesNo       = @(@('Não', 'No'), @('Sim', 'Yes'))
        YesNoCancel = @(@('Cancelar', 'Cancel'), @('Não', 'No'), @('Sim', 'Yes'))
        OK          = @(, @('OK', 'OK'))
    }
    $key = [string]$Buttons; if (-not $all.ContainsKey($key)) { $key = 'OK' }
    $defs = $all[$key]   # atribuição direta: o PowerShell não desmonta a lista de um item só
    $script:MsgResult = $(if ($defs.Count -gt 1) { $defs[0][1] } else { 'OK' })   # Esc ou fechar = cancelar/não
    $panel = $w.FindName('MButtons')
    for ($i = 0; $i -lt $defs.Count; $i++) {
        $b = New-Object Windows.Controls.Button
        $last = $i -eq $defs.Count - 1
        $b.Content = $defs[$i][0]; $b.Tag = $defs[$i][1]
        $b.Style = $w.FindResource($(if ($last) { 'MPrimary' } else { 'MBtn' }))
        if (-not $last) { $b.Margin = '0,0,8,0' }
        if ($last) { $b.IsDefault = $true }
        if ($i -eq 0) { $b.IsCancel = $true }
        $b.Add_Click({ param($s) $script:MsgResult = $s.Tag; [Windows.Window]::GetWindow($s).Close() })
        [void]$panel.Children.Add($b)
    }
    $w.Add_MouseLeftButtonDown({ param($s) try { $s.DragMove() } catch {} })
    $w.Add_ContentRendered({ param($s) $p = $s.FindName('MButtons'); [void]$p.Children[$p.Children.Count - 1].Focus() })
    [void]$w.ShowDialog()
    $script:MsgResult
}

$Root      = $PSScriptRoot
$IconDir   = Join-Path $Root 'icons'
$PresetDir = Join-Path $Root 'presets'
# Plus Jakarta Sans (licença OFL) vem na pasta fonts; sem ela, usa a fonte do Windows
$FontDir   = Join-Path $Root 'fonts'
$UiFont    = New-Object Windows.Media.FontFamily($(if (Test-Path -LiteralPath $FontDir) { "$((New-Object Uri("$FontDir\")).AbsoluteUri)#Plus Jakarta Sans, Segoe UI" } else { 'Segoe UI Variable Text, Segoe UI' }))
$PluginRoot  = Join-Path $Root 'plugins'
$PluginDir   = Join-Path $PluginRoot 'premiere'
$AePluginDir = Join-Path $PluginRoot 'aftereffects'

# ---------------------------------------------------------------- funções compartilhadas (janela e instalador)
$Common = {
    $UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    function Get-WebText([string]$Url) {
        $ProgressPreference = 'SilentlyContinue'
        (Invoke-WebRequest -Uri $Url -UseBasicParsing -Headers @{ 'User-Agent' = $UA } -TimeoutSec 30).Content
    }

    # Driver mais recente da NVIDIA para o ID exato da placa (API oficial da NVIDIA)
    function Get-NvidiaDriverInfo([string]$DevId) {
        $q = [ordered]@{
            dIDa = @("$($DevId)_10DE"); osC = '10.0'; osB = "$([Environment]::OSVersion.Version.Build)"
            is6 = '1'; lg = '1033'; iLp = '0'; isDCH = '1'; sGC = '0'; sTP = '0'; sGFE = '0'
        } | ConvertTo-Json -Compress
        $url = 'https://gfwsl.geforce.com/nvidia_web_services/controller.gfeclientcontent.NG.php/' +
               'com.nvidia.services.GFEClientContent_NG.getDispDrvrByDevid/' + [uri]::EscapeDataString($q)
        $a = ((Get-WebText $url) | ConvertFrom-Json).DriverAttributes
        if (-not $a -or -not $a.Version) { return $null }
        $dl = if ($a.DownloadURLAdmin) { $a.DownloadURLAdmin } else { $a.DownloadURL }
        [pscustomobject]@{ Version = "$($a.Version)"; Url = $dl }
    }

    function Get-NvidiaAppUrl {
        $m = [regex]::Match((Get-WebText 'https://www.nvidia.com/en-us/software/nvidia-app/'), 'https://[^"''\s]+NVIDIA_app_v[\d\.]+_x64\.exe')
        if ($m.Success) { $m.Value } else { $null }
    }

    # O pacote de chipset da AMD é o mesmo para AM4 e AM5
    function Get-AmdChipsetUrl {
        foreach ($p in 'https://www.amd.com/en/support/downloads/drivers.html/chipsets/am5/x670e.html',
                       'https://www.amd.com/en/support/downloads/drivers.html/chipsets/am4/x570.html') {
            try {
                $m = [regex]::Match((Get-WebText $p), 'https://drivers\.amd\.com/drivers/amd_chipset_software_[\d\.]+\.exe')
                if ($m.Success) { return $m.Value }
            } catch {}
        }
        $null
    }

    # Instalador "auto-detect" da AMD: identifica a Radeon e instala o driver certo
    function Get-AmdAdrenalinUrl {
        $m = [regex]::Match((Get-WebText 'https://www.amd.com/en/support/download/drivers.html'),
                            'https://drivers\.amd\.com/drivers/installer/[^"''\s]+minimalsetup[^"''\s]*\.exe')
        if ($m.Success) { $m.Value } else { $null }
    }

    function Find-ProfileInspector {
        $roots = @(
            (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'),
            (Join-Path $env:ProgramFiles 'WinGet\Packages'),
            (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Nvidia profile inspector'),
            (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links')
        )
        foreach ($r in $roots) {
            if (-not (Test-Path -LiteralPath $r)) { continue }
            $f = Get-ChildItem -LiteralPath $r -Recurse -Depth 3 -Filter 'nvidiaProfileInspector.exe' -ErrorAction SilentlyContinue |
                 Select-Object -First 1
            if ($f) { return $f.FullName }
        }
        $null
    }

    # ---- Limpeza de shaders do CS2: estado que sobrevive ao reinício do PC
    $ShaderStateFile = Join-Path $env:LOCALAPPDATA 'HaycanOptimizer\limpeza-shaders.json'
    $ShaderTaskName  = 'Haycan - continuar limpeza de shaders'
    # Nomes que a tarefa já teve em versões anteriores: também são removidos para não abrir o programa com o Windows
    $ShaderTaskNames = @($ShaderTaskName, 'Haycan Optimizer - continuar limpeza de shaders')
    function Remove-ShaderResumeTask {
        foreach ($n in $ShaderTaskNames) {
            try { Unregister-ScheduledTask -TaskName $n -Confirm:$false -ErrorAction Stop } catch {}
        }
    }
    function Get-ShaderState {
        if (-not (Test-Path -LiteralPath $ShaderStateFile)) { return $null }
        try { Get-Content -LiteralPath $ShaderStateFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $null }
    }
    function Save-ShaderState([hashtable]$Changes) {
        $s = @{ Etapa = 1; Nvidia = $false; Desligado = $false; AntesTamanho = $null; AntesCache = $null; Inicio = (Get-Date).ToString('s') }
        $old = Get-ShaderState
        if ($old) { foreach ($p in $old.PSObject.Properties) { $s[$p.Name] = $p.Value } }
        foreach ($k in $Changes.Keys) { $s[$k] = $Changes[$k] }
        New-Item -ItemType Directory -Force -Path (Split-Path $ShaderStateFile) | Out-Null
        [IO.File]::WriteAllText($ShaderStateFile, ($s | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
    }
    function Find-SteamDir {
        $s = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
        if ($s -and (Test-Path -LiteralPath $s)) { (Resolve-Path -LiteralPath $s).Path }
    }
    # Biblioteca da Steam onde o CS2 está instalado
    function Find-Cs2Library {
        $steam = Find-SteamDir
        if (-not $steam) { return $null }
        $libs = @($steam)
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf) {
            $libs += @(Select-String -LiteralPath $vdf -Pattern '"path"\s+"([^"]+)"' | ForEach-Object { $_.Matches[0].Groups[1].Value -replace '\\\\', '\' })
        }
        foreach ($l in ($libs | Select-Object -Unique)) {
            if (Test-Path -LiteralPath (Join-Path $l 'steamapps\appmanifest_730.acf')) { return (Resolve-Path -LiteralPath $l).Path }
        }
        $null
    }
    # Configurações do perfil global do driver NVIDIA pela NVAPI (a mesma que o Painel de Controle usa)
    $NvShaderSize  = [uint32]0x00AC8497   # Shader Cache Size
    $NvShaderCache = [uint32]0x00198FFF   # Shader Cache (ligado/desligado)
    $NvDrsSrc = @'
using System;
using System.Runtime.InteropServices;
namespace HaycanOptimizer {
public static class NvDrs {
    [DllImport("nvapi64.dll", EntryPoint = "nvapi_QueryInterface", CallingConvention = CallingConvention.Cdecl)]
    static extern IntPtr QueryInterface(uint id);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int D0();
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DOutPtr(out IntPtr p);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DPtr(IntPtr p);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DPtrOutPtr(IntPtr s, out IntPtr p);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DGet(IntPtr s, IntPtr prof, uint id, byte[] setting);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DSet(IntPtr s, IntPtr prof, byte[] setting);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DDel(IntPtr s, IntPtr prof, uint id);
    static T F<T>(uint id) where T : class {
        IntPtr p = QueryInterface(id);
        if (p == IntPtr.Zero) throw new Exception("função NVAPI indisponível: 0x" + id.ToString("X8"));
        return (T)(object)Marshal.GetDelegateForFunctionPointer(p, typeof(T));
    }
    const int SIZE = 12320;
    const uint VER = SIZE | (1u << 16);
    const int OFS_ID = 4 + 4096, OFS_TYPE = OFS_ID + 4, OFS_LOC = OFS_TYPE + 4, OFS_PRE = OFS_LOC + 12, OFS_CUR = OFS_PRE + 4100;
    static IntPtr Open(out IntPtr prof) {
        int r = F<D0>(0x0150E828)();                  if (r != 0) throw new Exception("NvAPI_Initialize " + r);
        IntPtr s; r = F<DOutPtr>(0x0694D52E)(out s);  if (r != 0) throw new Exception("CreateSession " + r);
        r = F<DPtr>(0x375DBD6B)(s);                   if (r != 0) { Close(s); throw new Exception("LoadSettings " + r); }
        r = F<DPtrOutPtr>(0xDA8466A0)(s, out prof);   if (r != 0) { Close(s); throw new Exception("GetBaseProfile " + r); }
        return s;
    }
    static void Close(IntPtr s) { F<DPtr>(0xDAD9CFF8)(s); }
    public static long Get(uint settingId) {          // -1 = padrão do driver
        IntPtr prof; IntPtr s = Open(out prof);
        try {
            byte[] b = new byte[SIZE];
            BitConverter.GetBytes(VER).CopyTo(b, 0);
            int r = F<DGet>(0x73BF8338)(s, prof, settingId, b);
            if (r == -160) return -1;
            if (r != 0) throw new Exception("GetSetting " + r);
            if (BitConverter.ToUInt32(b, OFS_LOC) != 0) return -1;
            return BitConverter.ToUInt32(b, OFS_CUR);
        } finally { Close(s); }
    }
    public static void Set(uint settingId, uint value) {
        IntPtr prof; IntPtr s = Open(out prof);
        try {
            byte[] b = new byte[SIZE];
            BitConverter.GetBytes(VER).CopyTo(b, 0);
            BitConverter.GetBytes(settingId).CopyTo(b, OFS_ID);
            BitConverter.GetBytes(value).CopyTo(b, OFS_CUR);
            int r = F<DSet>(0x577DD202)(s, prof, b);  if (r != 0) throw new Exception("SetSetting " + r);
            r = F<DPtr>(0xFCBC7E14)(s);               if (r != 0) throw new Exception("SaveSettings " + r);
        } finally { Close(s); }
    }
    public static void Reset(uint settingId) {        // volta ao padrão do driver
        IntPtr prof; IntPtr s = Open(out prof);
        try {
            int r = F<DDel>(0xE4A26362)(s, prof, settingId);
            if (r != 0 && r != -160) throw new Exception("DeleteProfileSetting " + r);
            r = F<DPtr>(0xFCBC7E14)(s);               if (r != 0) throw new Exception("SaveSettings " + r);
        } finally { Close(s); }
    }
}
}
'@
    function Use-NvDrs { if (-not ('HaycanOptimizer.NvDrs' -as [type])) { Add-Type -TypeDefinition $NvDrsSrc } }
    function Format-NvValue($v) {
        if ($null -eq $v -or [long]$v -lt 0) { 'padrão do driver' } elseif ([long]$v -eq 4294967295) { 'ilimitado' } elseif ([long]$v -eq 0) { 'desligado' } else { "$v" }
    }

    function Get-AeSupportDirs {
    Get-ChildItem -Path (Join-Path $env:ProgramFiles 'Adobe') -Directory -Filter 'Adobe After Effects*' -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path $_.FullName 'Support Files' } | Where-Object { Test-Path -LiteralPath $_ }
}

function Find-ProcessLasso {
        $p = Join-Path $env:ProgramFiles 'Process Lasso\ProcessLasso.exe'
        if (Test-Path -LiteralPath $p) { $p } else { $null }
    }

    # Programas portáteis (seus .exe) ficam em %LOCALAPPDATA%\Programs\<pasta>
    function Get-PortablePath([string]$Folder, [string]$Exe) {
        Join-Path $env:LOCALAPPDATA "Programs\$Folder\$Exe"
    }

    # Linhas do prolasso.ini adaptadas a este PC.
    # Processador com 1 CCD: as regras de afinidade do preset não são usadas;
    # o cs2.exe só deixa de usar as CPUs lógicas 0 e 1.
    function Get-LassoIniLines([string]$Path, [int]$Ccds) {
        $lines = @(Get-Content -LiteralPath $Path)
        if ($Ccds -le 1) {
            $n = [Environment]::ProcessorCount
            $aff = if ($n -gt 2) { "cs2.exe,0,2-$($n - 1)" } else { '' }
            $lines = @($lines | ForEach-Object { if ($_ -match '^\s*DefaultAffinitiesEx=') { "DefaultAffinitiesEx=$aff" } else { $_ } })
        }
        , [string[]]$lines
    }

    function Find-Winhance {
        foreach ($p in (Join-Path $env:ProgramFiles 'Winhance\Winhance.exe'),
                       (Join-Path $env:LOCALAPPDATA 'Programs\Winhance\Winhance.exe')) {
            if (Test-Path -LiteralPath $p) { return $p }
        }
        $null
    }

    function Get-Hardware {
        $cpu  = Get-CimInstance Win32_Processor | Select-Object -First 1
        $bb   = Get-CimInstance Win32_BaseBoard | Select-Object -First 1
        $bios = Get-CimInstance Win32_BIOS | Select-Object -First 1
        $cs   = Get-CimInstance Win32_ComputerSystem
        # Frequência em uso (com XMP/EXPO, se ligado), não a máxima do pente. Com pentes diferentes vale a menor; 0 = a BIOS não informa
        $ram  = try { [int](Get-CimInstance Win32_PhysicalMemory | Where-Object ConfiguredClockSpeed | Measure-Object ConfiguredClockSpeed -Minimum).Minimum } catch { 0 }

        $gpus = @(foreach ($v in Get-CimInstance Win32_VideoController) {
            $m = [regex]::Match("$($v.PNPDeviceID)", 'VEN_([0-9A-F]{4})&DEV_([0-9A-F]{4})')
            if (-not $m.Success) { continue }   # ignora adaptadores virtuais
            $vendor = switch ($m.Groups[1].Value) { '10DE' { 'NVIDIA' } '1002' { 'AMD' } '8086' { 'Intel' } default { 'Outro' } }
            [pscustomobject]@{ Name = $v.Name.Trim(); Vendor = $vendor; DevId = $m.Groups[2].Value; DriverVersion = $v.DriverVersion }
        })

        $board = "$($bb.Product)".Trim()
        if (-not $board) { $board = "$($cs.Model)".Trim() }
        [pscustomobject]@{
            CpuName    = "$($cpu.Name)".Trim()
            CpuVendor  = switch -Wildcard ($cpu.Manufacturer) { '*AMD*' { 'AMD' } '*Intel*' { 'Intel' } default { 'Outro' } }
            CpuCores   = $cpu.NumberOfCores
            CpuThreads = $cpu.NumberOfLogicalProcessors
            RamMHz     = $ram
            BoardMfr   = "$($bb.Manufacturer)".Trim()
            Board      = $board
            Bios       = "$($bios.SMBIOSBIOSVersion)"
            BiosDate   = if ($bios.ReleaseDate) { $bios.ReleaseDate.ToString('dd/MM/yyyy') } else { '' }
            Gpus       = $gpus
        }
    }

    # Versão do Windows "32.0.15.9147" -> versão NVIDIA "591.47"
    function ConvertTo-NvidiaVersion([string]$v) {
        $d = $v -replace '\.', ''
        if ($d.Length -lt 5) { return '' }
        $d = $d.Substring($d.Length - 5)
        '{0}.{1}' -f [int]$d.Substring(0, 3), $d.Substring(3)
    }

    function Find-Winget {
        $c = Get-Command winget.exe -ErrorAction SilentlyContinue
        if ($c) { return $c.Source }
        $p = Get-ChildItem "$env:ProgramFiles\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe" -ErrorAction SilentlyContinue |
             Sort-Object FullName -Descending | Select-Object -First 1
        if ($p) { $p.FullName } else { $null }
    }

    function Get-InstalledPackages([string]$Winget) {
        $set = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        if (-not $Winget) { return , $set }
        $tmp = Join-Path $env:TEMP "instaladorpc-export-$PID.json"
        $ErrorActionPreference = 'Continue'
        try {
            & $Winget export -o $tmp --accept-source-agreements --disable-interactivity *> $null
            $j = Get-Content $tmp -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($s in $j.Sources) { foreach ($p in $s.Packages) { [void]$set.Add($p.PackageIdentifier) } }
        } catch {} finally { Remove-Item $tmp -ErrorAction SilentlyContinue }
        , $set
    }


    # ---------- Steam: arquivos .vdf (texto KeyValues) ----------
    function ConvertFrom-Vdf([string]$Text) {
        $root = New-Object System.Collections.Specialized.OrderedDictionary ([StringComparer]::OrdinalIgnoreCase)
        $stack = New-Object System.Collections.Stack
        $cur = $root; $key = $null
        foreach ($m in [regex]::Matches($Text, '"((?:[^"\\]|\\.)*)"|([{}])')) {
            if ($m.Groups[2].Success) {
                if ($m.Groups[2].Value -eq '{') {
                    $d = New-Object System.Collections.Specialized.OrderedDictionary ([StringComparer]::OrdinalIgnoreCase)
                    $cur[$key] = $d; $stack.Push($cur); $cur = $d; $key = $null
                } elseif ($stack.Count) { $cur = $stack.Pop() }
            } elseif ($null -eq $key) { $key = $m.Groups[1].Value }
            else { $cur[$key] = $m.Groups[1].Value; $key = $null }
        }
        , $root
    }
    function ConvertTo-Vdf($Dict) {
        $sb = New-Object System.Text.StringBuilder
        $write = {
            param($D, [int]$Ind)
            $t = "`t" * $Ind
            foreach ($k in $D.Keys) {
                $v = $D[$k]
                if ($v -is [System.Collections.Specialized.OrderedDictionary]) {
                    [void]$sb.Append("$t`"$k`"`n$t{`n"); & $write $v ($Ind + 1); [void]$sb.Append("$t}`n")
                } else { [void]$sb.Append("$t`"$k`"`t`t`"$v`"`n") }
            }
        }
        & $write $Dict 0
        $sb.ToString()
    }
    function Set-VdfPath($Root, [string]$Path, [string]$Value) {
        $parts = $Path -split '/'
        $cur = $Root
        for ($i = 0; $i -lt $parts.Count - 1; $i++) {
            if (-not ($cur[$parts[$i]] -is [System.Collections.Specialized.OrderedDictionary])) {
                $cur[$parts[$i]] = New-Object System.Collections.Specialized.OrderedDictionary ([StringComparer]::OrdinalIgnoreCase)
            }
            $cur = $cur[$parts[$i]]
        }
        $cur[$parts[-1]] = $Value
    }
    function Edit-VdfFile([string]$File, [hashtable]$Values) {
        $root = if (Test-Path -LiteralPath $File) { ConvertFrom-Vdf ([IO.File]::ReadAllText($File)) } else { New-Object System.Collections.Specialized.OrderedDictionary ([StringComparer]::OrdinalIgnoreCase) }
        if (Test-Path -LiteralPath $File) { Copy-Item -LiteralPath $File -Destination "$File.haycan.bak" -Force }
        foreach ($k in $Values.Keys) { Set-VdfPath $root $k ([string]$Values[$k]) }
        [IO.File]::WriteAllText($File, (ConvertTo-Vdf $root), (New-Object System.Text.UTF8Encoding($false)))
    }
    function Find-SteamExe {
        $p = $null
        try { $p = (Get-ItemProperty 'HKCU:\Software\Valve\Steam').SteamExe } catch {}
        if (-not $p) { try { $p = Join-Path (Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam').InstallPath 'steam.exe' } catch {} }
        if ($p -and (Test-Path -LiteralPath $p)) { return (Resolve-Path -LiteralPath $p).Path }
        $null
    }

    # ---------- Discord: Local Storage (banco LevelDB do Chromium) ----------
    $LdbSrc = @'
using System; using System.IO; using System.Text; using System.Collections.Generic; using System.Text.RegularExpressions;
namespace HaycanOptimizer {
public static class Ldb {
    class Rec { public ulong Seq; public byte Type; public byte[] Val; }
    static readonly Encoding L1 = Encoding.GetEncoding(28591);
    static ulong Varint(byte[] b, ref int p) { ulong r = 0; int s = 0; while (true) { byte c = b[p++]; r |= (ulong)(c & 0x7f) << s; s += 7; if (c < 0x80) return r; } }
    static void PutVarint(Stream o, ulong v) { while (v >= 0x80) { o.WriteByte((byte)(v | 0x80)); v >>= 7; } o.WriteByte((byte)v); }
    static void ReadFull(Stream s, byte[] d) { int r = 0; while (r < d.Length) { int n = s.Read(d, r, d.Length - r); if (n <= 0) throw new EndOfStreamException(); r += n; } }
    static byte[] Snappy(byte[] b) {
        int p = 0; ulong n = Varint(b, ref p); byte[] o = new byte[n]; int op = 0;
        while (p < b.Length) {
            byte t = b[p++]; int k = t & 3;
            if (k == 0) {
                int len = t >> 2;
                if (len >= 60) { int nb = len - 59; len = 0; for (int i = 0; i < nb; i++) len |= b[p + i] << (8 * i); p += nb; }
                len += 1; Buffer.BlockCopy(b, p, o, op, len); p += len; op += len;
            } else {
                int len, off;
                if (k == 1) { len = ((t >> 2) & 7) + 4; off = ((t >> 5) << 8) | b[p]; p += 1; }
                else if (k == 2) { len = (t >> 2) + 1; off = b[p] | (b[p + 1] << 8); p += 2; }
                else { len = (t >> 2) + 1; off = BitConverter.ToInt32(b, p); p += 4; }
                for (int i = 0; i < len; i++) { o[op] = o[op - off]; op++; }
            }
        }
        return o;
    }
    static byte[] Block(FileStream f, long off, int size) {
        byte[] d = new byte[size + 1]; f.Seek(off, SeekOrigin.Begin); ReadFull(f, d);
        byte[] data = new byte[size]; Buffer.BlockCopy(d, 0, data, 0, size);
        return d[size] == 1 ? Snappy(data) : data;
    }
    static List<KeyValuePair<byte[], byte[]>> Entries(byte[] b) {
        var res = new List<KeyValuePair<byte[], byte[]>>();
        int nr = BitConverter.ToInt32(b, b.Length - 4); int end = b.Length - 4 - 4 * nr; int p = 0; byte[] key = new byte[0];
        while (p < end) {
            int sh = (int)Varint(b, ref p), ns = (int)Varint(b, ref p), vl = (int)Varint(b, ref p);
            byte[] nk = new byte[sh + ns]; Buffer.BlockCopy(key, 0, nk, 0, sh); Buffer.BlockCopy(b, p, nk, sh, ns); p += ns; key = nk;
            byte[] v = new byte[vl]; Buffer.BlockCopy(b, p, v, 0, vl); p += vl;
            res.Add(new KeyValuePair<byte[], byte[]>(key, v));
        }
        return res;
    }
    static void Put(Dictionary<string, Rec> best, byte[] key, int klen, ulong seq, byte type, byte[] val, ref ulong max) {
        string k = L1.GetString(key, 0, klen); Rec r;
        if (!best.TryGetValue(k, out r) || seq > r.Seq) best[k] = new Rec { Seq = seq, Type = type, Val = val };
        if (seq > max) max = seq;
    }
    static void Table(string path, Dictionary<string, Rec> best, ref ulong max) {
        using (FileStream f = File.Open(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) {
            byte[] ft = new byte[48]; f.Seek(-48, SeekOrigin.End); ReadFull(f, ft);
            int p = 0; Varint(ft, ref p); Varint(ft, ref p); long io = (long)Varint(ft, ref p); int isz = (int)Varint(ft, ref p);
            foreach (var h in Entries(Block(f, io, isz))) {
                int q = 0; long o = (long)Varint(h.Value, ref q); int s = (int)Varint(h.Value, ref q);
                foreach (var e in Entries(Block(f, o, s))) {
                    int kl = e.Key.Length - 8; ulong tag = BitConverter.ToUInt64(e.Key, kl);
                    Put(best, e.Key, kl, tag >> 8, (byte)(tag & 0xff), e.Value, ref max);
                }
            }
        }
    }
    static List<byte[]> LogRecords(string path) {
        var res = new List<byte[]>(); byte[] data;
        using (FileStream f = File.Open(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) { data = new byte[f.Length]; ReadFull(f, data); }
        int p = 0; var rec = new MemoryStream();
        while (p + 7 <= data.Length) {
            int left = 32768 - (p % 32768);
            if (left < 7) { p += left; continue; }
            int len = data[p + 4] | (data[p + 5] << 8); byte t = data[p + 6];
            if (t == 0 || p + 7 + len > data.Length) { p += left; continue; }
            if (t == 1 || t == 2) rec.SetLength(0);
            rec.Write(data, p + 7, len);
            if (t == 1 || t == 4) res.Add(rec.ToArray());
            p += 7 + len;
        }
        return res;
    }
    static void Log(string path, Dictionary<string, Rec> best, ref ulong max) {
        foreach (byte[] r in LogRecords(path)) {
            if (r.Length < 12) continue;
            ulong seq = BitConverter.ToUInt64(r, 0); int cnt = BitConverter.ToInt32(r, 8); int q = 12;
            for (int i = 0; i < cnt && q < r.Length; i++) {
                byte t = r[q++]; int kl = (int)Varint(r, ref q); byte[] k = new byte[kl]; Buffer.BlockCopy(r, q, k, 0, kl); q += kl;
                byte[] v = new byte[0];
                if (t == 1) { int vl = (int)Varint(r, ref q); v = new byte[vl]; Buffer.BlockCopy(r, q, v, 0, vl); q += vl; }
                Put(best, k, kl, seq + (ulong)i, t, v, ref max);
            }
        }
    }
    static void Manifest(string path, ref ulong max) {
        foreach (byte[] r in LogRecords(path)) {
            int q = 0;
            while (q < r.Length) {
                ulong tag = Varint(r, ref q);
                if (tag == 1) { int l = (int)Varint(r, ref q); q += l; }
                else if (tag == 2 || tag == 3 || tag == 9) Varint(r, ref q);
                else if (tag == 4) { ulong v = Varint(r, ref q); if (v > max) max = v; }
                else if (tag == 5) { Varint(r, ref q); int l = (int)Varint(r, ref q); q += l; }
                else if (tag == 6) { Varint(r, ref q); Varint(r, ref q); }
                else if (tag == 7) { Varint(r, ref q); Varint(r, ref q); Varint(r, ref q); int l = (int)Varint(r, ref q); q += l; l = (int)Varint(r, ref q); q += l; }
                else break;
            }
        }
    }
    static Dictionary<string, Rec> Load(string dir, out ulong max) {
        var best = new Dictionary<string, Rec>(); max = 0;
        foreach (string f in Directory.GetFiles(dir, "*.ldb")) Table(f, best, ref max);
        foreach (string f in Directory.GetFiles(dir, "*.log")) Log(f, best, ref max);
        string cur = Path.Combine(dir, "CURRENT");
        if (File.Exists(cur)) { string m = Path.Combine(dir, File.ReadAllText(cur).Trim()); if (File.Exists(m)) Manifest(m, ref max); }
        return best;
    }
    static string Decode(byte[] v) {
        if (v.Length == 0) return "";
        return v[0] == 1 ? L1.GetString(v, 1, v.Length - 1) : Encoding.Unicode.GetString(v, 1, v.Length - 1);
    }
    static byte[] Encode(string s) {
        bool latin = true; foreach (char c in s) if (c > 0xFF) { latin = false; break; }
        byte[] b = latin ? L1.GetBytes(s) : Encoding.Unicode.GetBytes(s);
        byte[] r = new byte[b.Length + 1]; r[0] = (byte)(latin ? 1 : 0); Buffer.BlockCopy(b, 0, r, 1, b.Length); return r;
    }
    // Lê os valores atuais do Local Storage de uma origem (ex.: "_https://discord.com")
    public static Dictionary<string, string> Read(string dir, string origin) {
        ulong max; var best = Load(dir, out max); var res = new Dictionary<string, string>();
        string pre = origin + "\u0000\u0001";
        foreach (var kv in best) if (kv.Value.Type == 1 && kv.Key.StartsWith(pre, StringComparison.Ordinal)) res[kv.Key.Substring(pre.Length)] = Decode(kv.Value.Val);
        return res;
    }
    static uint[] crcTab;
    static uint Crc32C(byte[] d, int off, int len, byte first) {
        if (crcTab == null) { crcTab = new uint[256]; for (uint i = 0; i < 256; i++) { uint c = i; for (int k = 0; k < 8; k++) c = (c & 1) != 0 ? 0x82F63B78u ^ (c >> 1) : c >> 1; crcTab[i] = c; } }
        uint crc = 0xFFFFFFFFu; crc = crcTab[(crc ^ first) & 0xff] ^ (crc >> 8);
        for (int i = off; i < off + len; i++) crc = crcTab[(crc ^ d[i]) & 0xff] ^ (crc >> 8);
        crc ^= 0xFFFFFFFFu;
        return unchecked(((crc >> 15) | (crc << 17)) + 0xa282ead8u);
    }
    // Grava os valores como um novo lote no log do banco (o Discord precisa estar fechado)
    public static void Write(string dir, string origin, string[] names, string[] values) {
        ulong max; Load(dir, out max);
        var batch = new MemoryStream();
        batch.Write(BitConverter.GetBytes(max + 1), 0, 8); batch.Write(BitConverter.GetBytes(names.Length), 0, 4);
        for (int i = 0; i < names.Length; i++) {
            byte[] k = L1.GetBytes(origin + "\u0000\u0001" + names[i]); byte[] v = Encode(values[i]);
            batch.WriteByte(1); PutVarint(batch, (ulong)k.Length); batch.Write(k, 0, k.Length); PutVarint(batch, (ulong)v.Length); batch.Write(v, 0, v.Length);
        }
        byte[] data = batch.ToArray();
        string log = null; long num = -1, maxNum = 0;
        foreach (string f in Directory.GetFiles(dir)) {
            Match m = Regex.Match(Path.GetFileName(f), @"^(\d+)\.(log|ldb)$"); if (!m.Success) continue;
            long n = long.Parse(m.Groups[1].Value); if (n > maxNum) maxNum = n;
            if (m.Groups[2].Value == "log" && n > num) { num = n; log = f; }
        }
        if (log == null) log = Path.Combine(dir, (maxNum + 1).ToString("D6") + ".log");
        using (FileStream f = new FileStream(log, FileMode.Append, FileAccess.Write, FileShare.Read)) {
            long pos = f.Position; int off = 0; bool begin = true;
            do {
                int left = 32768 - (int)(pos % 32768);
                if (left < 7) { f.Write(new byte[left], 0, left); pos += left; left = 32768; }
                int frag = Math.Min(left - 7, data.Length - off); bool end = off + frag == data.Length;
                byte type = (byte)(begin && end ? 1 : begin ? 2 : end ? 4 : 3);
                f.Write(BitConverter.GetBytes(Crc32C(data, off, frag, type)), 0, 4);
                f.WriteByte((byte)(frag & 0xff)); f.WriteByte((byte)(frag >> 8)); f.WriteByte(type);
                f.Write(data, off, frag); pos += 7 + frag; off += frag; begin = false;
            } while (off < data.Length);
        }
    }
}
}
'@
    function Use-Ldb { if (-not ('HaycanOptimizer.Ldb' -as [type])) { Add-Type -TypeDefinition $LdbSrc } }
    $DiscordOrigin = '_https://discord.com'
    function Get-DiscordLdbDir { Join-Path $env:APPDATA 'discord\Local Storage\leveldb' }
    function Find-DiscordExe {
        $d = Join-Path $env:LOCALAPPDATA 'Discord'
        $app = @(Get-ChildItem -LiteralPath $d -Directory -Filter 'app-*' -ErrorAction SilentlyContinue | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'Discord.exe') } |
                 Sort-Object { try { [version]($_.Name -replace '^app-', '') } catch { [version]'0.0' } } -Descending)[0]
        if ($app) { Join-Path $app.FullName 'Discord.exe' } else { $null }
    }
    # Abre um programa como o usuário (sem administrador), pelo Explorer
    function Start-AsUser([string]$Exe) { Start-Process explorer.exe -ArgumentList "`"$Exe`"" }
    function Stop-Discord {
        if (-not (Get-Process Discord -ErrorAction SilentlyContinue)) { return $false }
        Get-Process Discord -ErrorAction SilentlyContinue | Stop-Process -Force
        for ($i = 0; $i -lt 40 -and (Get-Process Discord -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 250 }
        Start-Sleep -Milliseconds 700
        return $true
    }
    function Read-DiscordStorage { Use-Ldb; [HaycanOptimizer.Ldb]::Read((Get-DiscordLdbDir), $DiscordOrigin) }
    function Write-DiscordStorage([hashtable]$Values) {
        Use-Ldb
        $dir = Get-DiscordLdbDir
        $bak = Join-Path (Split-Path $dir) 'leveldb.haycan.bak'
        if (Test-Path -LiteralPath $bak) { Remove-Item -LiteralPath $bak -Recurse -Force }
        Copy-Item -LiteralPath $dir -Destination $bak -Recurse -Force
        $n = @($Values.Keys); $v = @($n | ForEach-Object { [string]$Values[$_] })
        [HaycanOptimizer.Ldb]::Write($dir, $DiscordOrigin, [string[]]$n, [string[]]$v)
    }
    function Format-Bytes([double]$B) {
        $c = [Globalization.CultureInfo]'pt-BR'
        if ($B -ge 1GB) { return ($B / 1GB).ToString('0.0', $c) + ' GB' }
        if ($B -ge 1MB) { return ($B / 1MB).ToString('0', $c) + ' MB' }
        if ($B -ge 1KB) { return ($B / 1KB).ToString('0', $c) + ' KB' }
        return '0 MB'
    }
    # Sem isto o ConvertTo-Json do PowerShell 5.1 grava listas como {"value":[...],"Count":n}
    try { Remove-TypeData -TypeName System.Array -ErrorAction Stop } catch {}
    # Junta os valores de $Src em $Dst (objetos de ConvertFrom-Json): objetos são mesclados, o resto é substituído
    function Merge-JsonObject($Dst, $Src) {
        foreach ($p in $Src.PSObject.Properties) {
            $cur = $Dst.PSObject.Properties[$p.Name]
            if ($cur -and $cur.Value -is [pscustomobject] -and $p.Value -is [pscustomobject]) { Merge-JsonObject $cur.Value $p.Value }
            elseif ($cur) { $cur.Value = $p.Value }
            else { $Dst.PSObject.Properties.Add((New-Object Management.Automation.PSNoteProperty($p.Name, $p.Value))) }
        }
    }
    # Atalho "Ativar/desativar microfone" (TOGGLE_MUTE) no JSON dos keybinds do Discord
    function Set-DiscordMuteBind($Binds, $Shortcut) {
        $st = $Binds._state
        $e = @($st.PSObject.Properties | Where-Object { $_.Value.action -eq 'TOGGLE_MUTE' } | Select-Object -First 1)
        if ($e.Count) { $e[0].Value.shortcut = $Shortcut; $e[0].Value.enabled = $true }
        else {
            $ids = @($st.PSObject.Properties | ForEach-Object { [int]$_.Name }); $id = [string](($ids + 0 | Measure-Object -Maximum).Maximum + 1)
            $st.PSObject.Properties.Add((New-Object Management.Automation.PSNoteProperty($id, [pscustomobject]@{ id = $id; enabled = $true; action = 'TOGGLE_MUTE'; shortcut = $Shortcut; managed = $false; params = [pscustomobject]@{} })))
        }
    }
}
. $Common

# ---------------------------------------------------------------- tela de carregamento
# Esconde a janela do console (quando aberto pelo .bat)
if ($TesteFecharEm -le 0) {
    try {
        Add-Type -Name ConsoleWin -Namespace HaycanOptimizer -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
'@
        [void][HaycanOptimizer.ConsoleWin]::ShowWindow([HaycanOptimizer.ConsoleWin]::GetConsoleWindow(), 0)
    } catch {}
}
# Identidade própria na barra de tarefas: sem isso o Windows agrupa a janela com o PowerShell e mostra o ícone dele
try {
    Add-Type -Name AppId -Namespace HaycanOptimizer -MemberDefinition @'
[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);
'@
    [void][HaycanOptimizer.AppId]::SetCurrentProcessExplicitAppUserModelID('Haycan')
} catch {}

$AppIcon = Join-Path $IconDir 'haycan.ico'
function Set-WindowIcon($w) {
    if (Test-Path -LiteralPath $AppIcon) { try { $w.Icon = [Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri($AppIcon)), 'None', 'OnLoad') } catch {} }
}

[xml]$splashXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Haycan" Width="500" Height="340" WindowStyle="None" AllowsTransparency="True"
        Background="Transparent" ResizeMode="NoResize" WindowStartupLocation="CenterScreen" Topmost="False"
        FontFamily="Segoe UI Variable Text, Segoe UI" Foreground="#F5F5F5" UseLayoutRounding="True">
  <Border Background="#111111" CornerRadius="16" BorderBrush="#292929" BorderThickness="1" Margin="16">
    <Border.Effect>
      <DropShadowEffect BlurRadius="26" ShadowDepth="0" Opacity="0.6" Color="Black"/>
    </Border.Effect>
    <Grid Margin="32,28,32,26">
      <Grid.RowDefinitions>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>
      <Grid x:Name="Logo" Grid.Row="0" Grid.RowSpan="2" Width="104" Height="99" HorizontalAlignment="Center" VerticalAlignment="Center"
            Margin="0,4,0,18" RenderTransformOrigin="0.5,0.5">
        <Grid.RenderTransform><ScaleTransform ScaleX="1" ScaleY="1"/></Grid.RenderTransform>
        <Grid.Effect><DropShadowEffect Color="#4F8CFF" BlurRadius="28" ShadowDepth="0" Opacity="0.3"/></Grid.Effect>
        <Viewbox>
          <Canvas Width="82" Height="78">
            <Canvas Canvas.Left="-10" Canvas.Top="-13" Width="100" Height="100">
              <Canvas.RenderTransform><SkewTransform AngleX="-12" CenterX="50" CenterY="50"/></Canvas.RenderTransform>
              <Path Data="M26,16 L42,16 42,42 58,42 58,16 82,16 82,74 72,84 58,84 58,58 42,58 42,84 18,84 18,26 Z" Fill="#000000" Opacity="0.45">
                <Path.RenderTransform><TranslateTransform X="3" Y="4"/></Path.RenderTransform>
              </Path>
              <Path Data="M26,16 L42,16 42,42 58,42 58,16 82,16 82,74 72,84 58,84 58,58 42,58 42,84 18,84 18,26 Z">
                <Path.Fill>
                  <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
                    <GradientStop Color="#4F8CFF" Offset="0"/>
                    <GradientStop Color="#8B5CF6" Offset="1"/>
                  </LinearGradientBrush>
                </Path.Fill>
              </Path>
              <Path x:Name="SheenPath" Data="M26,16 L42,16 42,42 58,42 58,16 82,16 82,74 72,84 58,84 58,58 42,58 42,84 18,84 18,26 Z">
                <Path.Fill>
                  <LinearGradientBrush StartPoint="0,0" EndPoint="1,0.35">
                    <LinearGradientBrush.RelativeTransform><TranslateTransform X="-1.2"/></LinearGradientBrush.RelativeTransform>
                    <GradientStop Color="#00FFFFFF" Offset="0.35"/>
                    <GradientStop Color="#99FFFFFF" Offset="0.5"/>
                    <GradientStop Color="#00FFFFFF" Offset="0.65"/>
                  </LinearGradientBrush>
                </Path.Fill>
              </Path>
            </Canvas>
          </Canvas>
        </Viewbox>
        <Grid.Triggers>
          <EventTrigger RoutedEvent="FrameworkElement.Loaded">
            <BeginStoryboard>
              <Storyboard RepeatBehavior="Forever" Duration="0:0:2.6">
                <DoubleAnimation Storyboard.TargetName="Logo" Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleX)"
                                 From="1" To="1.07" Duration="0:0:1.3" AutoReverse="True">
                  <DoubleAnimation.EasingFunction><SineEase EasingMode="EaseInOut"/></DoubleAnimation.EasingFunction>
                </DoubleAnimation>
                <DoubleAnimation Storyboard.TargetName="Logo" Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleY)"
                                 From="1" To="1.07" Duration="0:0:1.3" AutoReverse="True">
                  <DoubleAnimation.EasingFunction><SineEase EasingMode="EaseInOut"/></DoubleAnimation.EasingFunction>
                </DoubleAnimation>
                <DoubleAnimation Storyboard.TargetName="Logo" Storyboard.TargetProperty="(UIElement.Effect).(DropShadowEffect.Opacity)"
                                 From="0.25" To="0.8" Duration="0:0:1.3" AutoReverse="True">
                  <DoubleAnimation.EasingFunction><SineEase EasingMode="EaseInOut"/></DoubleAnimation.EasingFunction>
                </DoubleAnimation>
                <DoubleAnimation Storyboard.TargetName="SheenPath" Storyboard.TargetProperty="(Shape.Fill).(Brush.RelativeTransform).(TranslateTransform.X)"
                                 From="-1.2" To="1.2" BeginTime="0:0:0.5" Duration="0:0:1.2">
                  <DoubleAnimation.EasingFunction><QuadraticEase EasingMode="EaseInOut"/></DoubleAnimation.EasingFunction>
                </DoubleAnimation>
              </Storyboard>
            </BeginStoryboard>
          </EventTrigger>
        </Grid.Triggers>
      </Grid>
      <DockPanel Grid.Row="2" Margin="0,0,0,12">
        <TextBlock x:Name="Pct" DockPanel.Dock="Right" Text="0%" Foreground="#929292" FontSize="13" VerticalAlignment="Bottom"/>
        <TextBlock x:Name="StepText" Text="Iniciando..." FontSize="15" FontWeight="SemiBold"/>
      </DockPanel>
      <Grid x:Name="Track" Grid.Row="3" Height="8">
        <Border CornerRadius="4" Background="#262626"/>
        <Border x:Name="Fill" CornerRadius="4" HorizontalAlignment="Left" Width="0">
          <Border.Background>
            <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
              <GradientStop Color="#4F8CFF" Offset="0"/>
              <GradientStop Color="#8B5CF6" Offset="1"/>
            </LinearGradientBrush>
          </Border.Background>
        </Border>
      </Grid>
      <TextBlock x:Name="Detail" Grid.Row="4" Margin="0,10,0,0" Foreground="#717171" FontSize="11" Text=" "/>
    </Grid>
  </Border>
</Window>
'@

$splash  = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $splashXaml))
$splash.FontFamily = $UiFont
Set-WindowIcon $splash
$sStep   = $splash.FindName('StepText')
$sPct    = $splash.FindName('Pct')
$sTrack  = $splash.FindName('Track')
$sFill   = $splash.FindName('Fill')
$sDetail = $splash.FindName('Detail')
$splash.Add_MouseLeftButtonDown({ try { $splash.DragMove() } catch {} })
$splash.Show()

# Processa a fila da interface (redesenha a tela de carregamento)
function Invoke-DoEvents {
    $frame = New-Object Windows.Threading.DispatcherFrame
    [void][Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke('Background',
        [Windows.Threading.DispatcherOperationCallback]{ param($f) $f.Continue = $false; $null }, $frame)
    [Windows.Threading.Dispatcher]::PushFrame($frame)
}

$boot = [hashtable]::Synchronized(@{ Step = 'Iniciando...'; Detail = ' '; Target = 6; Done = $false; Error = $null })
$script:splashValue = 0.0

function Update-Splash([double]$Target) {
    $v = $script:splashValue
    if ($v -lt $Target) { $v += [Math]::Max(0.12, ($Target - $v) * 0.045); if ($v -gt $Target) { $v = $Target } }
    $script:splashValue = $v
    if ($sTrack.ActualWidth -gt 0) { $sFill.Width = $sTrack.ActualWidth * $v / 100 }
    $sPct.Text = '{0:N0}%' -f $v
    $sStep.Text = $boot.Step
    $sDetail.Text = $boot.Detail
    Invoke-DoEvents
}
function Set-Splash([double]$Value, [string]$Step = '') {
    if ($Step) { $boot.Step = $Step; $boot.Detail = ' ' }
    $script:splashValue = [Math]::Max($script:splashValue, $Value)
    Update-Splash $script:splashValue
}

# Coleta de informações em segundo plano (a barra continua andando)
$Gather = {
    param($CommonSrc)
    $ErrorActionPreference = 'Stop'
    try {
        . ([scriptblock]::Create($CommonSrc))
        $boot.Step = 'Detectando hardware'; $boot.Detail = 'Processador, placa-mãe e placa de vídeo'; $boot.Target = 22
        $hw = Get-Hardware
        $boot.Hw = $hw

        $boot.Step = 'Procurando drivers mais recentes'
        if ($hw.CpuVendor -eq 'AMD') {
            $boot.Detail = 'Consultando o site da AMD (driver de chipset)'; $boot.Target = 45
            $boot.AmdChipsetUrl = try { Get-AmdChipsetUrl } catch { $null }
        }
        $nv = @{}
        foreach ($g in @($hw.Gpus | Where-Object { $_.Vendor -eq 'NVIDIA' })) {
            $boot.Detail = "Consultando a NVIDIA ($($g.Name))"; $boot.Target = 64
            $nv[$g.DevId] = try { Get-NvidiaDriverInfo $g.DevId } catch { $null }
        }
        $boot.Nvidia = $nv

        $boot.Step = 'Verificando programas instalados'; $boot.Detail = 'Lendo a lista do winget'; $boot.Target = 90
        $boot.Winget = Find-Winget
        $boot.Installed = Get-InstalledPackages $boot.Winget
        $boot.HasWinhance = [bool](Find-Winhance)
        $boot.HasPI = [bool](Find-ProfileInspector)
        $boot.HasLasso = [bool](Find-ProcessLasso)
        $boot.Step = 'Preparando a interface'; $boot.Detail = ' '; $boot.Target = 95
    } catch { $boot.Error = $_.Exception.Message }
    $boot.Done = $true
}

$gRs = [runspacefactory]::CreateRunspace(); $gRs.Open()
$gRs.SessionStateProxy.SetVariable('boot', $boot)
$gPs = [powershell]::Create(); $gPs.Runspace = $gRs
[void]$gPs.AddScript($Gather.ToString()).AddArgument($Common.ToString())
$gHandle = $gPs.BeginInvoke()
while (-not $boot.Done) {
    Update-Splash $boot.Target
    if ($gHandle.IsCompleted -and -not $boot.Done) { $boot.Error = 'a verificação inicial parou inesperadamente'; break }
    Start-Sleep -Milliseconds 15
}
$gPs.Dispose(); $gRs.Dispose()
if ($boot.Error) {
    $splash.Close()
    [void](Show-Message ("Não foi possível iniciar: $($boot.Error)") ('Haycan') ('OK') ('Error'))
    exit 1
}
for ($i = 0; $i -lt 80 -and $script:splashValue -lt 94.5; $i++) { Update-Splash 95; Start-Sleep -Milliseconds 8 }

# ---------------------------------------------------------------- instalador (roda em segundo plano)
$Worker = {
    param($Mode, $Tasks, $Opts, $CommonSrc)
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    . ([scriptblock]::Create($CommonSrc))

    function Log([string]$m) { $sync.Queue.Enqueue(('[{0:HH:mm:ss}] {1}' -f (Get-Date), $m)) }
    # Segunda linha da barra: explica o que a etapa faz (a janela acrescenta a porcentagem e o tempo)
    function Detail([string]$s) { $sync.Detail = $s }
    function Get-StatusHelp([string]$s) {
        switch -Regex ($s) {
            'ponto de restauração'      { return 'Salvando o estado atual do Windows, para poder desfazer se algo der errado' }
            '^Windows Update: prepar'   { return 'Consultando os drivers marcados nos servidores da Microsoft' }
            '^Windows Update: baix'     { return 'Baixando os drivers dos servidores da Microsoft' }
            '^Windows Update: instal'   { return 'O Windows está instalando os drivers; a tela pode piscar' }
            '^Procurando drivers'       { return 'Consultando os servidores da Microsoft' }
            '^Baixando'                 { return 'Conectando ao site do download' }
            '^Extraindo'                { return 'Descompactando os arquivos baixados' }
            '^Siga a janela|escolha as' { return 'Esperando você terminar na janela do instalador que abriu' }
            'perfil do Counter-Strike'  { return 'O NVIDIA Profile Inspector está gravando o perfil no driver' }
            'integridade dos arquivos'  { return 'A Steam está conferindo os arquivos do jogo' }
            '^Fechando'                 { return 'O programa precisa estar fechado para receber as configurações' }
            '^(Importando|Aplicando)'   { return 'Gravando as configurações do preset' }
            '^(Copiando|Restaurando)'   { return 'Copiando os arquivos' }
            '^Apagando'                 { return 'Removendo os arquivos de cache' }
            '^Analisando'               { return 'Calculando o tamanho dos arquivos' }
            '^Instalando'               { return 'O instalador está em execução' }
        }
        ''
    }
    function Status([string]$s, $p = $null) {
        $sync.Status = $s; $sync.Detail = Get-StatusHelp $s
        if ($null -ne $p) { $sync.Progress = [int]"$p" }   # [int]: "-1" como texto não é menor que 0
    }
    # Traduz a saída do winget (português ou inglês) para a segunda linha da barra
    function Show-WingetLine([string]$Line) {
        $l = $Line.Trim()
        if ($l -notmatch '\w{3}' -or $l -match '[\u2580-\u259F]') { return }
        switch -Regex ($l) {
            '^(Downloading|Baixando|Fazendo (o )?download)\b' { Detail 'Baixando o instalador da fonte oficial'; return }
            '\bhash\b'                    { Detail 'Download concluído; conferindo se o arquivo é o original'; return }
            '^(Extracting|Extraindo)'      { Detail 'Descompactando os arquivos baixados'; return }
            '^(Starting package|Iniciando)' { Detail 'Executando o instalador'; return }
            '^(Successfully|.*(êxito|sucesso))' { Detail 'O winget informou que esta etapa deu certo'; return }
            '^(Found|Encontrado)'          { Detail 'Pacote encontrado; preparando o download'; return }
            'licen|Microsoft (is not|não)' { return }
        }
        Detail $l
    }

    function Copy-Robo([string]$From, [string]$To, [string[]]$Extra = @(), [switch]$KeepNewer) {
        $a = @($From, $To, '/E', '/XJ', '/R:1', '/W:1', '/NFL', '/NDL', '/NJH', '/NJS', '/NP') + $Extra
        if ($KeepNewer) { $a += '/XO' }   # não troca arquivos mais novos do PC por versões antigas do backup
        $ErrorActionPreference = 'Continue'
        & robocopy.exe @a | Out-Null
        $c = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        if ($c -ge 8) { throw "falha ao copiar $From (robocopy código $c)" }
    }

    # ---------- Limpeza do sistema ----------
    # Arquivos de uma pasta sem entrar em atalhos de pasta (junções/links), para nunca apagar nada fora dela
    function Get-SafeFiles([string]$Path) {
        if (-not (Test-Path -LiteralPath $Path)) { return }
        $stack = New-Object System.Collections.Stack; $stack.Push($Path)
        while ($stack.Count) {
            $d = $stack.Pop()
            foreach ($i in @(Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue)) {
                if ($i.PSIsContainer) { if (-not ($i.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $stack.Push($i.FullName) } }
                else { $i }
            }
        }
    }
    function Get-CleanSpec([string]$Kind) {
        switch ($Kind) {
            'clean-temp'     { @{ Dirs = @(@([IO.Path]::GetTempPath().TrimEnd('\'), (Join-Path $env:WINDIR 'Temp')) | Select-Object -Unique); Before = (Get-Date).AddHours(-1) } }
            'clean-prefetch' { @{ Dirs = @(Join-Path $env:WINDIR 'Prefetch'); Before = [datetime]::MaxValue } }
            'clean-wucache'  { @{ Dirs = @(Join-Path $env:WINDIR 'SoftwareDistribution\Download'); Before = [datetime]::MaxValue } }
            'clean-thumbs'   { @{ Thumbs = $true } }
            'clean-recycle'  { @{ Recycle = $true } }
        }
    }
    function Get-RecycleDirs {
        $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        foreach ($d in [IO.DriveInfo]::GetDrives()) {
            if ($d.DriveType -eq 'Fixed' -and $d.IsReady) { Join-Path $d.RootDirectory.FullName "`$Recycle.Bin\$sid" }
        }
    }
    function Get-ThumbFiles { @(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer') -Filter 'thumbcache_*.db' -Force -ErrorAction SilentlyContinue) }
    function Get-CleanBytes([string]$Kind) {
        $sp = Get-CleanSpec $Kind
        $sum = 0L
        if ($sp.Recycle) { foreach ($d in Get-RecycleDirs) { foreach ($f in Get-SafeFiles $d) { if ($f.Name -notlike 'desktop.ini') { $sum += $f.Length } } } }
        elseif ($sp.Thumbs) { foreach ($f in Get-ThumbFiles) { $sum += $f.Length } }
        else { foreach ($d in $sp.Dirs) { foreach ($f in Get-SafeFiles $d) { if ($f.LastWriteTime -lt $sp.Before) { $sum += $f.Length } } } }
        $sum
    }
    # Apaga os arquivos (os que estão em uso ficam) e depois as pastas que ficaram vazias
    function Clear-Folder([string]$Path, [datetime]$Before) {
        foreach ($f in Get-SafeFiles $Path) {
            if ($f.LastWriteTime -lt $Before) { try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop } catch {} }
        }
        $dirs = New-Object System.Collections.ArrayList
        $stack = New-Object System.Collections.Stack; $stack.Push($Path)
        while ($stack.Count) {
            $d = $stack.Pop()
            foreach ($i in @(Get-ChildItem -LiteralPath $d -Force -Directory -ErrorAction SilentlyContinue)) {
                [void]$dirs.Add($i.FullName)
                if (-not ($i.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $stack.Push($i.FullName) }
            }
        }
        foreach ($d in ($dirs | Sort-Object Length -Descending)) {
            if (-not (Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue | Select-Object -First 1)) {
                try { [IO.Directory]::Delete($d) } catch {}
            }
        }
    }
    function Invoke-Clean($t) {
        $before = Get-CleanBytes $t.Kind
        $sp = Get-CleanSpec $t.Kind
        Status "$($t.Name)..." -1
        switch ($t.Kind) {
            'clean-recycle' { Clear-RecycleBin -Force -ErrorAction SilentlyContinue }
            'clean-wucache' {
                # O Windows Update guarda os downloads aqui: os serviços precisam parar antes
                $svcs = @(Get-Service wuauserv, bits -ErrorAction SilentlyContinue | Where-Object Status -eq 'Running')
                foreach ($s in $svcs) { Stop-Service -Name $s.Name -Force -ErrorAction SilentlyContinue }
                foreach ($d in $sp.Dirs) { Clear-Folder $d $sp.Before }
                foreach ($s in $svcs) { Start-Service -Name $s.Name -ErrorAction SilentlyContinue }
            }
            'clean-thumbs' {
                # O Explorer trava o cache de miniaturas: fecha, apaga e o Windows abre o Explorer de novo
                Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
                for ($i = 0; $i -lt 10; $i++) {
                    foreach ($f in Get-ThumbFiles) { try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop } catch {} }
                    if (-not (Get-ThumbFiles).Count) { break }
                    Start-Sleep -Milliseconds 300
                }
                Open-Shell
            }
            default { foreach ($d in $sp.Dirs) { Clear-Folder $d $sp.Before } }
        }
        $freed = [math]::Max(0L, $before - (Get-CleanBytes $t.Kind))
        $sync.Freed = [long]$sync.Freed + $freed
        Log "$($t.Name): $(Format-Bytes $freed) liberados."
    }

    # Depois de fechar o Explorer: o Windows costuma reabrir sozinho; se não, reabre aqui
    function Open-Shell {
        Start-Sleep -Seconds 4
        if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) {
            # Reabre a área de trabalho como o usuário (sem administrador)
            $u = (Get-CimInstance Win32_ComputerSystem).UserName
            $tn = 'Haycan - reabrir Explorer'
            Register-ScheduledTask -TaskName $tn -Action (New-ScheduledTaskAction -Execute (Join-Path $env:WINDIR 'explorer.exe')) `
                -Principal (New-ScheduledTaskPrincipal -UserId $u -LogonType Interactive -RunLevel Limited) -Force | Out-Null
            Start-ScheduledTask -TaskName $tn; Start-Sleep -Seconds 2
            Unregister-ScheduledTask -TaskName $tn -Confirm:$false -ErrorAction SilentlyContinue
        }
    }

    # ---- Debloat: aplica as operações de presets\debloat.json direto no Windows, sem outro programa
    function Open-DbKey([string]$Path, [bool]$Create) {
        $hive, $sub = $Path -split '\\', 2
        $h = switch ($hive) { 'HKLM' { 'LocalMachine' } 'HKCU' { 'CurrentUser' } default { 'ClassesRoot' } }
        $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]$h, [Microsoft.Win32.RegistryView]::Registry64)
        try { if ($Create) { $base.CreateSubKey($sub, $true) } else { $base.OpenSubKey($sub, $true) } } finally { $base.Dispose() }
    }
    function Set-DbValue([string]$Path, $Op) {
        # Apagar um valor ou mexer num serviço só faz sentido se a chave já existir
        $key = Open-DbKey $Path ($null -ne $Op.v -and -not $Op.x)
        if (-not $key) { return $(if ($Op.x) { 'nd' } else { 'ok' }) }
        try {
            if ($null -eq $Op.v) { $key.DeleteValue($Op.n, $false) }
            elseif ($Op.t -eq 'S') { $key.SetValue($Op.n, [string]$Op.v, [Microsoft.Win32.RegistryValueKind]::String) }
            else { $key.SetValue($Op.n, [int]$Op.v, [Microsoft.Win32.RegistryValueKind]::DWord) }
        } finally { $key.Dispose() }
        'ok'
    }
    # Devolve 'ok' ou 'nd' (não existe neste PC); qualquer recusa do Windows vira exceção
    function Invoke-DbOp($Op) {
        if ($Op.b -and [Environment]::OSVersion.Version.Build -lt $Op.b) { return 'nd' }
        switch ($Op.op) {
            'reg'   { return Set-DbValue $Op.k $Op }
            'chave' { (Open-DbKey $Op.k $true).Dispose(); return 'ok' }
            'sub' {
                # Mesmo valor em cada subchave (placas de rede, monitores)
                $key = Open-DbKey $Op.k $false
                if (-not $key) { return 'nd' }
                $names = $key.GetSubKeyNames(); $key.Dispose()
                foreach ($n in $names) { [void](Set-DbValue "$($Op.k)\$n" $Op) }
                return 'ok'
            }
            { $_ -in 'bit', 'byte' } {
                $key = Open-DbKey $Op.k $false
                if (-not $key) { return 'nd' }
                try {
                    $b = [byte[]]$key.GetValue($Op.n)
                    if (-not $b -or $b.Length -le $Op.i) { return 'nd' }
                    $b[$Op.i] = if ($Op.op -eq 'byte') { [byte]$Op.v } elseif ($Op.v) { [byte]($b[$Op.i] -bor $Op.m) } else { [byte]($b[$Op.i] -band (255 - $Op.m)) }
                    $key.SetValue($Op.n, $b, [Microsoft.Win32.RegistryValueKind]::Binary)
                } finally { $key.Dispose() }
                return 'ok'
            }
            'lista' {
                # Texto no formato "Nome=1;Outro=0;": troca só o item pedido
                $key = Open-DbKey $Op.k $true
                try {
                    $parts = @("$($key.GetValue($Op.n))" -split ';' | Where-Object { $_ -and $_ -notlike "$($Op.c)=*" }) + "$($Op.c)=$($Op.v)"
                    $key.SetValue($Op.n, (($parts -join ';') + ';'), [Microsoft.Win32.RegistryValueKind]::String)
                } finally { $key.Dispose() }
                return 'ok'
            }
            'tarefa' {
                $svc = New-Object -ComObject Schedule.Service; $svc.Connect()
                try { $task = $svc.GetFolder('\').GetTask($Op.k.TrimStart('\')) } catch { return 'nd' }
                $task.Enabled = $false
                return 'ok'
            }
            'servico' {
                foreach ($s in @(Get-Service -Name $Op.k -ErrorAction SilentlyContinue | Where-Object Status -eq 'Running')) { Restart-Service -InputObject $s -Force -WarningAction SilentlyContinue }
                return 'ok'
            }
            'plano' {
                $ErrorActionPreference = 'Continue'
                if ((powercfg /list | Out-String) -notmatch $Op.g) { powercfg /duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 $Op.g 2>&1 | Out-Null }
                powercfg /setactive $Op.g 2>&1 | Out-Null
                # Alguns notebooks não têm esse plano: os ajustes vão para o plano que já está ativo
                if ($LASTEXITCODE -ne 0) { Log '   O Windows não oferece o plano Desempenho Máximo neste PC; ajustando o plano atual.'; return 'nd' }
                return 'ok'
            }
            'energia' {
                $ErrorActionPreference = 'Continue'
                powercfg /setacvalueindex SCHEME_CURRENT $Op.s $Op.k $Op.ac 2>&1 | Out-Null
                if ($LASTEXITCODE -ne 0) { return 'nd' }
                powercfg /setdcvalueindex SCHEME_CURRENT $Op.s $Op.k $Op.dc 2>&1 | Out-Null
                return 'ok'
            }
            'hibernate-off' {
                $ErrorActionPreference = 'Continue'
                powercfg /hibernate off 2>&1 | Out-Null
                return $(if ($LASTEXITCODE -eq 0) { 'ok' } else { 'nd' })
            }
            'spi' {
                # Aplica na sessão atual o que o registro só valeria no próximo logon. Com "f", envia a estrutura { tamanho, flags }
                if (-not ('HaycanOptimizer.Spi' -as [type])) {
                    Add-Type -Name Spi -Namespace HaycanOptimizer -MemberDefinition @'
[DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", SetLastError = true)] public static extern bool Set(uint action, uint param, uint[] data, uint winIni);
'@
                }
                $data = $null; $u = [uint32]$Op.u
                if ($null -ne $Op.f) { $u = [uint32]8; $data = [uint32[]](8, $Op.f) }
                if (-not [HaycanOptimizer.Spi]::Set([uint32]$Op.a, $u, $data, 0)) { throw (New-Object ComponentModel.Win32Exception ([Runtime.InteropServices.Marshal]::GetLastWin32Error())) }
                return 'ok'
            }
            'dns'        { Get-NetAdapter -Physical | Set-DnsClientServerAddress -ServerAddresses $Op.v; return 'ok' }
            'restore-on' { Enable-ComputerRestore -Drive "$env:SystemDrive\"; return 'ok' }
        }
        throw "operação desconhecida: $($Op.op)"
    }
    # O Windows ignora, sem dar erro, um segundo ponto em menos de 24 horas: tira esse limite só durante a criação e confere se o ponto surgiu
    function New-RestorePoint([string]$Name) {
        $k = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'; $v = 'SystemRestorePointCreationFrequency'
        $last = { [int](Get-ComputerRestorePoint -ErrorAction SilentlyContinue | Measure-Object SequenceNumber -Maximum).Maximum }
        $before = & $last
        $old = (Get-ItemProperty -LiteralPath $k -ErrorAction SilentlyContinue).$v
        try {
            Set-ItemProperty -LiteralPath $k -Name $v -Value 0 -Type DWord
            Checkpoint-Computer -Description $Name -RestorePointType MODIFY_SETTINGS
        } finally {
            if ($null -eq $old) { Remove-ItemProperty -LiteralPath $k -Name $v -ErrorAction SilentlyContinue } else { Set-ItemProperty -LiteralPath $k -Name $v -Value $old -Type DWord }
        }
        if ((& $last) -le $before) { throw 'o Windows não registrou o ponto novo' }
    }
    function Invoke-Debloat($t) {
        Status "Aplicando: $($t.Name)..." -1
        $ok = 0; $nd = 0; $bad = @()
        foreach ($op in $t.Ops) {
            try { if ((Invoke-DbOp $op) -eq 'ok') { $ok++ } else { $nd++ } }
            catch {
                $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
                $bad += "$(if ($op.n) { "$($op.k)\$($op.n)" } elseif ($op.k) { $op.k } else { $op.op }): $($e.Message)"
            }
        }
        if (@($t.Ops | Where-Object op -eq 'energia').Count) { powercfg /setactive SCHEME_CURRENT | Out-Null }
        Log "   $ok ajuste(s) aplicado(s)$(if ($nd) { "; $nd não existe(m) neste PC" })$(if ($bad.Count) { "; $($bad.Count) recusado(s) pelo Windows" })."
        foreach ($b in $bad) { Log "   Recusado: $b" }
        $sync.DbRefused = [int]$sync.DbRefused + $bad.Count
        if ($bad.Count -and -not $ok) { throw 'o Windows recusou todos os ajustes' }
        if ($t.Reinicia) { $sync.NeedReboot = $true }
    }
    # Avisa os programas abertos que as configurações mudaram e recarrega a área de trabalho
    function Update-Desktop {
        Status 'Atualizando a área de trabalho...' -1
        if (-not ('HaycanOptimizer.Broadcast' -as [type])) {
            Add-Type -Name Broadcast -Namespace HaycanOptimizer -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, IntPtr wParam, string lParam, uint flags, uint timeout, out IntPtr result);
'@
        }
        $r = [IntPtr]::Zero
        foreach ($area in 'ImmersiveColorSet', 'intl', 'Policy') { [void][HaycanOptimizer.Broadcast]::SendMessageTimeout([IntPtr]0xFFFF, 0x1A, [IntPtr]::Zero, $area, 2, 1000, [ref]$r) }
        Get-Process explorer, StartMenuExperienceHost -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Open-Shell
    }

    # Backup e restauração do Premiere Pro / After Effects (mesma estrutura dos .bat: PR_Backup e AE_Backup)
    function Invoke-AdobeBackup([string]$App, [string]$Dir, [bool]$Restore) {
        $docs = [Environment]::GetFolderPath('MyDocuments')
        $ad   = Join-Path $env:APPDATA 'Adobe'
        $pf   = Join-Path $env:ProgramFiles 'Adobe'
        $mc   = Join-Path $env:CommonProgramFiles 'Adobe\Plug-ins\7.0\MediaCore'
        $isPr = $App -eq 'pr'
        $nome = if ($isPr) { 'Premiere Pro' } else { 'After Effects' }
        $root = Join-Path $Dir $(if ($isPr) { 'PR_Backup' } else { 'AE_Backup' })
        $verPattern = if ($isPr) { 'Adobe Premiere Pro*' } else { 'Adobe After Effects*' }

        if ($Restore) {
            if (-not (Test-Path -LiteralPath $root)) { throw "não achei o backup em $root" }
            $abertos = if ($isPr) { @(Get-Process 'Adobe Premiere Pro', 'Adobe Media Encoder' -ErrorAction SilentlyContinue) } else { @(Get-Process AfterFX -ErrorAction SilentlyContinue) }
            if ($abertos.Count) { throw "feche o $nome$(if ($isPr) { ' e o Media Encoder' }) antes de restaurar" }
        } else {
            New-Item -ItemType Directory -Force -Path $root | Out-Null
        }

        $items = New-Object Collections.ArrayList
        $add = { param($n, $pc, $bk, $x, $pff) [void]$items.Add([pscustomobject]@{ Name = $n; Pc = $pc; Bk = (Join-Path $root $bk); X = @($x); Pf = [bool]$pff }) }
        $versoes = @(Get-ChildItem -Path $pf -Directory -Filter $verPattern -ErrorAction SilentlyContinue)
        if ($isPr) {
            & $add 'Perfil: preferências, workspaces, atalhos e presets de efeitos' (Join-Path $docs 'Adobe\Premiere Pro') 'Documentos_PremierePro' @('/XD', 'AMERequestDB', 'Adobe Premiere Pro Video Previews', 'Adobe Premiere Pro Audio Previews', '/XF', '*.log') $false
            & $add 'Configurações do AppData' (Join-Path $ad 'Premiere Pro') 'AppData_PremierePro' @('/XD', 'Logs', 'logs', 'SystemCompatibilityReport', '/XF', '*.log') $false
            foreach ($c in 'Motion Graphics Templates', 'Essential Graphics', 'LUTs', 'ExportSettings') { & $add $c (Join-Path $ad "Common\$c") "Common\$c" @() $false }
            & $add 'Presets de exportação do Media Encoder' (Join-Path $docs 'Adobe\Adobe Media Encoder') 'Documentos_MediaEncoder' @('/XF', '*.log') $false
            foreach ($v in $versoes) {
                & $add "$($v.Name): plug-ins" (Join-Path $v.FullName 'PlugIns') "$($v.Name)\PlugIns" @() $true
                & $add "$($v.Name): LUTs do Lumetri" (Join-Path $v.FullName 'Lumetri\LUTs') "$($v.Name)\Lumetri_LUTs" @() $true
            }
            & $add 'Extensões (painéis CEP)' (Join-Path $ad 'CEP\extensions') 'CEP_extensions' @() $false
        } else {
            & $add 'Preferências, workspaces e atalhos' (Join-Path $ad 'After Effects') 'AppData_AfterEffects' @() $false
            foreach ($v in $versoes) {
                foreach ($s in 'Presets', 'Scripts', 'Plug-ins') { & $add "$($v.Name): $s" (Join-Path $v.FullName "Support Files\$s") "$($v.Name)\$s" @() $true }
            }
            if ($Restore) {
                foreach ($d in Get-ChildItem -LiteralPath $root -Directory -Filter 'Documentos_*' -ErrorAction SilentlyContinue) {
                    $real = $d.Name.Substring('Documentos_'.Length)
                    & $add "Documentos: $real" (Join-Path $docs "Adobe\$real") $d.Name @() $false
                }
            } else {
                foreach ($d in Get-ChildItem -Path (Join-Path $docs 'Adobe') -Directory -Filter 'After Effects*' -ErrorAction SilentlyContinue) {
                    & $add "Documentos: $($d.Name)" $d.FullName "Documentos_$($d.Name)" @() $false
                }
            }
        }
        & $add 'Plug-ins compartilhados (MediaCore)' $mc 'Common_MediaCore_Plugins' @() $true

        if ($Restore) {
            # Versões que existem no backup mas não estão instaladas aqui (os .bat também só restauram a mesma versão)
            $instaladas = @($versoes | ForEach-Object { $_.Name })
            foreach ($b in Get-ChildItem -LiteralPath $root -Directory -Filter $verPattern -ErrorAction SilentlyContinue) {
                if ($b.Name -notin $instaladas) { Log "   Aviso: o backup tem plug-ins do $($b.Name), que não está instalado neste PC (ignorado)." }
            }
            if (-not $versoes.Count) { Log "   Aviso: o $nome não está instalado; plug-ins, presets e scripts da pasta do programa não foram restaurados." }
        }

        $i = 0; $ok = 0
        foreach ($it in $items) {
            $i++
            $from, $to = if ($Restore) { $it.Bk, $it.Pc } else { $it.Pc, $it.Bk }
            if (-not (Test-Path -LiteralPath $from)) { continue }
            Status "$(if ($Restore) { 'Restaurando' } else { 'Copiando' }) $nome · $($it.Name)..." ([int](100 * $i / $items.Count))
            Copy-Robo $from $to $it.X -KeepNewer:($Restore -and $it.Pf)
            Log "   ✓ $($it.Name)"
            $ok++
        }
        if (-not $ok) { throw "nada foi copiado: não achei as pastas do $nome$(if ($Restore) { ' no backup' } else { ' neste PC' })" }
        if (-not $Restore) {
            [IO.File]::WriteAllText((Join-Path $root 'haycan-backup.txt'), "Backup do $nome feito em $(Get-Date -Format 'dd/MM/yyyy HH:mm') no PC $env:COMPUTERNAME.", (New-Object Text.UTF8Encoding $false))
            Log "Backup do $nome pronto: $ok itens em $root"
        } else {
            Log "Backup do $nome restaurado: $ok itens."
            $msg = "$nome restaurado. Plugins pagos (Red Giant, Boris FX, Trapcode, Element 3D...) podem precisar ser reativados."
            if (-not $sync.Notices.Contains($msg)) { [void]$sync.Notices.Add($msg) }
        }
    }

    function Save-File([string]$Url, [string]$Name, [string]$Referer) {
        $dir = Join-Path $env:TEMP 'HaycanOptimizer'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $dest = Join-Path $dir $Name
        Log "Baixando $Url"
        Status "Baixando $Name..." 0
        $req = [Net.HttpWebRequest]::Create($Url)
        $req.UserAgent = $UA
        if ($Referer) { $req.Referer = $Referer }
        $resp = $req.GetResponse()
        $done = 0L
        $relogio = [Diagnostics.Stopwatch]::StartNew(); $ultimo = -1000
        try {
            $total = $resp.ContentLength
            $in = $resp.GetResponseStream()
            $out = [IO.File]::Create($dest)
            try {
                $buf = New-Object byte[] (1MB)
                while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                    $out.Write($buf, 0, $n)
                    $done += $n
                    if ($total -gt 0) { $sync.Progress = [int](100 * $done / $total) }
                    if ($relogio.ElapsedMilliseconds - $ultimo -ge 500) {
                        $ultimo = $relogio.ElapsedMilliseconds
                        $de = if ($total -gt 0) { ' de {0:N1} MB' -f ($total / 1MB) } else { ' MB' }
                        Detail ('Baixados {0:N1}{1} ({2:N1} MB/s)' -f ($done / 1MB), $de, ($done / 1MB / [Math]::Max(0.5, $relogio.Elapsed.TotalSeconds)))
                    }
                }
            } finally { $out.Dispose(); $in.Dispose() }
        } finally { $resp.Dispose() }
        Log ('Download concluído ({0:N0} MB)' -f ($done / 1MB))
        $dest
    }

    # Só executa arquivos com assinatura digital válida do fabricante esperado
    function Assert-Signed([string]$File, [string]$Pattern) {
        $s = Get-AuthenticodeSignature -FilePath $File
        if ($s.Status -ne 'Valid') { throw "assinatura digital inválida ($($s.Status)); o arquivo não foi executado" }
        if ($s.SignerCertificate.Subject -notmatch $Pattern) { throw "arquivo assinado por outra empresa: $($s.SignerCertificate.Subject)" }
        Log "Assinatura digital conferida: $($s.SignerCertificate.GetNameInfo('SimpleName', $false))"
    }

    # Arquivo da versão mais recente de um repositório do GitHub
    function Get-RepoAsset([string]$Repo, [string]$Pattern) {
        $rel = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ 'User-Agent' = $UA }
        $asset = @($rel.assets | Where-Object { $_.name -match $Pattern })[0]
        if (-not $asset) { throw "a versão $($rel.tag_name) no GitHub não tem o arquivo esperado" }
        Log "Versão mais recente no GitHub: $($rel.tag_name)"
        $asset
    }
    # Confere com o SHA-256 que o próprio GitHub publica. -Required: sem ele, não aceita o arquivo
    function Assert-RepoHash([string]$File, $Asset, [switch]$Required) {
        if ([string]$Asset.digest -match '^sha256:([0-9a-fA-F]{64})$') {
            if ((Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash -ne $Matches[1]) {
                Remove-Item -LiteralPath $File -Force
                throw 'o arquivo baixado não confere com o publicado no GitHub'
            }
            Log 'Arquivo conferido com o SHA-256 publicado no GitHub.'
        } elseif ($Required) { throw 'o GitHub não informou o SHA-256 do arquivo; ele não foi executado' }
    }

    function Invoke-Installer([string]$File, [string[]]$ArgList) {
        $p = if ($ArgList) { Start-Process -FilePath $File -ArgumentList $ArgList -Wait -PassThru }
             else          { Start-Process -FilePath $File -Wait -PassThru }
        $p.ExitCode
    }

    function Install-WingetPackage([string]$Id, [string]$Name, [switch]$AsUser) {
        if (-not $Opts.Winget) { throw 'winget não encontrado (instale o "Instalador de Aplicativo" pela Microsoft Store)' }
        Status "Instalando $Name..." -1
        Detail 'Procurando o pacote no winget'
        if ($AsUser) {
            # O instalador se recusa a rodar como administrador: roda o winget como o usuário comum,
            # por uma tarefa agendada temporária (apagada no fim)
            $tmpDir = Join-Path $env:TEMP 'HaycanOptimizer'
            New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
            $log = Join-Path $tmpDir ('winget-' + [guid]::NewGuid().ToString('N') + '.log')
            $cmd = "/c `"`"$($Opts.Winget)`" install --id $Id --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity > `"$log`" 2>&1`""
            $taskName = 'HaycanOptimizer-' + [guid]::NewGuid().ToString('N')
            $principal = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
            Register-ScheduledTask -TaskName $taskName -Action (New-ScheduledTaskAction -Execute 'cmd.exe' -Argument $cmd) -Principal $principal -Force | Out-Null
            try {
                Start-ScheduledTask -TaskName $taskName
                Start-Sleep -Seconds 2
                $limite = (Get-Date).AddMinutes(20)
                while ((Get-ScheduledTask -TaskName $taskName).State -eq 'Running' -and (Get-Date) -lt $limite) {
                    Get-Content -LiteralPath $log -Encoding UTF8 -ErrorAction SilentlyContinue |
                        Where-Object { $_ -match '\w{3}' } | Select-Object -Last 1 | ForEach-Object { Show-WingetLine $_ }
                    Start-Sleep -Seconds 1
                }
                # LastTaskResult vem sem sinal (UInt32): converte para o mesmo formato do $LASTEXITCODE
                $c = [int64](Get-ScheduledTaskInfo -TaskName $taskName).LastTaskResult
                if ($c -gt [int]::MaxValue) { $c -= 4294967296 }
                $c = [int]$c
            } finally {
                Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
            }
            $out = if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Encoding UTF8 -ErrorAction SilentlyContinue } else { @() }
            Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
        } else {
            $ErrorActionPreference = 'Continue'
            $out = & $Opts.Winget install --id $Id --exact --source winget --silent `
                     --accept-package-agreements --accept-source-agreements --disable-interactivity 2>&1 |
                     ForEach-Object { Show-WingetLine "$_"; $_ }
            $c = $LASTEXITCODE
            $ErrorActionPreference = 'Stop'
            # 0x8A15007D: pacote de escopo do usuário (ex.: portáteis) não pode ser instalado como administrador
            if ($c -eq -1978335107) {
                Log "$($Name): o winget não permite instalar como administrador; tentando como usuário comum..."
                Install-WingetPackage $Id $Name -AsUser
                return
            }
        }
        @($out | ForEach-Object { "$_".Trim() } |
          Where-Object { $_ -match '\w{3}' -and $_ -notmatch '[\u2580-\u259F]' }) |
          Select-Object -Last 2 | ForEach-Object { Log "   $_" }
        switch ($c) {
            0           { Log "$($Name): instalado." }
            3010        { Log "$($Name): instalado (pede reinício)."; $sync.NeedReboot = $true }
            -1978335189 { Log "$($Name): já está instalado e atualizado." }
            -1978335135 { Log "$($Name): já está instalado." }
            default     { throw "winget retornou o código $c" }
        }
        # Instalado também quando veio como dependência de um preset: a aba Programas mostra "Instalado"
        [void]$sync.Done.Add([pscustomobject]@{ Kind = 'winget'; Name = $Name })
    }

    # Espera (até $Seconds) uma condição, mostrando a mensagem na barra de status
    function Wait-Until([scriptblock]$Test, [int]$Seconds, [string]$Message) {
        Status $Message -1
        for ($i = 0; $i -lt $Seconds; $i += 2) { if (& $Test) { return $true }; Start-Sleep -Seconds 2 }
        [bool](& $Test)
    }

    function Install-Task($t) {
        switch ($t.Kind) {
            'nvidia' {
                $url = $t.Url
                if (-not $url) { $url = (Get-NvidiaDriverInfo $t.DevId).Url }
                if (-not $url) { throw 'a NVIDIA não retornou driver para esta placa' }
                $f = Save-File $url ([IO.Path]::GetFileName($url))
                Assert-Signed $f 'NVIDIA'
                Status 'Instalando driver NVIDIA (a tela pode piscar algumas vezes)...' -1
                $c = Invoke-Installer $f @('-s', '-noreboot')
                Log "Instalador NVIDIA terminou (código $c)."
                $sync.NeedReboot = $true
            }
            'nvapp' {
                $url = Get-NvidiaAppUrl
                if (-not $url) { throw 'não encontrei o link do NVIDIA App' }
                $f = Save-File $url ([IO.Path]::GetFileName($url))
                Assert-Signed $f 'NVIDIA'
                Status 'Siga a janela do NVIDIA App...' -1
                $c = Invoke-Installer $f
                Log "NVIDIA App terminou (código $c). Abra-o para baixar o driver de vídeo."
            }
            'amdgpu' {
                $url = Get-AmdAdrenalinUrl
                if (-not $url) { throw 'não encontrei o link do AMD Software no site da AMD' }
                $f = Save-File $url ([IO.Path]::GetFileName($url)) 'https://www.amd.com/'
                Assert-Signed $f 'Advanced Micro Devices'
                Status 'Siga a janela da AMD: ela detecta sua Radeon e instala o driver...' -1
                Log 'O assistente da AMD abriu: ele detecta a placa de vídeo e instala o driver certo.'
                $c = Invoke-Installer $f
                Log "Assistente AMD terminou (código $c)."
                $sync.NeedReboot = $true
            }
            'amdchipset' {
                $url = if ($t.Url) { $t.Url } else { Get-AmdChipsetUrl }
                if (-not $url) { throw 'não encontrei o link do driver de chipset no site da AMD' }
                $f = Save-File $url ([IO.Path]::GetFileName($url)) 'https://www.amd.com/'
                Assert-Signed $f 'Advanced Micro Devices'
                Status 'Instalando driver de chipset AMD...' -1
                $c = Invoke-Installer $f @('/S')
                Log "Driver de chipset AMD terminou (código $c)."
                $sync.NeedReboot = $true
            }
            'inteldsa' {
                $f = Save-File 'https://dsadata.intel.com/installer' 'Intel-Driver-Support-Assistant.exe'
                Assert-Signed $f 'Intel'
                Status 'Instalando Intel Driver & Support Assistant...' -1
                $c = Invoke-Installer $f @('/passive', '/norestart')
                Log "Intel DSA terminou (código $c). Ele fica na bandeja do Windows e mostra os drivers Intel para atualizar."
            }
            'shaders-verificar' {
                if (Get-Process cs2 -ErrorAction SilentlyContinue) { throw 'feche o CS2 antes' }
                $lib = Find-Cs2Library
                if (-not $lib) { throw 'não achei o CS2 instalado pela Steam' }
                $acf  = Join-Path $lib 'steamapps\appmanifest_730.acf'
                $clog = Join-Path (Find-SteamDir) 'logs\content_log.txt'
                $pos  = if (Test-Path -LiteralPath $clog) { (Get-Item -LiteralPath $clog).Length } else { 0L }
                $flags = { $m = Select-String -LiteralPath $acf -Pattern '"StateFlags"\s+"(\d+)"' -ErrorAction SilentlyContinue; if ($m) { [int]$m.Matches[0].Groups[1].Value } else { 4 } }
                Status 'Verificando a integridade dos arquivos do CS2 pela Steam...' -1
                Log 'Pedindo para a Steam verificar a integridade dos arquivos do CS2 (pode levar alguns minutos)...'
                Start-Process 'steam://validate/730'
                $inicio = Get-Date; $viu = $false; $fim = $false; $flagViu = $false
                while (-not $fim) {
                    Start-Sleep -Seconds 3
                    if (Test-Path -LiteralPath $clog) {
                        $fs = [IO.File]::Open($clog, 'Open', 'Read', 'ReadWrite')
                        try {
                            if ($fs.Length -lt $pos) { $pos = 0L }
                            [void]$fs.Seek($pos, 'Begin')
                            $novo = (New-Object IO.StreamReader($fs)).ReadToEnd()
                            $pos = $fs.Length
                        } finally { $fs.Dispose() }
                        foreach ($ln in ($novo -split "`n")) {
                            if ($ln -notmatch 'AppID 730 state changed : (.*)') { continue }
                            $st = $matches[1].Trim()
                            if ($st -match 'Validat|Verif|Update Running|Update Started|Reconfiguring') { $viu = $true }
                            elseif ($viu -and $st -match '^Fully Installed,?$') { $fim = $true }
                        }
                    }
                    $f = & $flags
                    if ($f -ne 4) { $viu = $true; $flagViu = $true } elseif ($flagViu) { $fim = $true }   # StateFlags 4 = instalado e parado
                    $min = ((Get-Date) - $inicio).TotalMinutes
                    if (-not $viu -and $min -gt 3) {
                        $sync.ShaderVerifyOk = $false
                        Log 'AVISO: não consegui confirmar que a Steam começou a verificação. Confira na Steam se ela terminou.'
                        return
                    }
                    if ($min -gt 90) { throw 'a verificação da Steam passou de 90 minutos' }
                }
                Log 'Steam: verificação dos arquivos do CS2 concluída.'
            }
            'shaders-desligar' {
                Use-NvDrs
                $antesT = [HaycanOptimizer.NvDrs]::Get($NvShaderSize)
                $antesC = [HaycanOptimizer.NvDrs]::Get($NvShaderCache)
                Log "Cache de shaders da NVIDIA agora: tamanho $(Format-NvValue $antesT), cache $(Format-NvValue $antesC)."
                # Guarda os valores antes de mudar, para voltar exatamente como estava mesmo se algo falhar
                Save-ShaderState @{ AntesTamanho = $antesT; AntesCache = $antesC; Desligado = $true }
                [HaycanOptimizer.NvDrs]::Set($NvShaderCache, 0)
                [HaycanOptimizer.NvDrs]::Set($NvShaderSize, 0)
                Log 'Cache de shaders da NVIDIA desligado (o mesmo que "Tamanho do cache de shaders: Desativado" no Painel de Controle da NVIDIA).'
            }
            'shaders-limpar' {
                if (Get-Process cs2 -ErrorAction SilentlyContinue) { throw 'feche o CS2 antes' }
                $lib = Find-Cs2Library
                $steamExe = Join-Path ([string](Find-SteamDir)) 'steam.exe'
                $st = @(Get-Process steam -ErrorAction SilentlyContinue)
                if ($st.Count) {
                    # A Steam abre sozinha no login: espera ela terminar de abrir antes de pedir para fechar
                    try { $idade = ((Get-Date) - $st[0].StartTime).TotalSeconds; if ($idade -lt 60) { Start-Sleep -Seconds ([int](60 - $idade)) } } catch {}
                    Status 'Fechando a Steam...' -1
                    Log 'Fechando a Steam para liberar os arquivos de shader...'
                    if (Test-Path -LiteralPath $steamExe) { Start-Process -FilePath $steamExe -ArgumentList '-shutdown' }
                    $limite = (Get-Date).AddSeconds(60)
                    while ((Get-Process steam -ErrorAction SilentlyContinue) -and (Get-Date) -lt $limite) { Start-Sleep -Seconds 1 }
                }
                Get-Process steam, steamwebhelper, fossilize_replay -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
                $nv = @(Get-Process 'NVIDIA app', 'NVIDIA Overlay', 'NVIDIA Share', 'nvsphelper64', 'NVIDIA Web Helper' -ErrorAction SilentlyContinue)
                if ($nv.Count) { Log 'Fechando o NVIDIA App e o overlay...'; $nv | Stop-Process -Force -ErrorAction SilentlyContinue }
                Start-Sleep -Seconds 2

                Status 'Apagando os shaders...' -1
                $low = Join-Path (Split-Path $env:LOCALAPPDATA) 'LocalLow'
                $alvos = @(
                    (Join-Path $env:LOCALAPPDATA 'NVIDIA\DXCache'), (Join-Path $env:LOCALAPPDATA 'NVIDIA\GLCache'), (Join-Path $low 'NVIDIA\DXCache'),
                    (Join-Path $env:LOCALAPPDATA 'AMD\DxCache'), (Join-Path $env:LOCALAPPDATA 'AMD\DxcCache'), (Join-Path $env:LOCALAPPDATA 'AMD\VkCache'), (Join-Path $env:LOCALAPPDATA 'AMD\GLCache'),
                    (Join-Path $env:LOCALAPPDATA 'Intel\ShaderCache'), (Join-Path $low 'Intel\ShaderCache')
                )
                if ($lib) { $alvos += (Join-Path $lib 'steamapps\shadercache\730') }
                $totN = 0; $totB = 0L; $presos = 0
                foreach ($d in $alvos) {
                    if (-not (Test-Path -LiteralPath $d)) { continue }
                    $antes = @(Get-ChildItem -LiteralPath $d -Recurse -File -Force -ErrorAction SilentlyContinue)
                    Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
                    $sobrou = @(Get-ChildItem -LiteralPath $d -Recurse -File -Force -ErrorAction SilentlyContinue)
                    $n = $antes.Count - $sobrou.Count
                    $b = ($antes | Measure-Object Length -Sum).Sum - ($sobrou | Measure-Object Length -Sum).Sum
                    $totN += $n; $totB += $b; $presos += $sobrou.Count
                    Log ('   {0}: {1} arquivo(s), {2:N0} MB apagados{3}' -f $d, $n, ($b / 1MB), $(if ($sobrou.Count) { " ($($sobrou.Count) em uso, ficaram)" } else { '' }))
                }
                Log ('Shaders apagados: {0} arquivo(s), {1:N0} MB.' -f $totN, ($totB / 1MB))
                if ($presos) { Log "AVISO: $presos arquivo(s) estavam em uso e não puderam ser apagados." }
            }
            'shaders-religar' {
                $s = Get-ShaderState
                if (-not $s -or -not $s.Desligado) { Log 'O cache de shaders da NVIDIA não foi alterado: nada a voltar.'; return }
                Use-NvDrs
                foreach ($par in @(@($NvShaderCache, $s.AntesCache), @($NvShaderSize, $s.AntesTamanho))) {
                    if ($null -eq $par[1] -or [long]$par[1] -lt 0) { [HaycanOptimizer.NvDrs]::Reset($par[0]) }
                    else { [HaycanOptimizer.NvDrs]::Set($par[0], [uint32][long]$par[1]) }
                }
                Save-ShaderState @{ Desligado = $false }
                Log "Cache de shaders da NVIDIA de volta como estava: tamanho $(Format-NvValue $s.AntesTamanho)."
            }
            'winget' { Install-WingetPackage $t.Id $t.Name -AsUser:([bool]$t.AsUser) }
            'setup-exe' {
                $exe = Save-File $t.Url (($t.Name -replace '[^\w\-]', '') + '-setup.exe')
                try {
                    Assert-Signed $exe $t.Signer
                    Status "Instalando $($t.Name)..." -1
                    $c = Invoke-Installer $exe @($t.Args)
                    switch ($c) {
                        0       { Log "$($t.Name): instalado." }
                        3010    { Log "$($t.Name): instalado (pede reinício)."; $sync.NeedReboot = $true }
                        default { throw "o instalador retornou o código $c" }
                    }
                } finally { Remove-Item -LiteralPath $exe -Force -ErrorAction SilentlyContinue }
            }
            'adobe-backup'  { Invoke-AdobeBackup $t.App $t.Dir $false }
            'adobe-restore' { Invoke-AdobeBackup $t.App $t.Dir $true }
            'plugin-setup' {
                # Versão mais recente: link de download lido da página oficial (se falhar, usa o link conhecido)
                $url = $t.Url
                if ($t.Page) {
                    try {
                        $m = [regex]::Match((Get-WebText $t.Page), $t.Pattern)
                        if ($m.Success) { $url = ([Uri]::new([Uri]$t.Page, $m.Value)).AbsoluteUri }
                    } catch { Log "   Não consegui ler a página oficial; usando o link conhecido." }
                }
                if ($t.Process -and (Get-Process $t.Process -ErrorAction SilentlyContinue)) { throw "feche o $($t.Name) antes de instalar" }
                if ($t.Repo) { $asset = Get-RepoAsset $t.Repo $t.AssetPattern; $url = $asset.browser_download_url }
                $f = Save-File $url ([IO.Path]::GetFileName(([Uri]$url).AbsolutePath))
                if ($t.Repo) { Assert-RepoHash $f $asset -Required }
                $hdr = New-Object byte[] 2
                $fs = [IO.File]::OpenRead($f); [void]$fs.Read($hdr, 0, 2); $fs.Close()
                if ($hdr[0] -ne 0x4D -or $hdr[1] -ne 0x5A) { throw 'o arquivo baixado não é um instalador (.exe)' }
                $prod = [Diagnostics.FileVersionInfo]::GetVersionInfo($f).ProductName
                if ($prod -ne $t.Product) { throw "o instalador baixado não é o esperado (produto: '$prod')" }
                Status "Instalando $($t.Name)..." -1
                $c = Invoke-Installer $f @('/S')
                if ($c) { throw "o instalador retornou o código $c" }
                Log "$($t.Name) instalado."
                if ($t.Notice -and -not $sync.Notices.Contains($t.Notice)) { [void]$sync.Notices.Add($t.Notice) }
            }
            'plugin-vc' {
                if (Get-Process AfterFX -ErrorAction SilentlyContinue) { throw 'feche o After Effects antes de instalar' }
                $zip = Save-File $t.Url "$($t.Folder).zip"
                $tmpx = Join-Path $env:TEMP ('HaycanOptimizer\plugin-' + [guid]::NewGuid().ToString('N'))
                try {
                    Expand-Archive -LiteralPath $zip -DestinationPath $tmpx -Force
                    $exe = @(Get-ChildItem -LiteralPath $tmpx -Recurse -Filter *.exe)[0]
                    if (-not $exe) { throw 'o download não tem o instalador' }
                    Assert-Signed $exe.FullName $t.Signer
                    Status "Instalando $($t.Name): escolha as versões do After Effects na janela do instalador..." -1
                    Log "   O instalador do $($t.Name) abriu: marque as versões do After Effects e conclua."
                    $c = Invoke-Installer $exe.FullName @()
                    Log "Instalador do $($t.Name) terminou (código $c)."
                } finally {
                    Remove-Item -LiteralPath $tmpx -Recurse -Force -ErrorAction SilentlyContinue
                    Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
                }
                $msg = 'After Effects: reinicie o programa para os plugins novos aparecerem.'
                if (-not $sync.Notices.Contains($msg)) { [void]$sync.Notices.Add($msg) }
            }
            'plugin-cep' {
                Status "Instalando o plugin $($t.Name)..." -1
                $ext = Join-Path $env:APPDATA 'Adobe\CEP\extensions'
                New-Item -ItemType Directory -Force -Path $ext | Out-Null
                $tmpx = Join-Path $env:TEMP ('HaycanOptimizer\plugin-' + [guid]::NewGuid().ToString('N'))
                Expand-Archive -LiteralPath $t.File -DestinationPath $tmpx -Force
                try {
                    $roots = @(Get-ChildItem -LiteralPath $tmpx -Recurse -Filter manifest.xml |
                               Where-Object { $_.Directory.Name -eq 'CSXS' } | ForEach-Object { $_.Directory.Parent })
                    $bats = @(Get-ChildItem -LiteralPath $tmpx -Recurse -Filter *.bat | Where-Object { $_.Name -match '(?i)install|instal' })
                    if ($roots.Count) {
                        # Pastas de versões antigas que o .bat do plugin apagaria
                        foreach ($b in $bats) {
                            $src = Get-Content -LiteralPath $b.FullName -Raw
                            foreach ($m in [regex]::Matches($src, '(?im)^\s*set\s+"OLD\w*=%APPDATA%\\Adobe\\CEP\\extensions\\([^"\\]+)"')) {
                                $old = Join-Path $ext $m.Groups[1].Value
                                if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Recurse -Force; Log "   Versão antiga removida: $($m.Groups[1].Value)" }
                            }
                        }
                        $bundleOf = { param($d) $mf = Join-Path $d 'CSXS\manifest.xml'
                                      if (Test-Path -LiteralPath $mf) { [regex]::Match((Get-Content -LiteralPath $mf -Raw), 'ExtensionBundleId="([^"]+)"').Groups[1].Value } }
                        foreach ($r in $roots) {
                            # A mesma extensão já instalada em outra pasta: remove para não aparecer duas vezes
                            $id = & $bundleOf $r.FullName
                            if ($id) {
                                foreach ($o in Get-ChildItem -LiteralPath $ext -Directory) {
                                    if ($o.Name -ne $r.Name -and (& $bundleOf $o.FullName) -eq $id) {
                                        Remove-Item -LiteralPath $o.FullName -Recurse -Force
                                        Log "   Cópia anterior removida: $($o.Name)"
                                    }
                                }
                            }
                            $dest = Join-Path $ext $r.Name
                            if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force }
                            Copy-Item -LiteralPath $r.FullName -Destination $dest -Recurse -Force
                            Log "   Extensão copiada para $dest"
                        }
                    }
                    # After Effects: plug-ins (.aex) e scripts (.jsx/.jsxbin) fora das pastas de extensão
                    $rootPaths = @($roots | ForEach-Object { $_.FullName + '\' })
                    $aeFiles = @(Get-ChildItem -LiteralPath $tmpx -Recurse -File | Where-Object { $_.Extension -in '.aex', '.jsx', '.jsxbin' })
                    $aeFiles = @(foreach ($fl in $aeFiles) { $in = $false; foreach ($rp in $rootPaths) { if ($fl.FullName.StartsWith($rp, [StringComparison]::OrdinalIgnoreCase)) { $in = $true } }; if (-not $in) { $fl } })
                    if ($aeFiles.Count) {
                        if (Get-Process AfterFX -ErrorAction SilentlyContinue) { throw 'feche o After Effects antes de instalar' }
                        $aeDirs = @(Get-AeSupportDirs)
                        if (-not $aeDirs.Count) { throw 'After Effects não encontrado neste PC' }
                        foreach ($ad in $aeDirs) {
                            foreach ($fl in $aeFiles) {
                                $to = if ($fl.Extension -eq '.aex') { Join-Path $ad "Plug-ins\$($t.Name)" } else { Join-Path $ad 'Scripts\ScriptUI Panels' }
                                New-Item -ItemType Directory -Force -Path $to | Out-Null
                                Copy-Item -LiteralPath $fl.FullName -Destination $to -Force
                            }
                            Log "   $($aeFiles.Count) arquivo(s) copiados para $ad"
                        }
                    }
                    if ($roots.Count -or $aeFiles.Count) {
                        # já instalado acima
                    } elseif ($bats.Count) {
                        # Sem pasta de extensão: o plugin se instala pelo próprio .bat
                        Log "   Rodando $($bats[0].Name)..."
                        $pr = Start-Process cmd.exe -ArgumentList "/c `"`"$($bats[0].FullName)`" < nul`"" -WorkingDirectory $bats[0].DirectoryName -WindowStyle Hidden -Wait -PassThru
                        Log "   $($bats[0].Name) terminou (código $($pr.ExitCode))."
                    } else {
                        throw 'o zip não tem extensão (pasta CSXS), plug-in .aex, script nem .bat de instalação'
                    }
                    foreach ($rg in Get-ChildItem -LiteralPath $tmpx -Recurse -Filter *.reg) {
                        $ErrorActionPreference = 'Continue'
                        reg.exe import $rg.FullName 2>&1 | Out-Null
                        $rc = $LASTEXITCODE
                        $ErrorActionPreference = 'Stop'
                        Log "   Registro importado: $($rg.Name) (código $rc)"
                    }
                } finally {
                    Remove-Item -LiteralPath $tmpx -Recurse -Force -ErrorAction SilentlyContinue
                }
                # Libera extensões que não são da Adobe Exchange (CSXS.9 a CSXS.14 cobre o Premiere 2019 em diante)
                foreach ($v in 9..14) {
                    $k = "HKCU:\Software\Adobe\CSXS.$v"
                    if (-not (Test-Path $k)) { New-Item -Path $k | Out-Null }
                    Set-ItemProperty -Path $k -Name PlayerDebugMode -Value '1' -Type String
                }
                Log "Plugin $($t.Name) instalado."
                $msg = if ($t.App -eq 'ae') { 'After Effects: reinicie o programa para os plugins novos aparecerem.' }
                       else { 'Premiere Pro: reinicie o programa para os plugins novos aparecerem (Janela > Extensões).' }
                if (-not $sync.Notices.Contains($msg)) { [void]$sync.Notices.Add($msg) }
            }
            'preset-cs2' {
                $pi = Find-ProfileInspector
                if (-not $pi) {
                    Log 'NVIDIA Profile Inspector não encontrado: instalando...'
                    Install-WingetPackage 'Orbmu2k.nvidiaProfileInspector' 'NVIDIA Profile Inspector'
                    $pi = Find-ProfileInspector
                }
                if (-not $pi) { throw 'não encontrei o nvidiaProfileInspector.exe depois de instalar' }
                Status 'Aplicando o perfil do Counter-Strike 2 no driver NVIDIA...' -1
                Log "Usando $pi"
                $p = Start-Process -FilePath $pi -ArgumentList @('-silentImport', "`"$($t.File)`"") -PassThru
                if (-not $p.WaitForExit(90000)) { try { $p.Kill() } catch {}; throw 'o Profile Inspector não respondeu em 90 segundos' }
                if ($p.ExitCode -ne 0) { throw "o Profile Inspector retornou o código $($p.ExitCode)" }
                Log "Perfil `"Counter-strike 2`" aplicado no driver ($($t.Count) configurações)."
            }
            'preset-winhance' {
                $wh = Find-Winhance
                if (-not $wh) {
                    Log 'Winhance não encontrado: instalando...'
                    Install-WingetPackage 'memstechtips.Winhance' 'Winhance'
                    $wh = Find-Winhance
                }
                if (-not $wh) { throw 'não encontrei o Winhance depois de instalar' }
                $dir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Winhance Presets'
                New-Item -ItemType Directory -Force -Path $dir | Out-Null
                $dest = Join-Path $dir 'Meu perfil.winhance'
                Copy-Item -LiteralPath $t.File -Destination $dest -Force
                Start-Process -FilePath $wh
                Start-Process explorer.exe -ArgumentList "/select,`"$dest`""
                Log "Preset do Winhance copiado para: $dest"
                Log 'O Winhance não aceita importação automática: nele, use a opção de importar configuração e escolha o arquivo acima.'
                [void]$sync.Notices.Add("Winhance: abra a opção de importar configuração e escolha `"$dest`".")
            }
            { $_ -like 'clean-*' } { Invoke-Clean $t }
            'debloat' { Invoke-Debloat $t }
            'debloat-fim' { Update-Desktop }
            'preset-steam' {
                $p = Get-Content -LiteralPath $t.File -Raw -Encoding UTF8 | ConvertFrom-Json
                $exe = Find-SteamExe
                if (-not $exe) {
                    Log 'Steam não encontrada: instalando antes de importar o preset...'
                    Install-WingetPackage 'Valve.Steam' 'Steam'
                    $exe = Find-SteamExe
                    if (-not $exe) { $pf = Join-Path ${env:ProgramFiles(x86)} 'Steam\steam.exe'; if (Test-Path -LiteralPath $pf) { $exe = $pf } }
                }
                if (-not $exe) { throw 'não encontrei a Steam depois de instalar' }
                $dir = Split-Path $exe
                $getUsers = {
                    @(Get-ChildItem -LiteralPath (Join-Path $dir 'userdata') -Directory -ErrorAction SilentlyContinue |
                      Where-Object { $_.Name -match '^\d+$' -and $_.Name -ne '0' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'config\localconfig.vdf')) })
                }
                $users = & $getUsers
                if (-not $users.Count) {
                    # Steam recém-instalada: as configurações da conta só existem depois do primeiro login
                    if (-not (Get-Process steam -ErrorAction SilentlyContinue)) { Start-AsUser $exe }
                    Log '   A Steam abriu: faça login nela. O preset é importado assim que o login terminar (espera até 15 minutos).'
                    [void](Wait-Until { (& $getUsers).Count -gt 0 } 900 'Faça login na Steam para importar o preset...')
                    $users = & $getUsers
                    if (-not $users.Count) { throw 'nenhuma conta da Steam neste PC: abra a Steam, faça login e tente de novo' }
                    Start-Sleep -Seconds 10   # deixa a Steam terminar de gravar as configurações da conta
                }
                # A Steam regrava as configurações ao fechar: precisa estar fechada
                $was = [bool](Get-Process steam -ErrorAction SilentlyContinue)
                if ($was) {
                    Status 'Fechando a Steam...' -1
                    Start-Process -FilePath $exe -ArgumentList '-shutdown'
                    for ($i = 0; $i -lt 120 -and (Get-Process steam -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 500 }
                    if (Get-Process steam -ErrorAction SilentlyContinue) { Get-Process steam | Stop-Process -Force; Start-Sleep -Seconds 2 }
                    Start-Sleep -Seconds 1
                }
                Status 'Importando as configurações da Steam...' -1
                $rk = 'HKCU:\Software\Valve\Steam'
                if (-not (Test-Path $rk)) { New-Item -Path $rk -Force | Out-Null }
                foreach ($r in $p.Registro.PSObject.Properties) {
                    $type = if ($r.Value -is [string]) { 'String' } else { 'DWord' }
                    New-ItemProperty -Path $rk -Name $r.Name -Value $r.Value -PropertyType $type -Force | Out-Null
                }
                $run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
                if ($p.IniciarComWindows) { New-ItemProperty -Path $run -Name 'Steam' -Value "`"$exe`" -silent" -PropertyType String -Force | Out-Null }
                else { Remove-ItemProperty -Path $run -Name 'Steam' -ErrorAction SilentlyContinue }
                $h = @{}; foreach ($c in $p.ConfigVdf.PSObject.Properties) { $h[$c.Name] = $c.Value }
                Edit-VdfFile (Join-Path $dir 'config\config.vdf') $h
                foreach ($u in $users) {
                    $h = @{}
                    foreach ($c in $p.LocalConfig.PSObject.Properties) { $h[$c.Name] = $c.Value }
                    foreach ($c in $p.LocalConfigConta.PSObject.Properties) { $h[($c.Name -replace '\{conta\}', $u.Name)] = $c.Value }
                    Edit-VdfFile (Join-Path $u.FullName 'config\localconfig.vdf') $h
                    Log "Steam: configurações aplicadas na conta $($u.Name) (backup: localconfig.vdf.haycan.bak)."
                }
                if ($was) { Start-AsUser $exe; Log 'Steam reaberta.' }
            }
            'preset-discord' {
                $p = Get-Content -LiteralPath $t.File -Raw -Encoding UTF8 | ConvertFrom-Json
                $ldb = Get-DiscordLdbDir
                if (-not (Find-DiscordExe)) {
                    Log 'Discord não encontrado: instalando antes de importar o preset...'
                    Install-WingetPackage 'Discord.Discord' 'Discord'
                }
                if (-not (Test-Path -LiteralPath $ldb)) {
                    # Discord recém-instalado: o banco de configurações só é criado quando ele abre pela primeira vez
                    if (-not (Get-Process Discord -ErrorAction SilentlyContinue)) {
                        $de = Find-DiscordExe
                        if (-not $de) { throw 'não encontrei o Discord depois de instalar' }
                        Start-AsUser $de
                    }
                    Log '   Abrindo o Discord pela primeira vez (ele se atualiza antes de abrir)...'
                    if (-not (Wait-Until { Test-Path -LiteralPath $ldb } 600 'Esperando o Discord abrir pela primeira vez...')) {
                        throw 'o Discord não abriu: abra o Discord uma vez e tente de novo'
                    }
                    Start-Sleep -Seconds 15   # deixa o Discord terminar de criar o banco antes de fechá-lo
                }
                Status 'Fechando o Discord...' -1
                $was = Stop-Discord
                Status 'Importando as configurações do Discord...' -1
                $cur = Read-DiscordStorage
                $vals = @{}
                foreach ($s in $p.Substituir.PSObject.Properties) { $vals[$s.Name] = $s.Value }
                # Voz e clipes: só as opções; volumes de cada pessoa, dispositivos e pasta dos clipes deste PC continuam
                foreach ($s in $p.Mesclar.PSObject.Properties) {
                    if (-not $cur.ContainsKey($s.Name)) { continue }
                    $obj = $null; try { $obj = $cur[$s.Name] | ConvertFrom-Json } catch {}
                    if ($obj) { Merge-JsonObject $obj $s.Value; $vals[$s.Name] = $obj }
                }
                # Atalho de mutar escolhido no programa
                $cfgFile = Join-Path $env:LOCALAPPDATA 'HaycanOptimizer\config.json'
                $hc = try { Get-Content -LiteralPath $cfgFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $null }
                if ($hc -and $hc.PSObject.Properties['DiscordKey'] -and $hc.DiscordKey.Bind -and $vals['keybinds']) {
                    Set-DiscordMuteBind $vals['keybinds'] (ConvertFrom-Json $hc.DiscordKey.Bind)
                    Log "Discord: atalho de mutar = $($hc.DiscordKey.Text)"
                }
                $out = @{}; foreach ($k in $vals.Keys) { $out[$k] = ConvertTo-Json $vals[$k] -Depth 50 -Compress }
                Write-DiscordStorage $out
                $sf = Join-Path $env:APPDATA 'discord\settings.json'
                $sj = if (Test-Path -LiteralPath $sf) { Copy-Item -LiteralPath $sf -Destination "$sf.haycan.bak" -Force; Get-Content -LiteralPath $sf -Raw -Encoding UTF8 | ConvertFrom-Json } else { [pscustomobject]@{} }
                Merge-JsonObject $sj $p.settings
                [IO.File]::WriteAllText($sf, (ConvertTo-Json $sj -Depth 20), (New-Object System.Text.UTF8Encoding($false)))
                Log "Discord: $($out.Count) grupos de configuração importados (backup do banco: Local Storage\leveldb.haycan.bak)."
                if ($was) { $de = Find-DiscordExe; if ($de) { Start-AsUser $de; Log 'Discord reaberto.' } }
            }
            'preset-power' {
                Status 'Importando o plano de energia...' -1
                $plan = Get-Content -LiteralPath $t.File -Raw -Encoding UTF8 | ConvertFrom-Json
                $ErrorActionPreference = 'Continue'
                $has = { (powercfg /list | Out-String) -match $t.Guid }
                if (-not (& $has)) {
                    # Base: Desempenho Máximo; se o Windows não tiver (alguns notebooks), Alto desempenho ou Equilibrado
                    foreach ($base in 'e9a42b02-d5df-448d-aa00-03f14749eb61', '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c', '381b4222-f694-41f0-9685-ff5bb260df2e') {
                        powercfg /duplicatescheme $base $t.Guid 2>&1 | Out-Null
                        if (& $has) { break }
                    }
                }
                if (-not (& $has)) { $ErrorActionPreference = 'Stop'; throw 'o Windows não deixou criar o plano de energia' }
                powercfg /changename $t.Guid $plan.Nome 'Plano de energia importado pelo Haycan' 2>&1 | Out-Null
                $ok = 0; $skip = 0
                foreach ($c in $plan.Configuracoes) {
                    powercfg /setacvalueindex $t.Guid $c.Sub $c.Setting $c.AC 2>&1 | Out-Null
                    $a = $LASTEXITCODE
                    powercfg /setdcvalueindex $t.Guid $c.Sub $c.Setting $c.DC 2>&1 | Out-Null
                    if ($a -eq 0) { $ok++ } else { $skip++ }
                }
                powercfg /setactive $t.Guid 2>&1 | Out-Null
                $act = $LASTEXITCODE
                $ErrorActionPreference = 'Stop'
                if ($act -ne 0) { throw 'o plano foi criado, mas o Windows não deixou ativá-lo' }
                $extra = if ($skip) { "; $skip não se aplicam a este PC e ficaram com o padrão" } else { '' }
                Log "Plano de energia `"$($plan.Nome)`" criado e ativado ($ok configurações aplicadas$extra)."
            }
            'preset-lasso' {
                $pl = Find-ProcessLasso
                if (-not $pl) {
                    Log 'Process Lasso não encontrado: instalando...'
                    Install-WingetPackage 'BitSum.ProcessLasso' 'Process Lasso'
                    $pl = Find-ProcessLasso
                }
                if (-not $pl) { throw 'não encontrei o Process Lasso depois de instalar' }
                Status 'Aplicando as configurações do Process Lasso...' -1
                $cfgDir = Join-Path $env:ProgramData 'ProcessLasso\config'
                New-Item -ItemType Directory -Force -Path $cfgDir | Out-Null
                $cfg = Join-Path $cfgDir 'prolasso.ini'
                # Fecha a interface e o núcleo para que não regravem a configuração antiga
                Get-Process ProcessLasso -ErrorAction SilentlyContinue | Stop-Process -Force
                $svc = Get-Service ProcessGovernor -ErrorAction SilentlyContinue
                if ($svc -and $svc.Status -eq 'Running') { Stop-Service ProcessGovernor -Force }
                Get-Process ProcessGovernor -ErrorAction SilentlyContinue | Stop-Process -Force
                Start-Sleep -Seconds 1
                if (Test-Path -LiteralPath $cfg) {
                    $bak = "$cfg.backup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
                    Copy-Item -LiteralPath $cfg -Destination $bak
                    Log "Configuração anterior salva em $bak"
                }
                $lines = Get-LassoIniLines $t.File $t.Ccds
                if ($t.PowerGuid -and ((powercfg /list | Out-String) -match $t.PowerGuid)) {
                    # O Process Lasso escolhe o plano pelo nome: usa o plano importado pelo preset de energia
                    $lines = @($lines | ForEach-Object { if ($_ -like 'StartWithPowerPlan=*') { "StartWithPowerPlan=$($t.PowerName)" } else { $_ } })
                    Log "Process Lasso vai usar o plano de energia `"$($t.PowerName)`"."
                }
                Set-Content -LiteralPath $cfg -Value $lines -Encoding Unicode
                if ($t.Ccds -le 1) {
                    Log "Processador com 1 CCD: suas regras de afinidade não foram importadas; o cs2.exe usa todas as CPUs menos a 0 e a 1."
                } else {
                    Log "Processador com $($t.Ccds) CCDs: regras de afinidade importadas como estão."
                }
                if ($svc) { Start-Service ProcessGovernor }
                Start-Process -FilePath $pl
                Log 'Configurações do Process Lasso aplicadas.'
            }
            'portable' {
                $url = $t.Url
                if ($t.Repo) {
                    $asset = Get-RepoAsset $t.Repo $(if ($t.AssetPattern) { $t.AssetPattern } else { "^$([regex]::Escape($t.Exe))$" })
                    $url = $asset.browser_download_url
                }
                $dest = Get-PortablePath $t.Folder $t.Exe
                $dir = Split-Path $dest
                $tmp = Save-File $url $(if ($t.Zip) { "$($t.Folder -replace '\s', '').zip" } else { $t.Exe })
                if ($t.Repo) { Assert-RepoHash $tmp $asset }
                $hdr = New-Object byte[] 2
                $fs = [IO.File]::OpenRead($tmp); [void]$fs.Read($hdr, 0, 2); $fs.Close()
                $magic = if ($t.Zip) { @(0x50, 0x4B) } else { @(0x4D, 0x5A) }   # "PK" (zip) ou "MZ" (exe)
                if ($hdr[0] -ne $magic[0] -or $hdr[1] -ne $magic[1]) { throw 'o arquivo baixado não é o esperado: o link pode ter mudado ou deixado de ser público' }
                if (Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($dir + '\', [StringComparison]::OrdinalIgnoreCase) }) {
                    throw "feche o $($t.Name) antes de atualizar"
                }
                New-Item -ItemType Directory -Force -Path $dir | Out-Null
                if ($t.Zip) {
                    Status "Extraindo $($t.Name)..." -1
                    $ex = Join-Path $env:TEMP ("HaycanOptimizer\zip-" + [guid]::NewGuid().ToString('N'))
                    Expand-Archive -LiteralPath $tmp -DestinationPath $ex -Force
                    $found = Get-ChildItem -LiteralPath $ex -Recurse -Filter $t.Exe | Select-Object -First 1
                    if (-not $found) { Remove-Item -LiteralPath $ex -Recurse -Force; throw "o zip não contém $($t.Exe)" }
                    Copy-Item -Path (Join-Path $found.DirectoryName '*') -Destination $dir -Recurse -Force
                    Remove-Item -LiteralPath $ex -Recurse -Force
                    Remove-Item -LiteralPath $tmp -Force
                } else {
                    Move-Item -LiteralPath $tmp -Destination $dest -Force
                }
                $sh = New-Object -ComObject WScript.Shell
                foreach ($lnkDir in [Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop')) {
                    $lnk = $sh.CreateShortcut((Join-Path $lnkDir "$($t.Name).lnk"))
                    $lnk.TargetPath = $dest; $lnk.WorkingDirectory = $dir; $lnk.Save()
                }
                Log "$($t.Name) instalado em $dir (atalhos na Área de Trabalho e no menu Iniciar)."
            }
        }
    }

    function Install-WU([string[]]$Ids) {
        Status 'Windows Update: preparando drivers...' -1
        $session = New-Object -ComObject Microsoft.Update.Session
        $res = $session.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Driver' and IsHidden=0")
        $coll = New-Object -ComObject Microsoft.Update.UpdateColl
        foreach ($u in $res.Updates) {
            if ($Ids -contains $u.Identity.UpdateID) {
                if (-not $u.EulaAccepted) { $u.AcceptEula() }
                [void]$coll.Add($u)
            }
        }
        if ($coll.Count -eq 0) { Log 'Nenhum dos drivers marcados está mais pendente.'; return }
        Status "Windows Update: baixando $($coll.Count) driver(s)..." -1
        $dl = $session.CreateUpdateDownloader(); $dl.Updates = $coll; [void]$dl.Download()
        Status 'Windows Update: instalando drivers...' -1
        $inst = $session.CreateUpdateInstaller(); $inst.Updates = $coll
        $r = $inst.Install()
        for ($i = 0; $i -lt $coll.Count; $i++) {
            $code = $r.GetUpdateResult($i).ResultCode
            $txt = if ($code -eq 2) { 'OK' } else { "falhou (código $code)" }
            Log "   $($coll.Item($i).Title): $txt"
        }
        if ($r.RebootRequired) { $sync.NeedReboot = $true }
    }

    try {
        if ($Mode -eq 'scan') {
            Status 'Procurando drivers no Windows Update (pode levar alguns minutos)...' -1
            Log 'Consultando o Windows Update...'
            $session = New-Object -ComObject Microsoft.Update.Session
            $res = $session.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Driver' and IsHidden=0")
            $list = @(foreach ($u in $res.Updates) {
                [pscustomobject]@{ Id = $u.Identity.UpdateID; Title = $u.Title; SizeMB = [math]::Round($u.MaxDownloadSize / 1MB, 1) }
            })
            $sync.WUResults = $list
            Log "Windows Update: $($list.Count) driver(s) pendente(s)."
            Status 'Pronto.' 0
            return
        }
        if ($Mode -eq 'clean-scan') {
            Status 'Analisando o que pode ser limpo...' -1
            $res = @{}
            foreach ($t in $Tasks) { try { $res[$t.Kind] = Get-CleanBytes $t.Kind } catch { $res[$t.Kind] = -1L } }
            $sync.CleanSizes = $res
            Status 'Pronto.' 0
            return
        }

        if ($Mode -eq 'update') {
            $u = $Tasks[0]
            $novo = "$($u.Dest).novo"
            try {
                Log "Atualizando o Haycan para a versão $($u.Version)"
                $baixado = Save-File $u.Url 'Haycan-atualizacao.exe'
                Status 'Conferindo o arquivo...' -1
                # Confere a cópia que já está na pasta protegida, que é a que vai ser aberta
                Copy-Item -LiteralPath $baixado -Destination $novo -Force
                Remove-Item -LiteralPath $baixado -Force -ErrorAction SilentlyContinue
                if ((Get-FileHash -LiteralPath $novo -Algorithm SHA256).Hash -ne $u.Sha256) { throw 'o arquivo baixado não confere com o do GitHub' }
                $fv = [Diagnostics.FileVersionInfo]::GetVersionInfo($novo)
                if ("$($fv.FileMajorPart).$($fv.FileMinorPart).$($fv.FileBuildPart)" -ne $u.Version) { throw "o arquivo da release é da versão $($fv.FileVersion), não da $($u.Version)" }
                Move-Item -LiteralPath $novo -Destination $u.Dest -Force
                $sync.UpdateError = $null
                Log 'Atualização baixada e conferida.'
                Status 'Pronto.' 0; Detail ''
            } catch {
                $sync.UpdateError = $_.Exception.Message
                Remove-Item -LiteralPath $novo -Force -ErrorAction SilentlyContinue
                Log "ERRO ao atualizar: $($_.Exception.Message)"
                Status 'Não foi possível atualizar.' 0; Detail $_.Exception.Message
            }
            return
        }

        $sync.NeedReboot = $false
        $sync.Notices.Clear()
        $sync.Fails = 0
        $sync.Done.Clear()   # tarefas que terminaram sem erro (a janela desmarca e mostra "Instalado")
        if ($Mode -eq 'debloat') {
            # Debloat: sempre com ponto de restauração; sem ele, nada é alterado
            try {
                Status 'Criando ponto de restauração...' -1
                Enable-ComputerRestore -Drive "$env:SystemDrive\"
                New-RestorePoint 'Haycan - antes do debloat'
                Log 'Ponto de restauração criado: Haycan - antes do debloat.'
            } catch {
                Log "ERRO: não foi possível criar o ponto de restauração ($($_.Exception.Message)). O debloat foi cancelado e nada foi alterado."
                $sync.Fails = 1
                [void]$sync.Notices.Add('O debloat foi cancelado porque o Windows não criou o ponto de restauração. Nenhum ajuste foi aplicado.')
                Status 'Debloat cancelado.' 0
                Detail 'Não foi possível criar o ponto de restauração'
                return
            }
        } elseif ($Opts.RestorePoint) {
            try {
                Status 'Criando ponto de restauração...' -1
                New-RestorePoint 'Haycan'
                Log 'Ponto de restauração criado.'
            } catch {
                Log "Aviso: não foi possível criar o ponto de restauração ($($_.Exception.Message)). A Proteção do Sistema pode estar desligada."
            }
        }

        $wuIds  = @($Tasks | Where-Object { $_.Kind -eq 'wu' } | ForEach-Object { $_.Id })
        $first  = @($Tasks | Where-Object { $_.Kind -ne 'wu' -and $_.Priority -lt 3 })
        $after  = @($Tasks | Where-Object { $_.Kind -ne 'wu' -and $_.Priority -ge 3 })
        $total  = $first.Count + $after.Count + [int]($wuIds.Count -gt 0)
        $n = 0; $fails = 0; $erro = ''

        foreach ($t in $first) {
            $n++; $sync.Item = "Item $n de $total"; Log "==> ($n/$total) $($t.Name)"
            try { Install-Task $t; [void]$sync.Done.Add($t) } catch { $fails++; $erro = "$($t.Name): $($_.Exception.Message)"; Log "ERRO em $erro" }
        }
        if ($wuIds.Count) {
            $n++; $sync.Item = "Item $n de $total"; Log "==> ($n/$total) Drivers do Windows Update"
            try {
                Install-WU $wuIds
                foreach ($t in @($Tasks | Where-Object { $_.Kind -eq 'wu' })) { [void]$sync.Done.Add($t) }
            } catch { $fails++; $erro = "Windows Update: $($_.Exception.Message)"; Log "ERRO no $erro" }
        }
        foreach ($t in $after) {
            $n++; $sync.Item = "Item $n de $total"; Log "==> ($n/$total) $($t.Name)"
            try { Install-Task $t; [void]$sync.Done.Add($t) } catch { $fails++; $erro = "$($t.Name): $($_.Exception.Message)"; Log "ERRO em $erro" }
        }

        $sync.Fails = $fails
        if ($fails) { Log "Concluído com $fails erro(s). Veja as mensagens acima." } else { Log 'Tudo concluído!' }
        if ($sync.NeedReboot) { Log 'Reinicie o computador para concluir as mudanças.' }
        $sync.Item = ''
        Status $(if ($fails) { "Concluído com $fails erro(s)." } else { 'Tudo concluído!' }) 100
        Detail $(if ($fails) { "Último erro: $erro" } else { "$n de $total item(ns) sem erro" })
    } catch {
        Log "ERRO: $($_.Exception.Message)"
        $sync.Item = ''
        Status 'Erro.' 0
        Detail $_.Exception.Message
    }
}

# ---------------------------------------------------------------- detecção de hardware
function Get-VendorIcon([string]$Text) {
    switch -Wildcard ($Text) {
        '*NVIDIA*'   { return 'vendor-nvidia' }
        '*AMD*'      { return 'vendor-amd' }
        '*Radeon*'   { return 'vendor-amd' }
        '*Intel*'    { return 'vendor-intel' }
        '*Gigabyte*' { return 'vendor-gigabyte' }
        '*ASUS*'     { return 'vendor-asus' }
        '*Micro-Star*' { return 'vendor-msi' }
        '*MSI*'      { return 'vendor-msi' }
        '*ASRock*'   { return 'vendor-asrock' }
    }
    ''
}

# ---------------------------------------------------------------- catálogo de programas
$Apps = @(
    @{ Cat = 'Navegadores';            Name = 'Google Chrome';         Id = 'Google.Chrome' }
    @{ Cat = 'Navegadores';            Name = 'Mozilla Firefox';       Id = 'Mozilla.Firefox' }
    @{ Cat = 'Navegadores';            Name = 'Brave';                 Id = 'Brave.Brave' }
    @{ Cat = 'Navegadores';            Name = 'Opera GX';              Id = 'Opera.OperaGX' }
    @{ Cat = 'Comunicação';            Name = 'Discord';               Id = 'Discord.Discord' }
    @{ Cat = 'Comunicação';            Name = 'TeamSpeak 3';           Id = 'TeamSpeakSystems.TeamSpeakClient' }
    @{ Cat = 'Comunicação';            Name = 'TeamSpeak 6';           Id = 'TeamSpeakSystems.TeamSpeakClient.Beta.6' }
    @{ Cat = 'Comunicação';            Name = 'GoLiveBypass';          Id = 'portable.golivebypass'; Kind = 'portable'
       Repo = 'bezumiya/GoLiveBypass'; AssetPattern = '^GoLiveBypass-[\d.]+\.exe$'; Folder = 'GoLiveBypass'; Exe = 'GoLiveBypass.exe'
       Note = "Devolve a transmissão de tela (Go Live) e a câmera do Discord no Brasil, com um túnel de rede só para o Discord.`nPrograma de terceiros sem assinatura digital: alguns antivírus podem acusar. O uso pode violar os termos do Discord." }
    @{ Cat = 'Jogos';                  Name = 'Steam';                 Id = 'Valve.Steam' }
    @{ Cat = 'Jogos';                  Name = 'Epic Games';            Id = 'EpicGames.EpicGamesLauncher' }
    @{ Cat = 'Jogos';                  Name = 'FACEIT Anti-Cheat';     Id = 'FACEITLTD.FACEITAC' }
    @{ Cat = 'Jogos';                  Name = 'Gamers Club AC';        Id = 'gamersclub.anticheat'; Kind = 'setup'
       Url = 'https://acupdate.gamersclub.com.br/download'; Signer = 'EMAC LAB SOFTWARE'; Product = '^Gamers Club Anti-Cheat'
       Args = @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-') }
    @{ Cat = 'Meus programas';         Name = 'Cebolão';               Id = 'portable.cebolao'; Kind = 'portable'
       Repo = 'haycanz/cebolao'; Folder = 'Cebolao'; Exe = 'cebolao.exe' }
    @{ Cat = 'Meus programas';         Name = 'Clipes Twitch';         Id = 'portable.clipes-twitch'; Kind = 'portable'
       Url = 'https://drive.usercontent.google.com/download?id=1zGbz_hHzTy-vqI7pgASbDWeE0n4DsUJS&export=download&confirm=t'
       Folder = 'Clipes Twitch'; Exe = 'clipes-twitch.exe' }
    @{ Cat = 'Meus programas';         Name = 'Deck';                  Id = 'portable.deck'; Kind = 'portable'
       Url = 'https://drive.usercontent.google.com/download?id=1WDJjfL5H271VZocKD5kepQKUVA29qNk9&export=download&confirm=t'
       Folder = 'Deck'; Exe = 'deck.exe' }
    @{ Cat = 'Meus programas';         Name = 'Campath Automático';    Id = 'portable.campath'; Kind = 'portable'
       Repo = 'haycanz/campath'; AssetPattern = '^CampathAutomatico-v[\d.]+-win64\.zip$'; Zip = $true
       Folder = 'CampathAutomatico'; Exe = 'CampathAutomatico.exe'
       Note = "Cria campaths, POVs e transições a partir de demos do CS2. Precisa do CS2 instalado.`nNo primeiro uso, baixa o HLAE e o FFmpeg (cerca de 130 MB)." }
    @{ Cat = 'Otimização';             Name = 'Winhance';              Id = 'memstechtips.Winhance' }
    @{ Cat = 'Otimização';             Name = 'NVIDIA Profile Inspector'; Id = 'Orbmu2k.nvidiaProfileInspector' }
    @{ Cat = 'Otimização';             Name = 'Process Lasso';         Id = 'BitSum.ProcessLasso' }
    @{ Cat = 'Otimização';             Name = 'MSI Afterburner';       Id = 'Guru3D.Afterburner' }
    @{ Cat = 'Otimização';             Name = 'CPU-Z';                 Id = 'CPUID.CPU-Z' }
    @{ Cat = 'Otimização';             Name = 'DDU';                   Id = 'Wagnardsoft.DisplayDriverUninstaller' }
    @{ Cat = 'Gravação e mídia';       Name = 'OBS Studio';            Id = 'OBSProject.OBSStudio' }
    @{ Cat = 'Gravação e mídia';       Name = 'Spotify';               Id = 'Spotify.Spotify'; AsUser = $true }
    @{ Cat = 'Gravação e mídia';       Name = 'VLC';                   Id = 'VideoLAN.VLC' }
    @{ Cat = 'Gravação e mídia';       Name = 'Twitch Downloader';     Id = 'portable.twitchdownloader'; Kind = 'portable'
       Repo = 'lay295/TwitchDownloader'; AssetPattern = '^TwitchDownloaderGUI-.*-Windows-x64\.zip$'; Zip = $true
       Folder = 'TwitchDownloader'; Exe = 'TwitchDownloaderWPF.exe' }
    @{ Cat = 'Utilitários';            Name = 'Visual Studio Code';    Id = 'Microsoft.VisualStudioCode' }
    @{ Cat = 'Utilitários';            Name = 'Everything';            Id = 'voidtools.Everything' }
    @{ Cat = 'Utilitários';            Name = '7-Zip';                 Id = '7zip.7zip' }
    @{ Cat = 'Utilitários';            Name = 'WinRAR';                Id = 'RARLab.WinRAR' }
    @{ Cat = 'Utilitários';            Name = 'Transmission';          Id = 'Transmission.Transmission' }
    @{ Cat = 'Bibliotecas para jogos'; Name = 'Visual C++ (x64)';      Id = 'Microsoft.VCRedist.2015+.x64' }
    @{ Cat = 'Bibliotecas para jogos'; Name = 'Visual C++ (x86)';      Id = 'Microsoft.VCRedist.2015+.x86'; Icon = 'Microsoft.VCRedist.2015+.x64' }
    @{ Cat = 'Bibliotecas para jogos'; Name = 'DirectX';               Id = 'Microsoft.DirectX' }
    @{ Cat = 'Bibliotecas para jogos'; Name = '.NET Desktop 8';        Id = 'Microsoft.DotNet.DesktopRuntime.8' }
)

# ---------------------------------------------------------------- interface
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Haycan" Height="860" Width="1180" MinHeight="620" MinWidth="960"
        WindowStartupLocation="CenterScreen" Background="#000000" Foreground="#F5F5F5"
        FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13" UseLayoutRounding="True">
  <WindowChrome.WindowChrome>
    <WindowChrome CaptionHeight="44" ResizeBorderThickness="6" GlassFrameThickness="0" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </WindowChrome.WindowChrome>

  <Window.Resources>
    <SolidColorBrush x:Key="Accent" Color="#4F8CFF"/>
    <FontFamily x:Key="Icons">Segoe Fluent Icons, Segoe MDL2 Assets</FontFamily>

    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="8"/>
      <Setter Property="MinWidth" Value="8"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Track x:Name="PART_Track" IsDirectionReversed="True">
              <Track.Thumb>
                <Thumb>
                  <Thumb.Template>
                    <ControlTemplate TargetType="Thumb"><Border CornerRadius="4" Background="#323232"/></ControlTemplate>
                  </Thumb.Template>
                </Thumb>
              </Track.Thumb>
            </Track>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Foreground" Value="#F5F5F5"/>
      <Setter Property="Background" Value="#262626"/>
      <Setter Property="Padding" Value="16,9"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="10" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.82"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.65"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Primary" TargetType="Button" BasedOn="{StaticResource Btn}">
      <Setter Property="Background" Value="#4F8CFF"/>
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style x:Key="Link" TargetType="Button" BasedOn="{StaticResource Btn}">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#4F8CFF"/>
      <Setter Property="Padding" Value="0,4"/>
      <Setter Property="HorizontalAlignment" Value="Left"/>
    </Style>
    <Style x:Key="Caption" TargetType="Button">
      <Setter Property="Width" Value="46"/>
      <Setter Property="Height" Value="44"/>
      <Setter Property="Foreground" Value="#BDBDBD"/>
      <Setter Property="FontFamily" Value="{StaticResource Icons}"/>
      <Setter Property="FontSize" Value="10"/>
      <Setter Property="WindowChrome.IsHitTestVisibleInChrome" Value="True"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="Transparent"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#262626"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="CaptionClose" TargetType="Button" BasedOn="{StaticResource Caption}">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="Transparent"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#C42B1C"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Nav" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#A0A0A0"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="Medium"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Margin" Value="0,0,0,4"/>
      <Setter Property="GroupName" Value="nav"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" CornerRadius="10" Background="Transparent" Padding="14,11">
              <Grid>
                <StackPanel Orientation="Horizontal">
                  <TextBlock Text="{TemplateBinding Tag}" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="16" VerticalAlignment="Center" Width="22"/>
                  <ContentPresenter Margin="12,0,0,0" VerticalAlignment="Center"/>
                </StackPanel>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#1C1C1C"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="Background" Value="#262626"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Seg" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#A0A0A0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" CornerRadius="7" Background="Transparent" Padding="11,5">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#202020"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="Background" Value="#2A2A2A"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Chip" TargetType="CheckBox">
      <Setter Property="Foreground" Value="#A0A0A0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Border x:Name="b" CornerRadius="7" Background="Transparent" Padding="10,5">
              <StackPanel Orientation="Horizontal">
                <Ellipse x:Name="d" Width="8" Height="8" Margin="0,0,7,0" VerticalAlignment="Center" Opacity="0.3"
                         Fill="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}"/>
                <ContentPresenter VerticalAlignment="Center"/>
              </StackPanel>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#202020"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="Background" Value="#2A2A2A"/>
                <Setter TargetName="d" Property="Opacity" Value="1"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="SegBox" TargetType="Border">
      <Setter Property="Background" Value="#131313"/>
      <Setter Property="BorderBrush" Value="#222222"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="9"/>
      <Setter Property="Padding" Value="3"/>
      <Setter Property="Margin" Value="0,0,10,8"/>
    </Style>
    <Style x:Key="EvItem" TargetType="ListBoxItem">
      <Setter Property="Margin" Value="0,0,8,6"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Foreground" Value="#F5F5F5"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Border x:Name="b" Background="#131313" BorderBrush="#222222" BorderThickness="1" CornerRadius="10" Padding="14,10">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#1D1D1D"/></Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="b" Property="Background" Value="#121C33"/>
                <Setter TargetName="b" Property="BorderBrush" Value="#4F8CFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="FindItem" TargetType="ListBoxItem">
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Border x:Name="b" Background="Transparent" CornerRadius="8" Padding="12,8">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#222222"/></Trigger>
              <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="#2C2C2C"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="#131313"/>
      <Setter Property="BorderBrush" Value="#222222"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="14"/>
      <Setter Property="Padding" Value="18,14"/>
    </Style>

    <Style x:Key="Switch" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Grid Width="44" Height="24" Background="Transparent">
              <Border x:Name="track" CornerRadius="12" Background="#303030"/>
              <Ellipse x:Name="thumb" Width="16" Height="16" Fill="#CECECE" HorizontalAlignment="Left" Margin="4,0,0,0"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="track" Property="Background" Value="#4F8CFF"/>
                <Setter TargetName="thumb" Property="Fill" Value="White"/>
                <Setter TargetName="thumb" Property="HorizontalAlignment" Value="Right"/>
                <Setter TargetName="thumb" Property="Margin" Value="0,0,4,0"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Tile" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Foreground" Value="#F5F5F5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Border x:Name="b" Height="68" Margin="0,0,12,12" CornerRadius="12" Background="#131313"
                    BorderBrush="#222222" BorderThickness="1.5" Padding="14,0,12,0">
              <Grid>
                <ContentPresenter VerticalAlignment="Center"/>
                <Border x:Name="tick" Width="20" Height="20" CornerRadius="10" Background="#4F8CFF"
                        HorizontalAlignment="Right" VerticalAlignment="Center" Visibility="Collapsed">
                  <Path Data="M5,10 L8.5,13.5 L15,6.5" Stroke="White" StrokeThickness="2" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
                </Border>
                <Border x:Name="ring" Width="20" Height="20" CornerRadius="10" BorderBrush="#3E3E3E" BorderThickness="1.5"
                        HorizontalAlignment="Right" VerticalAlignment="Center"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#1E1E1E"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="BorderBrush" Value="#4F8CFF"/>
                <Setter TargetName="b" Property="Background" Value="#121C33"/>
                <Setter TargetName="tick" Property="Visibility" Value="Visible"/>
                <Setter TargetName="ring" Property="Visibility" Value="Collapsed"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.5"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ProgressBar">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ProgressBar">
            <Grid>
              <Border x:Name="PART_Track" CornerRadius="3" Background="#262626"/>
              <Border x:Name="PART_Indicator" CornerRadius="3" Background="#4F8CFF" HorizontalAlignment="Left"/>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="H1" TargetType="TextBlock">
      <Setter Property="FontSize" Value="32"/>
      <Setter Property="FontWeight" Value="ExtraBold"/>
    </Style>
    <Style x:Key="Sub" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#929292"/>
      <Setter Property="Margin" Value="0,4,0,20"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="Small" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#858585"/>
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
  </Window.Resources>

  <Border x:Name="RootBorder">
  <Grid>
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="228"/>
      <ColumnDefinition Width="*"/>
    </Grid.ColumnDefinitions>

    <!-- Barra lateral -->
    <Border Grid.Column="0" Background="#111111" BorderBrush="#1C1C1C" BorderThickness="0,0,1,0">
      <DockPanel Margin="14,0,14,16">
        <!-- Busca geral (fica na altura da barra de título, por isso o IsHitTestVisibleInChrome) -->
        <Border x:Name="FindBar" DockPanel.Dock="Top" Height="38" Margin="0,16,0,18" Background="#1C1C1C" BorderBrush="#2A2A2A" BorderThickness="1" CornerRadius="10"
                Padding="12,0,10,0" Cursor="IBeam" WindowChrome.IsHitTestVisibleInChrome="True">
          <Grid>
            <TextBlock Text="&#xE721;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="14" Foreground="#858585" VerticalAlignment="Center" IsHitTestVisible="False"/>
            <TextBlock x:Name="FindHint" Text="Buscar no programa" Foreground="#757575" VerticalAlignment="Center" Margin="26,0,0,0" IsHitTestVisible="False"/>
            <TextBox x:Name="FindBox" Background="Transparent" BorderThickness="0" Foreground="#F5F5F5" CaretBrush="#F5F5F5" Margin="24,0,0,0" VerticalContentAlignment="Center"
                     ToolTip="Ctrl+F" AutomationProperties.Name="Buscar no programa"/>
          </Grid>
        </Border>

        <StackPanel DockPanel.Dock="Bottom" Margin="12,0,8,2">
          <StackPanel Orientation="Horizontal">
            <Border x:Name="SidePill" CornerRadius="9" Background="#262626" Padding="7,1" MinWidth="20" VerticalAlignment="Center">
              <TextBlock x:Name="SideCount" Text="0" FontSize="11" FontWeight="SemiBold" Foreground="#4F8CFF" HorizontalAlignment="Center"/>
            </Border>
            <TextBlock x:Name="SideLabel" Text="selecionados" FontSize="12" Foreground="#A0A0A0" Margin="8,0,0,0" VerticalAlignment="Center"/>
          </StackPanel>
          <TextBlock x:Name="SideDetail" Text="" Foreground="#656565" FontSize="11" Margin="0,6,0,0" TextWrapping="Wrap"/>
        </StackPanel>

        <StackPanel>
          <RadioButton x:Name="NavHome"    Style="{StaticResource Nav}" Tag="&#xE80F;" Content="Visão geral" IsChecked="True"/>
          <RadioButton x:Name="NavDrivers" Style="{StaticResource Nav}" Tag="&#xE950;" Content="Drivers"/>
          <RadioButton x:Name="NavApps"    Style="{StaticResource Nav}" Tag="&#xE71D;" Content="Programas"/>
          <RadioButton x:Name="NavDebloat" Style="{StaticResource Nav}" Tag="&#xE74D;" Content="Debloat"/>
          <RadioButton x:Name="NavClean"   Style="{StaticResource Nav}" Tag="&#xEA99;" Content="Limpeza"/>
          <RadioButton x:Name="NavPresets" Style="{StaticResource Nav}" Tag="&#xE7FC;" Content="Presets"/>
          <RadioButton x:Name="NavBench"   Style="{StaticResource Nav}" Tag="&#xEC4A;" Content="Benchmark"/>
          <RadioButton x:Name="NavEvents"  Style="{StaticResource Nav}" Tag="&#xE7BA;" Content="Eventos"/>
          <RadioButton x:Name="NavPlugins" Style="{StaticResource Nav}" Tag="&#xE78A;" Content="Edição"/>
          <RadioButton x:Name="NavBackup"  Style="{StaticResource Nav}" Tag="&#xE777;" Content="Backup"/>
          <RadioButton x:Name="NavLog"     Style="{StaticResource Nav}" Tag="&#xE9D9;" Content="Registro"/>
        </StackPanel>
      </DockPanel>
    </Border>

    <!-- Resultados da busca geral, por cima das páginas -->
    <Border x:Name="FindPanel" Grid.ColumnSpan="2" Panel.ZIndex="10" Width="440" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="14,60,0,0" Padding="6"
            Background="#181818" BorderBrush="#333333" BorderThickness="1" CornerRadius="12" Visibility="Collapsed">
      <Border.Effect><DropShadowEffect BlurRadius="28" ShadowDepth="4" Opacity="0.7" Color="Black"/></Border.Effect>
      <StackPanel>
        <ListBox x:Name="FindList" Background="Transparent" BorderThickness="0" Padding="0" MaxHeight="430" Focusable="False"
                 ScrollViewer.HorizontalScrollBarVisibility="Disabled" ScrollViewer.CanContentScroll="False"/>
        <TextBlock x:Name="FindNone" Foreground="#929292" Margin="12,10" TextWrapping="Wrap" Visibility="Collapsed"/>
      </StackPanel>
    </Border>

    <!-- Conteúdo -->
    <Grid Grid.Column="1">
      <Grid.RowDefinitions>
        <RowDefinition Height="60"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>

      <Border Grid.Row="0" Background="#0A0A0A" Height="44" VerticalAlignment="Top"/>
      <StackPanel Grid.Row="0" Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Top">
        <Border Background="#161616" CornerRadius="13" Padding="11,5" Margin="0,0,10,0" VerticalAlignment="Center" ToolTip="O programa está rodando com permissão de administrador">
          <StackPanel Orientation="Horizontal">
            <TextBlock Text="&#xEA18;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="#4F8CFF" VerticalAlignment="Center" Margin="0,0,7,0"/>
            <TextBlock Text="Administrador" FontSize="11.5" FontWeight="SemiBold" Foreground="#C4C4C4" VerticalAlignment="Center"/>
          </StackPanel>
        </Border>
        <Button x:Name="MinBtn"   Style="{StaticResource Caption}" Content="&#xE921;"/>
        <Button x:Name="MaxBtn"   Style="{StaticResource Caption}" Content="&#xE922;"/>
        <Button x:Name="CloseBtn" Style="{StaticResource CaptionClose}" Content="&#xE8BB;"/>
      </StackPanel>

      <!-- Visão geral -->
      <ScrollViewer x:Name="PageHome" Grid.Row="1" VerticalScrollBarVisibility="Auto">
        <StackPanel Margin="36,0,36,24">
          <Border x:Name="UpdBar" Style="{StaticResource Card}" BorderBrush="#4F8CFF" Margin="0,4,0,12" Visibility="Collapsed">
            <DockPanel>
              <Button x:Name="UpdBtn" DockPanel.Dock="Right" Style="{StaticResource Primary}" Content="Atualizar agora" VerticalAlignment="Center" Margin="16,0,0,0"/>
              <TextBlock Text="&#xE896;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="20" Foreground="#4F8CFF" VerticalAlignment="Center" Margin="0,0,14,0"/>
              <StackPanel VerticalAlignment="Center">
                <TextBlock x:Name="UpdTitle" FontSize="14" FontWeight="SemiBold" TextWrapping="Wrap"/>
                <TextBlock x:Name="UpdSub" FontSize="12" Foreground="#A3A3A3" TextWrapping="Wrap" Margin="0,2,0,0"/>
              </StackPanel>
            </DockPanel>
          </Border>
          <TextBlock Text="Bom te ver de volta." FontSize="15" FontWeight="Medium" Margin="0,8,0,0"/>
          <TextBlock x:Name="HeroTitle" FontSize="44" FontWeight="ExtraBold" Foreground="#FFFFFF" TextWrapping="Wrap" Margin="-2,0,0,0"/>
          <StackPanel Orientation="Horizontal" Margin="0,4,0,24">
            <TextBlock x:Name="HeroIcon" Text="&#xE930;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="17" Foreground="#4F8CFF" VerticalAlignment="Center" Margin="0,0,10,0"/>
            <TextBlock x:Name="HeroSub" FontSize="14" Foreground="#A3A3A3" VerticalAlignment="Center"/>
          </StackPanel>
          <UniformGrid Columns="4" Margin="-6,0,-6,0">
            <Border Style="{StaticResource Card}" Margin="6">
              <Grid>
                <StackPanel>
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xE950;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Foreground="#A3A3A3" VerticalAlignment="Center" Margin="0,0,9,0"/>
                    <TextBlock Text="CPU" FontWeight="SemiBold" VerticalAlignment="Center"/>
                  </StackPanel>
                  <TextBlock x:Name="CpuUse" Text="–" FontSize="24" FontWeight="Bold" Margin="0,7,0,0"/>
                  <TextBlock Text="Em uso" FontSize="12" Foreground="#929292" Margin="0,1,0,0"/>
                </StackPanel>
                <TextBlock x:Name="CpuClock" FontSize="12" Foreground="#929292" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,2,0,0" ToolTip="Média dos núcleos agora, como no Gerenciador de Tarefas"/>
                <Polyline x:Name="CpuLine" Stroke="#4F8CFF" StrokeThickness="1.8" StrokeLineJoin="Round" Width="48" Height="24" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="0,0,0,20"/>
              </Grid>
            </Border>
            <Border Style="{StaticResource Card}" Margin="6">
              <Grid>
                <StackPanel>
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xE964;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Foreground="#A3A3A3" VerticalAlignment="Center" Margin="0,0,9,0"/>
                    <TextBlock Text="RAM" FontWeight="SemiBold" VerticalAlignment="Center"/>
                  </StackPanel>
                  <TextBlock x:Name="RamUse" Text="–" FontSize="24" FontWeight="Bold" Margin="0,7,0,0"/>
                  <TextBlock x:Name="RamSub" Text="" FontSize="12" Foreground="#929292" Margin="0,1,0,0"/>
                </StackPanel>
                <TextBlock x:Name="RamClock" FontSize="12" Foreground="#929292" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,2,0,0" ToolTip="Frequência em que a memória RAM está funcionando (MT/s no Gerenciador de Tarefas)"/>
                <Polyline x:Name="RamLine" Stroke="#4F8CFF" StrokeThickness="1.8" StrokeLineJoin="Round" Width="48" Height="24" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="0,0,0,20"/>
              </Grid>
            </Border>
            <Border Style="{StaticResource Card}" Margin="6">
              <Grid>
                <StackPanel>
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xE7F4;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Foreground="#A3A3A3" VerticalAlignment="Center" Margin="0,0,9,0"/>
                    <TextBlock Text="GPU" FontWeight="SemiBold" VerticalAlignment="Center"/>
                  </StackPanel>
                  <TextBlock x:Name="GpuUse" Text="–" FontSize="24" FontWeight="Bold" Margin="0,7,0,0"/>
                  <TextBlock Text="Em uso" FontSize="12" Foreground="#929292" Margin="0,1,0,0"/>
                </StackPanel>
                <Polyline x:Name="GpuLine" Stroke="#4F8CFF" StrokeThickness="1.8" StrokeLineJoin="Round" Width="48" Height="24" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="0,0,0,20"/>
              </Grid>
            </Border>
            <Border Style="{StaticResource Card}" Margin="6">
              <Grid>
                <StackPanel>
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xEDA2;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Foreground="#A3A3A3" VerticalAlignment="Center" Margin="0,0,9,0"/>
                    <TextBlock Text="Disco" FontWeight="SemiBold" VerticalAlignment="Center"/>
                  </StackPanel>
                  <TextBlock x:Name="DiskUse" Text="–" FontSize="24" FontWeight="Bold" Margin="0,7,0,0"/>
                  <TextBlock x:Name="DiskSub" Text="" FontSize="12" Foreground="#929292" Margin="0,1,0,0"/>
                </StackPanel>
                <ProgressBar x:Name="DiskBar" Width="48" Height="5" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="0,0,0,28"/>
              </Grid>
            </Border>
          </UniformGrid>
          <UniformGrid Columns="3" Margin="-6,0,-6,0">
            <Border Style="{StaticResource Card}" Margin="6">
              <StackPanel>
                <DockPanel>
                  <ContentControl x:Name="CpuIcon" DockPanel.Dock="Right" Width="36" Height="36"/>
                  <TextBlock Text="PROCESSADOR" Style="{StaticResource Small}" VerticalAlignment="Center"/>
                </DockPanel>
                <TextBlock x:Name="CpuText" FontSize="17" FontWeight="SemiBold" TextWrapping="Wrap" Margin="0,10,0,4"/>
                <TextBlock x:Name="CpuSub" Foreground="#929292"/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}" Margin="6">
              <StackPanel>
                <DockPanel>
                  <ContentControl x:Name="BoardIcon" DockPanel.Dock="Right" Width="36" Height="36"/>
                  <TextBlock Text="PLACA-MÃE" Style="{StaticResource Small}" VerticalAlignment="Center"/>
                </DockPanel>
                <TextBlock x:Name="BoardText" FontSize="17" FontWeight="SemiBold" TextWrapping="Wrap" Margin="0,10,0,4"/>
                <TextBlock x:Name="BoardSub" Foreground="#929292"/>
                <Button x:Name="BoardBtn" Style="{StaticResource Link}" Content="Página de suporte  &#x2192;" Margin="0,6,0,0"/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}" Margin="6">
              <StackPanel>
                <DockPanel>
                  <ContentControl x:Name="GpuIcon" DockPanel.Dock="Right" Width="36" Height="36"/>
                  <TextBlock Text="PLACA DE VÍDEO" Style="{StaticResource Small}" VerticalAlignment="Center"/>
                </DockPanel>
                <TextBlock x:Name="GpuText" FontSize="17" FontWeight="SemiBold" TextWrapping="Wrap" Margin="0,10,0,4"/>
                <TextBlock x:Name="GpuSub" Foreground="#929292" TextWrapping="Wrap"/>
              </StackPanel>
            </Border>
          </UniformGrid>

          <TextBlock Text="Situação" FontSize="17" FontWeight="SemiBold" Margin="0,16,0,8"/>
          <StackPanel x:Name="HomeStatus"/>

          <StackPanel x:Name="HomeTools"/>

          <TextBlock Text="Antes de instalar" FontSize="17" FontWeight="SemiBold" Margin="0,8,0,8"/>
          <Border Style="{StaticResource Card}">
            <DockPanel>
              <CheckBox x:Name="RestoreCb" DockPanel.Dock="Right" Style="{StaticResource Switch}" IsChecked="True" VerticalAlignment="Center"/>
              <TextBlock DockPanel.Dock="Left" Text="&#xE777;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="22" Foreground="#4F8CFF" VerticalAlignment="Center" Margin="0,0,16,0"/>
              <StackPanel>
                <TextBlock Text="Criar ponto de restauração" FontWeight="SemiBold" FontSize="14"/>
                <TextBlock Text="Permite desfazer as mudanças pelo Windows se algo der errado." Foreground="#929292" Margin="0,2,0,0"/>
              </StackPanel>
            </DockPanel>
          </Border>
        </StackPanel>
      </ScrollViewer>

      <!-- Drivers -->
      <ScrollViewer x:Name="PageDrivers" Grid.Row="1" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
        <StackPanel Margin="36,0,36,24">
          <DockPanel>
            <Button x:Name="ScanBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" VerticalAlignment="Top">
              <StackPanel Orientation="Horizontal">
                <TextBlock Text="&#xE721;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
                <TextBlock Text="Procurar no Windows Update"/>
              </StackPanel>
            </Button>
            <StackPanel>
              <TextBlock Text="Drivers" Style="{StaticResource H1}"/>
              <TextBlock Text="Baixados direto dos servidores oficiais. A assinatura digital do fabricante é conferida antes de instalar." Style="{StaticResource Sub}"/>
            </StackPanel>
          </DockPanel>
          <StackPanel x:Name="DriverPanel"/>
          <TextBlock Text="WINDOWS UPDATE" Style="{StaticResource Small}" Margin="2,14,0,10"/>
          <StackPanel x:Name="WUPanel"/>
        </StackPanel>
      </ScrollViewer>

      <!-- Programas -->
      <Grid x:Name="PageApps" Grid.Row="1" Visibility="Collapsed">
        <Grid.RowDefinitions>
          <RowDefinition Height="Auto"/>
          <RowDefinition Height="*"/>
        </Grid.RowDefinitions>
        <StackPanel Margin="36,0,36,0">
          <TextBlock Text="Programas" Style="{StaticResource H1}"/>
          <TextBlock Text="Instalados pelo winget (instalador oficial da Microsoft). Alguns vêm direto do GitHub e do Google Drive. Clique para selecionar." Style="{StaticResource Sub}" Margin="0,4,0,14"/>
          <DockPanel Margin="0,0,0,14">
            <Button x:Name="NoneBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="Limpar" Margin="8,0,0,0"/>
            <Button x:Name="AllBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="Selecionar todos" Margin="8,0,0,0"/>
            <Border Background="#131313" CornerRadius="8" BorderBrush="#222222" BorderThickness="1" Height="36">
              <Grid Margin="12,0">
                <TextBlock Text="&#xE721;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" Foreground="#858585" VerticalAlignment="Center"/>
                <TextBlock x:Name="SearchHint" Text="Buscar programa..." Foreground="#656565" VerticalAlignment="Center" Margin="26,0,0,0" IsHitTestVisible="False"/>
                <TextBox x:Name="SearchBox" Background="Transparent" BorderThickness="0" Foreground="#F5F5F5" CaretBrush="#F5F5F5"
                         VerticalAlignment="Center" Margin="22,0,0,0"/>
              </Grid>
            </Border>
          </DockPanel>
        </StackPanel>
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto">
          <StackPanel x:Name="AppPanel" Margin="36,0,24,24"/>
        </ScrollViewer>
      </Grid>

      <!-- Presets -->
      <ScrollViewer x:Name="PagePresets" Grid.Row="1" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
        <StackPanel Margin="36,0,36,24">
          <DockPanel>
            <Button x:Name="PresetFolderBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" VerticalAlignment="Top">
              <StackPanel Orientation="Horizontal">
                <TextBlock Text="&#xE838;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
                <TextBlock Text="Abrir pasta"/>
              </StackPanel>
            </Button>
            <StackPanel>
              <TextBlock Text="Presets" Style="{StaticResource H1}"/>
              <TextBlock Text="Suas configurações salvas, prontas para aplicar em um Windows novo. O programa necessário é instalado automaticamente." Style="{StaticResource Sub}"/>
            </StackPanel>
          </DockPanel>
          <StackPanel x:Name="PresetPanel"/>
        </StackPanel>
      </ScrollViewer>

      <!-- Debloat -->
      <ScrollViewer x:Name="PageDebloat" Grid.Row="1" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
        <StackPanel Margin="36,0,36,24">
          <TextBlock Text="Debloat" Style="{StaticResource H1}"/>
          <TextBlock Text="Deixa o Windows mais leve e privado. Ligue o que quiser aplicar; o que ficar desligado não é alterado." Style="{StaticResource Sub}"/>
          <Border Style="{StaticResource Card}" Margin="0,0,0,8">
            <DockPanel>
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
                <Button x:Name="DbNoneBtn" Style="{StaticResource Btn}" Content="Limpar" Margin="0,0,8,0"/>
                <Button x:Name="DbApplyBtn" Style="{StaticResource Btn}" Content="Aplicar selecionados" Margin="0,0,8,0"/>
                <Button x:Name="DbRecBtn" Style="{StaticResource Primary}" ToolTip="Aplica as opções do meu preset">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xE735;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
                    <TextBlock Text="Recomendado"/>
                  </StackPanel>
                </Button>
              </StackPanel>
              <StackPanel VerticalAlignment="Center" Margin="0,0,16,0">
                <TextBlock x:Name="DbTotal" FontWeight="SemiBold" FontSize="17"/>
                <TextBlock x:Name="DbSub" Foreground="#929292" FontSize="12" Margin="0,3,0,0" TextWrapping="Wrap"/>
              </StackPanel>
            </DockPanel>
          </Border>
          <StackPanel x:Name="DbPanel"/>
        </StackPanel>
      </ScrollViewer>

      <ScrollViewer x:Name="PagePlugins" Grid.Row="1" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
        <StackPanel Margin="36,0,36,24">
          <DockPanel>
            <Button x:Name="PluginFolderBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" VerticalAlignment="Top">
              <StackPanel Orientation="Horizontal">
                <TextBlock Text="&#xE838;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
                <TextBlock Text="Abrir pasta"/>
              </StackPanel>
            </Button>
            <StackPanel>
              <TextBlock Text="Edição" Style="{StaticResource H1}"/>
              <TextBlock Text="Plugins e extensões do Premiere Pro e do After Effects instalados sozinhos. Reinicie o programa da Adobe depois." Style="{StaticResource Sub}"/>
            </StackPanel>
          </DockPanel>
          <StackPanel x:Name="PluginPanel"/>
        </StackPanel>
      </ScrollViewer>

      <ScrollViewer x:Name="PageBackup" Grid.Row="1" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
        <StackPanel Margin="36,0,36,24">
          <TextBlock Text="Backup" Style="{StaticResource H1}"/>
          <TextBlock Text="Exporta e restaura as configurações do Premiere Pro e do After Effects e o autoexec do CS2." Style="{StaticResource Sub}"/>
          <Border Style="{StaticResource Card}" Margin="0,0,0,18">
            <DockPanel>
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
                <Button x:Name="BkBatBtn" Style="{StaticResource Btn}" Margin="0,0,8,0" ToolTip="Coloca na pasta do backup os .bat para fazer e restaurar backups sem este programa">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xE943;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
                    <TextBlock Text="Criar .bat"/>
                  </StackPanel>
                </Button>
                <Button x:Name="BkOpenBtn" Style="{StaticResource Btn}" Margin="0,0,8,0">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xE838;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
                    <TextBlock Text="Abrir"/>
                  </StackPanel>
                </Button>
                <Button x:Name="BkPickBtn" Style="{StaticResource Btn}" Content="Escolher pasta"/>
              </StackPanel>
              <StackPanel VerticalAlignment="Center" Margin="0,0,16,0">
                <TextBlock Text="Pasta do backup" FontWeight="SemiBold" FontSize="13"/>
                <TextBlock x:Name="BkFolderText" Foreground="#929292" FontSize="12" TextTrimming="CharacterEllipsis" Margin="0,3,0,0"/>
              </StackPanel>
            </DockPanel>
          </Border>
          <StackPanel x:Name="BkPanel"/>
        </StackPanel>
      </ScrollViewer>

      <!-- Limpeza do sistema -->
      <ScrollViewer x:Name="PageClean" Grid.Row="1" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
        <StackPanel Margin="36,0,36,24">
          <TextBlock Text="Limpeza do sistema" Style="{StaticResource H1}"/>
          <TextBlock Text="Libera espaço em disco apagando arquivos que o Windows e os programas não precisam mais. Arquivos em uso são ignorados." Style="{StaticResource Sub}"/>
          <Border Style="{StaticResource Card}" Margin="0,0,0,18">
            <DockPanel>
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
                <Button x:Name="CleanScanBtn" Style="{StaticResource Btn}" Margin="0,0,8,0">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xE72C;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
                    <TextBlock Text="Analisar de novo"/>
                  </StackPanel>
                </Button>
                <Button x:Name="CleanBtn" Style="{StaticResource Primary}">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xEA99;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
                    <TextBlock Text="Limpar selecionados"/>
                  </StackPanel>
                </Button>
              </StackPanel>
              <Border DockPanel.Dock="Left" Width="40" Height="40" CornerRadius="10" Background="#262626" Margin="0,0,16,0" VerticalAlignment="Center">
                <TextBlock Text="&#xEDA2;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="18" Foreground="#4F8CFF" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Border>
              <StackPanel VerticalAlignment="Center" Margin="0,0,16,0">
                <TextBlock x:Name="CleanTotal" Text="Analisando..." FontWeight="SemiBold" FontSize="17"/>
                <TextBlock x:Name="CleanSub" Foreground="#929292" FontSize="12" Margin="0,3,0,0"/>
              </StackPanel>
            </DockPanel>
          </Border>
          <StackPanel x:Name="CleanPanel"/>
        </StackPanel>
      </ScrollViewer>

      <!-- Benchmark -->
      <ScrollViewer x:Name="PageBench" Grid.Row="1" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
        <StackPanel Margin="36,0,36,24">
          <TextBlock Text="Benchmark" Style="{StaticResource H1}"/>
          <TextBlock Text="Roda o mapa CS2 FPS BENCHMARK DUST2 sozinho, grava cada run com o PresentMon e junta todas em uma média." Style="{StaticResource Sub}" Margin="0,4,0,14"/>
          <Border x:Name="BmSetup" Style="{StaticResource Card}" Margin="0,0,0,12" Padding="20,16">
            <StackPanel>
              <DockPanel>
                <Button x:Name="BmStartBtn" DockPanel.Dock="Right" Style="{StaticResource Primary}" Padding="20,10" VerticalAlignment="Bottom">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xE768;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
                    <TextBlock Text="Iniciar benchmark"/>
                  </StackPanel>
                </Button>
                <WrapPanel x:Name="BmFields"/>
              </DockPanel>
              <TextBlock x:Name="BmHint" Foreground="#858585" FontSize="12" Margin="0,14,0,0" TextWrapping="Wrap" LineHeight="17"/>
            </StackPanel>
          </Border>
          <Border x:Name="BmRunCard" Style="{StaticResource Card}" BorderBrush="#4F8CFF" Margin="0,0,0,12" Padding="20,16" Visibility="Collapsed">
            <DockPanel>
              <Button x:Name="BmStopBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="Cancelar (F8)" VerticalAlignment="Center"/>
              <StackPanel Margin="0,0,20,0">
                <TextBlock x:Name="BmPhase" FontSize="15" FontWeight="SemiBold" TextWrapping="Wrap"/>
                <ProgressBar x:Name="BmProgress" Height="6" Margin="0,10,0,0" Minimum="0" Maximum="100"/>
                <TextBlock x:Name="BmLeft" Foreground="#929292" FontSize="12" Margin="0,8,0,0"/>
              </StackPanel>
            </DockPanel>
          </Border>
          <Border x:Name="BmCompare" Style="{StaticResource Card}" Margin="0,0,0,12" Padding="20,16" Visibility="Collapsed"/>
          <DockPanel Margin="0,6,0,10">
            <StackPanel VerticalAlignment="Center">
              <TextBlock Text="Resultados" FontSize="17" FontWeight="SemiBold"/>
              <TextBlock x:Name="BmListSub" Foreground="#929292" FontSize="12" Margin="0,2,0,0"/>
            </StackPanel>
          </DockPanel>
          <StackPanel x:Name="BmList"/>
        </StackPanel>
      </ScrollViewer>

      <!-- Eventos -->
      <Grid x:Name="PageEvents" Grid.Row="1" Visibility="Collapsed" Margin="36,0,36,16">
        <Grid.RowDefinitions>
          <RowDefinition Height="Auto"/>
          <RowDefinition Height="Auto"/>
          <RowDefinition Height="*" MinHeight="120"/>
          <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <DockPanel>
          <Button x:Name="EvRefreshBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" VerticalAlignment="Top" Margin="0,4,0,0">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE72C;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
              <TextBlock Text="Atualizar"/>
            </StackPanel>
          </Button>
          <TextBlock x:Name="EvCount" DockPanel.Dock="Right" Foreground="#929292" FontSize="12" VerticalAlignment="Top" Margin="16,13,14,0"/>
          <StackPanel>
            <TextBlock Text="Eventos do Windows" Style="{StaticResource H1}"/>
            <TextBlock Text="Erros e falhas críticas do Windows, com a causa mais provável de cada um." Style="{StaticResource Sub}" Margin="0,4,0,14" TextTrimming="CharacterEllipsis" TextWrapping="NoWrap"/>
          </StackPanel>
        </DockPanel>
        <DockPanel Grid.Row="1" Margin="0,0,0,6">
          <WrapPanel>
            <Border Style="{StaticResource SegBox}">
              <StackPanel Orientation="Horizontal">
                <RadioButton x:Name="EvP1" GroupName="evp" Style="{StaticResource Seg}" Content="24 horas"/>
                <RadioButton x:Name="EvP7" GroupName="evp" Style="{StaticResource Seg}" Content="7 dias" IsChecked="True"/>
                <RadioButton x:Name="EvP30" GroupName="evp" Style="{StaticResource Seg}" Content="30 dias"/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource SegBox}">
              <StackPanel Orientation="Horizontal">
                <RadioButton x:Name="EvLAll" GroupName="evl" Style="{StaticResource Seg}" Content="Todos" IsChecked="True"/>
                <RadioButton x:Name="EvLSys" GroupName="evl" Style="{StaticResource Seg}" Content="Sistema"/>
                <RadioButton x:Name="EvLApp" GroupName="evl" Style="{StaticResource Seg}" Content="Aplicativos"/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource SegBox}">
              <StackPanel Orientation="Horizontal">
                <CheckBox x:Name="EvCrit" Style="{StaticResource Chip}" Tag="#F87171" Content="Crítico" IsChecked="True"/>
                <CheckBox x:Name="EvErr" Style="{StaticResource Chip}" Tag="#F5B451" Content="Erro" IsChecked="True"/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource SegBox}">
              <StackPanel Orientation="Horizontal">
                <CheckBox x:Name="EvGroup" Style="{StaticResource Chip}" Tag="#4F8CFF" Content="Agrupar iguais" IsChecked="True"/>
                <CheckBox x:Name="EvHide" Style="{StaticResource Chip}" Tag="#4F8CFF" Content="Ocultar inofensivos"/>
              </StackPanel>
            </Border>
          </WrapPanel>
        </DockPanel>
        <ListBox x:Name="EvList" Grid.Row="2" Background="Transparent" BorderThickness="0" Padding="0"
                 HorizontalContentAlignment="Stretch" ItemContainerStyle="{StaticResource EvItem}"
                 ScrollViewer.HorizontalScrollBarVisibility="Disabled" VirtualizingPanel.ScrollUnit="Pixel"
                 VirtualizingPanel.IsVirtualizing="True" VirtualizingPanel.VirtualizationMode="Recycling">
          <ListBox.ItemTemplate>
            <DataTemplate>
              <Grid>
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="Auto"/>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <Border Width="34" Height="34" CornerRadius="9" Background="{Binding GlyphBg}" Margin="0,0,14,0" VerticalAlignment="Center">
                  <TextBlock Text="{Binding Glyph}" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Foreground="{Binding GlyphFg}"
                             HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
                <StackPanel Grid.Column="1" VerticalAlignment="Center">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="{Binding Title}" FontSize="13.5" FontWeight="SemiBold"/>
                    <Border Background="{Binding SevBg}" CornerRadius="6" Padding="7,1" Margin="10,0,0,0" VerticalAlignment="Center" Visibility="{Binding SevVis}">
                      <TextBlock Text="{Binding SevText}" FontSize="10.5" FontWeight="SemiBold" Foreground="{Binding SevFg}"/>
                    </Border>
                  </StackPanel>
                  <TextBlock Text="{Binding Meta}" FontSize="11.5" Foreground="#858585" Margin="0,3,0,0" TextTrimming="CharacterEllipsis"/>
                </StackPanel>
                <StackPanel Grid.Column="2" VerticalAlignment="Center" Margin="16,0,0,0">
                  <TextBlock Text="{Binding When}" FontSize="12" Foreground="#AFAFAF" HorizontalAlignment="Right"/>
                  <Border Background="#222222" CornerRadius="6" Padding="7,1" Margin="0,4,0,0" HorizontalAlignment="Right" Visibility="{Binding CountVis}">
                    <TextBlock Text="{Binding CountText}" FontSize="10.5" Foreground="#AFAFAF"/>
                  </Border>
                </StackPanel>
              </Grid>
            </DataTemplate>
          </ListBox.ItemTemplate>
        </ListBox>
        <StackPanel x:Name="EvEmpty" Grid.Row="2" HorizontalAlignment="Center" VerticalAlignment="Center" Visibility="Collapsed">
          <TextBlock x:Name="EvEmptyIcon" Text="&#xE73E;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="28" Foreground="#4F8CFF" HorizontalAlignment="Center"/>
          <TextBlock x:Name="EvEmptyText" Foreground="#929292" Margin="0,10,0,0" HorizontalAlignment="Center" TextAlignment="Center"/>
        </StackPanel>
        <Border x:Name="EvDetail" Grid.Row="3" Style="{StaticResource Card}" Margin="0,8,0,0" Padding="20,16">
          <Grid>
            <StackPanel x:Name="EvNoSel" Orientation="Horizontal">
              <TextBlock Text="&#xE7C9;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="16" Foreground="#4F8CFF" VerticalAlignment="Center" Margin="0,0,12,0"/>
              <TextBlock Text="Clique num erro da lista para ver aqui a causa mais provável e o que fazer." Foreground="#929292" VerticalAlignment="Center"/>
            </StackPanel>
            <ScrollViewer x:Name="EvInfo" MaxHeight="235" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
              <StackPanel Margin="0,0,8,0">
                <DockPanel>
                  <StackPanel>
                    <WrapPanel>
                      <TextBlock x:Name="EvTitle" FontSize="16" FontWeight="SemiBold" VerticalAlignment="Center"/>
                      <Border x:Name="EvSev" CornerRadius="6" Padding="8,2" Margin="10,0,0,0" VerticalAlignment="Center">
                        <TextBlock x:Name="EvSevText" FontSize="11" FontWeight="SemiBold"/>
                      </Border>
                    </WrapPanel>
                    <TextBlock x:Name="EvMeta" FontSize="12" Foreground="#929292" Margin="0,4,0,0" TextWrapping="Wrap"/>
                  </StackPanel>
                </DockPanel>
                <Border x:Name="EvClue" Background="#2A2A2A" CornerRadius="8" Padding="12,9" Margin="0,12,0,0" Visibility="Collapsed">
                  <DockPanel>
                    <TextBlock Text="&#xE82F;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" Foreground="#4F8CFF" FontSize="14" Margin="0,2,10,0" VerticalAlignment="Top"/>
                    <TextBlock x:Name="EvClueText" TextWrapping="Wrap" Foreground="#F5F5F5" LineHeight="19"/>
                  </DockPanel>
                </Border>
                <Grid Margin="0,14,0,0">
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="28"/>
                    <ColumnDefinition Width="*"/>
                  </Grid.ColumnDefinitions>
                  <StackPanel>
                    <TextBlock Text="CAUSA MAIS PROVÁVEL" FontSize="11" FontWeight="SemiBold" Foreground="#4F8CFF"/>
                    <TextBlock x:Name="EvCause" TextWrapping="Wrap" Foreground="#CECECE" Margin="0,6,0,0" LineHeight="19"/>
                  </StackPanel>
                  <StackPanel Grid.Column="2">
                    <TextBlock Text="O QUE FAZER" FontSize="11" FontWeight="SemiBold" Foreground="#4F8CFF"/>
                    <TextBlock x:Name="EvFix" TextWrapping="Wrap" Foreground="#CECECE" Margin="0,6,0,0" LineHeight="19"/>
                  </StackPanel>
                </Grid>
                <StackPanel x:Name="EvBtns" Orientation="Horizontal" Margin="0,14,0,0">
                    <Button x:Name="EvMsgBtn" Style="{StaticResource Btn}" Margin="0,0,8,0" Padding="12,6" FontSize="12">
                      <StackPanel Orientation="Horizontal">
                        <TextBlock Text="&#xE8A5;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
                        <TextBlock x:Name="EvMsgBtnText" Text="Mensagem original"/>
                      </StackPanel>
                    </Button>
                    <Button x:Name="EvSearchBtn" Style="{StaticResource Btn}" Padding="12,6" FontSize="12">
                      <StackPanel Orientation="Horizontal">
                        <TextBlock Text="&#xE721;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,8,0"/>
                        <TextBlock Text="Pesquisar na internet"/>
                      </StackPanel>
                    </Button>
                </StackPanel>
                <TextBox x:Name="EvMsg" Visibility="Collapsed" Margin="0,14,0,0" IsReadOnly="True" TextWrapping="Wrap"
                         FontFamily="Cascadia Mono, Consolas" FontSize="12" Background="#0B0B0B" Foreground="#C8C8C8"
                         BorderBrush="#222222" BorderThickness="1" Padding="10"/>
              </StackPanel>
            </ScrollViewer>
          </Grid>
        </Border>
      </Grid>

      <!-- Registro -->
      <Grid x:Name="PageLog" Grid.Row="1" Visibility="Collapsed" Margin="36,0,36,16">
        <Grid.RowDefinitions>
          <RowDefinition Height="Auto"/>
          <RowDefinition Height="*"/>
        </Grid.RowDefinitions>
        <StackPanel>
          <TextBlock Text="Registro" Style="{StaticResource H1}"/>
          <TextBlock Text="Tudo o que o instalador fez, em ordem." Style="{StaticResource Sub}" Margin="0,4,0,14"/>
        </StackPanel>
        <Border Grid.Row="1" Background="#0B0B0B" CornerRadius="12" BorderBrush="#222222" BorderThickness="1" Padding="4">
          <TextBox x:Name="LogBox" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                   FontFamily="Cascadia Mono, Consolas" FontSize="12" Background="Transparent" Foreground="#C8C8C8"
                   BorderThickness="0" Padding="10"/>
        </Border>
      </Grid>

      <!-- Barra de ação -->
      <Border Grid.Row="2" Background="#0A0A0A" BorderBrush="#1C1C1C" BorderThickness="0,1,0,0" Padding="36,8">
        <DockPanel>
          <Button x:Name="InstallBtn" DockPanel.Dock="Right" Style="{StaticResource Primary}" Padding="24,8" FontSize="14">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE896;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" VerticalAlignment="Center" Margin="0,0,10,0"/>
              <TextBlock x:Name="InstallText" Text="Instalar"/>
            </StackPanel>
          </Button>
          <StackPanel VerticalAlignment="Center" Margin="0,0,24,0">
            <TextBlock x:Name="StatusText" Text="Pronto." Foreground="#BDBDBD" TextTrimming="CharacterEllipsis"/>
            <ProgressBar x:Name="Progress" Height="6" Margin="0,8,0,0" Minimum="0" Maximum="100" Value="0"/>
            <TextBlock x:Name="StatusDetail" Foreground="#858585" FontSize="12" Margin="0,7,0,0" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
          </StackPanel>
        </DockPanel>
      </Border>
    </Grid>
  </Grid>
  </Border>
</Window>
'@

$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$win.FontFamily = $UiFont
$win.Height = [Math]::Min($win.Height, [Windows.SystemParameters]::WorkArea.Height)   # telas baixas
foreach ($n in 'FindBar','FindHint','FindBox','FindPanel','FindList','FindNone','UpdBar','UpdBtn','UpdTitle','UpdSub','HeroTitle','HeroIcon','HeroSub','CpuUse','CpuLine','CpuClock','RamUse','RamClock','RamSub','RamLine','GpuUse','GpuLine','DiskUse','DiskSub','DiskBar','NavDebloat','PageDebloat','DbPanel','DbTotal','DbSub','DbNoneBtn','DbApplyBtn','DbRecBtn','RootBorder','NavHome','NavDrivers','NavApps','NavPresets','NavPlugins','NavBackup','NavClean','NavBench','NavEvents','NavLog','PageBench','BmSetup','BmFields','BmStartBtn','BmHint','BmRunCard','BmStopBtn','BmPhase','BmProgress','BmLeft','BmCompare','BmListSub','BmList','PageEvents','EvRefreshBtn','EvCount','EvP1','EvP7','EvP30','EvLAll','EvLSys','EvLApp','EvCrit','EvErr','EvGroup','EvHide','EvList','EvEmpty','EvEmptyIcon','EvEmptyText','EvNoSel','EvInfo','EvMsgBtn','EvMsgBtnText','EvSearchBtn','EvTitle','EvSev','EvSevText','EvMeta','EvCause','EvFix','EvClue','EvClueText','EvMsg','PageClean','CleanPanel','CleanTotal','CleanSub','CleanScanBtn','CleanBtn','SideCount','SideDetail','SideLabel','SidePill',
               'MinBtn','MaxBtn','CloseBtn','PageHome','PageDrivers','PageApps','PagePresets','PagePlugins','PageBackup','PageLog',
               'CpuIcon','CpuText','CpuSub','BoardIcon','BoardText','BoardSub','BoardBtn','GpuIcon','GpuText','GpuSub',
               'HomeStatus','RestoreCb','ScanBtn','DriverPanel','WUPanel','AppPanel','AllBtn','NoneBtn','SearchBox','SearchHint',
               'PresetFolderBtn','PresetPanel','HomeTools','PluginFolderBtn','PluginPanel','BkFolderText','BkBatBtn','BkOpenBtn','BkPickBtn','BkPanel','LogBox','InstallBtn','InstallText','StatusText','StatusDetail','Progress') {
    Set-Variable -Name $n -Value $win.FindName($n)
}

$sync = [hashtable]::Synchronized(@{
    Queue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
    Status = 'Pronto.'; Detail = ''; Item = ''; Progress = 0; NeedReboot = $false; WUResults = @(); Fails = 0
    Notices = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList))
    Done = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList))
})
function Write-Log([string]$m) { $sync.Queue.Enqueue(('[{0:HH:mm:ss}] {1}' -f (Get-Date), $m)) }

# ---------------------------------------------------------------- construtores de elementos
$script:Checks   = New-Object Collections.ArrayList   # todos os seletores (exceto Windows Update)
$script:WUChecks = New-Object Collections.ArrayList
$script:Tiles    = New-Object Collections.ArrayList   # @{ Check; Name; Wrap; Header }
$script:CheckUi  = @{}   # seletor -> @{ Sub (texto do cartão de programa) | Head (título + badge da linha) }

function New-Text([string]$Text, [double]$Size = 13, [string]$Color = '#F5F5F5', [string]$Weight = 'Normal') {
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $Text; $t.FontSize = $Size; $t.Foreground = $Color; $t.FontWeight = $Weight
    $t.TextWrapping = 'Wrap'
    $t
}

function New-Icon([string]$Name, [int]$Size, [string]$Fallback = '?') {
    $path = if ($Name) { Join-Path $IconDir "$Name.png" } else { '' }
    if ($path -and (Test-Path -LiteralPath $path)) {
        $bi = New-Object Windows.Media.Imaging.BitmapImage
        $bi.BeginInit(); $bi.UriSource = New-Object Uri($path); $bi.CacheOption = 'OnLoad'; $bi.DecodePixelWidth = $Size * 2; $bi.EndInit()
        $img = New-Object Windows.Controls.Image
        $img.Source = $bi; $img.Width = $Size; $img.Height = $Size
        [Windows.Media.RenderOptions]::SetBitmapScalingMode($img, 'HighQuality')
        return $img
    }
    $b = New-Object Windows.Controls.Border
    $b.Width = $Size; $b.Height = $Size; $b.CornerRadius = 8; $b.Background = '#2E2E2E'
    $t = New-Text $Fallback.Substring(0, 1).ToUpper() ($Size * 0.45) '#F5F5F5' 'Bold'
    $t.HorizontalAlignment = 'Center'; $t.VerticalAlignment = 'Center'
    $b.Child = $t
    $b
}

function New-Glyph([string]$Glyph, [int]$Size, [string]$Color) {
    $b = New-Object Windows.Controls.Border
    $b.Width = $Size; $b.Height = $Size; $b.CornerRadius = 10; $b.Background = '#262626'
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $Glyph; $t.FontFamily = 'Segoe Fluent Icons, Segoe MDL2 Assets'; $t.FontSize = $Size * 0.48; $t.Foreground = $Color
    $t.HorizontalAlignment = 'Center'; $t.VerticalAlignment = 'Center'
    $b.Child = $t
    $b
}

$BadgeColors = @{
    ok   = @('#14233F', '#4F8CFF')
    new  = @('#2A2A2A', '#FFFFFF')
    warn = @('#3A2A10', '#F5B451')
    info = @('#222222', '#AFAFAF')
}
function New-Badge([string]$Text, [string]$Kind = 'info') {
    $c = $BadgeColors[$Kind]
    $b = New-Object Windows.Controls.Border
    $b.CornerRadius = 6; $b.Background = $c[0]; $b.Padding = '8,2'; $b.Margin = '10,0,0,0'; $b.VerticalAlignment = 'Center'
    $t = New-Text $Text 11 $c[1] 'SemiBold'
    $b.Child = $t
    $b
}

function Register-Check($cb) {
    $cb.Add_Checked({ Update-Summary })
    $cb.Add_Unchecked({ Update-Summary })
}

# Linha em cartão: ícone | título + badge + descrição | interruptor
function Add-Row($Panel, $Icon, [string]$Title, [string]$Sub, $Task, [bool]$Checked, [string]$Badge = '', [string]$BadgeKind = 'info', $List = $script:Checks) {
    $card = New-Object Windows.Controls.Border
    $card.Style = $win.FindResource('Card'); $card.Margin = '0,0,0,10'
    $g = New-Object Windows.Controls.Grid
    foreach ($w in 'Auto', '*', 'Auto') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = $w; $g.ColumnDefinitions.Add($cd) }

    $Icon.VerticalAlignment = 'Top'; $Icon.Margin = '0,2,16,0'
    [void]$g.Children.Add($Icon)

    $sp = New-Object Windows.Controls.StackPanel
    $sp.VerticalAlignment = 'Center'
    [Windows.Controls.Grid]::SetColumn($sp, 1)
    $head = New-Object Windows.Controls.WrapPanel
    [void]$head.Children.Add((New-Text $Title 14 '#F5F5F5' 'SemiBold'))
    if ($Badge) { [void]$head.Children.Add((New-Badge $Badge $BadgeKind)) }
    [void]$sp.Children.Add($head)
    if ($Sub) { $s = New-Text $Sub 12 '#929292'; $s.Margin = '0,3,0,0'; [void]$sp.Children.Add($s) }
    [void]$g.Children.Add($sp)

    $cb = $null
    if ($Task) {
        $cb = New-Object Windows.Controls.CheckBox
        $cb.Style = $win.FindResource('Switch'); $cb.VerticalAlignment = 'Center'; $cb.Margin = '16,0,0,0'
        $cb.IsChecked = $Checked; $cb.Tag = $Task
        [Windows.Controls.Grid]::SetColumn($cb, 2)
        [void]$g.Children.Add($cb)
        Register-Check $cb
        [void]$List.Add($cb)
        $script:CheckUi[$cb] = @{ Head = $head }
    }
    $card.Child = $g
    [void]$Panel.Children.Add($card)
    @{ Card = $card; Stack = $sp; Check = $cb }
}

function Add-Section($Panel, [string]$Text) {
    $t = New-Text $Text.ToUpper() 11 '#858585' 'SemiBold'
    $t.Margin = '2,14,0,10'
    [void]$Panel.Children.Add($t)
    $t
}

function Add-AppTile($Wrap, $App, [bool]$Installed, $Header) {
    $cb = New-Object Windows.Controls.CheckBox
    $cb.Style = $win.FindResource('Tile')
    $g = New-Object Windows.Controls.Grid
    foreach ($w in 'Auto', '*') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = $w; $g.ColumnDefinitions.Add($cd) }
    $iconName = if ($App.Icon) { $App.Icon } else { $App.Id }
    $ic = New-Icon $iconName 32 $App.Name
    $ic.VerticalAlignment = 'Center'
    [void]$g.Children.Add($ic)
    $sp = New-Object Windows.Controls.StackPanel
    $sp.Margin = '12,0,26,0'; $sp.VerticalAlignment = 'Center'
    [Windows.Controls.Grid]::SetColumn($sp, 1)
    $nm = New-Text $App.Name 13 '#F5F5F5' 'SemiBold'; $nm.TextWrapping = 'NoWrap'; $nm.TextTrimming = 'CharacterEllipsis'
    [void]$sp.Children.Add($nm)
    $sub = if ($Installed) { New-Text 'Instalado · atualizar' 11 '#4F8CFF' } else { New-Text $App.Cat 11 '#858585' }
    $sub.TextWrapping = 'NoWrap'; $sub.TextTrimming = 'CharacterEllipsis'
    [void]$sp.Children.Add($sub)
    [void]$g.Children.Add($sp)
    $cb.Content = $g
    $cb.ToolTip = "$($App.Name)  ($($App.Id))" + $(if ($App.Note) { "`n$($App.Note)" })
    $cb.Tag = if ($App.Kind -eq 'portable') {
        New-Task 'portable' $App.Name 5 @{ Url = $App.Url; Repo = $App.Repo; Folder = $App.Folder; Exe = $App.Exe
                                             AssetPattern = $App.AssetPattern; Zip = [bool]$App.Zip }
    } elseif ($App.Kind -eq 'setup') {
        New-Task 'setup-exe' $App.Name 5 @{ Url = $App.Url; Signer = $App.Signer; Args = $App.Args }
    } else { New-Task 'winget' $App.Name 5 @{ Id = $App.Id; AsUser = [bool]$App.AsUser } }
    $cb.IsChecked = $false   # o programa abre sem nada selecionado
    Register-Check $cb
    [void]$script:Checks.Add($cb)
    $script:CheckUi[$cb] = @{ Sub = $sub }
    [void]$Wrap.Children.Add($cb)
    [void]$script:Tiles.Add(@{ Check = $cb; Name = "$($App.Name) $($App.Id) $($App.Cat)"; Wrap = $Wrap; Header = $Header })
}

function New-Task([string]$Kind, [string]$Name, [int]$Priority, [hashtable]$Extra = @{}) {
    $h = @{ Kind = $Kind; Name = $Name; Priority = $Priority }
    foreach ($k in $Extra.Keys) { $h[$k] = $Extra[$k] }
    [pscustomobject]$h
}

function Get-SelectedTasks {
    @(foreach ($c in @($script:Checks) + @($script:WUChecks)) { if ($c.IsChecked -and $c.Tag) { $c.Tag } }) | Sort-Object Priority
}

function Update-Summary {
    $t = @(Get-SelectedTasks)
    $drv = @($t | Where-Object { $_.Kind -notin 'winget', 'portable' -and $_.Kind -notlike 'preset-*' -and $_.Kind -notlike 'plugin-*' }).Count
    $plg = @($t | Where-Object { $_.Kind -like 'plugin-*' }).Count
    $app = @($t | Where-Object { $_.Kind -in 'winget', 'portable' }).Count
    $pre = @($t | Where-Object { $_.Kind -like 'preset-*' }).Count
    $SideCount.Text = "$($t.Count)"
    $SideLabel.Text = if ($t.Count -eq 1) { 'selecionado' } else { 'selecionados' }
    $SidePill.Background = if ($t.Count) { '#262626' } else { '#1C1C1C' }
    $SideCount.Foreground = if ($t.Count) { '#4F8CFF' } else { '#656565' }
    $pl = { param($n, $s, $p) if ($n -eq 1) { "1 $s" } else { "$n $p" } }
    $parts = @()
    if ($drv) { $parts += & $pl $drv 'driver' 'drivers' }
    if ($app) { $parts += & $pl $app 'programa' 'programas' }
    if ($pre) { $parts += & $pl $pre 'preset' 'presets' }
    if ($plg) { $parts += & $pl $plg 'plugin' 'plugins' }
    $SideDetail.Text = $parts -join ' · '
    $SideDetail.Visibility = if ($parts.Count) { 'Visible' } else { 'Collapsed' }
    $InstallText.Text = if ($t.Count) { "Instalar ($($t.Count))" } else { 'Instalar' }
}

# ---------------------------------------------------------------- detecção e montagem das listas
$hw = $boot.Hw
$wingetPath = $boot.Winget
Set-WindowIcon $win
Set-Splash 96

$CpuText.Text = ($hw.CpuName -replace '\s+\d+-Core Processor$|\s+CPU @.*$', '')
$CpuSub.Text = "$($hw.CpuCores) núcleos · $($hw.CpuThreads) threads"
$RamClock.Text = $(if ($hw.RamMHz) { "$($hw.RamMHz) MHz" } else { '' })
$CpuIcon.Content = New-Icon (Get-VendorIcon $hw.CpuName) 36 'C'
$BoardText.Text = "$($hw.BoardMfr -replace ' Technology Co\., Ltd\.| Co\., Ltd\.| Inc\.| Corporation', '') $($hw.Board)".Trim()
$BoardSub.Text = "BIOS $($hw.Bios)" + $(if ($hw.BiosDate) { " · $($hw.BiosDate)" } else { '' })
$BoardIcon.Content = New-Icon (Get-VendorIcon $hw.BoardMfr) 36 'P'
if ($hw.Gpus.Count) {
    $GpuText.Text = ($hw.Gpus | ForEach-Object { $_.Name }) -join "`n"
    $GpuSub.Text = ($hw.Gpus | ForEach-Object { "Driver $(if ($_.Vendor -eq 'NVIDIA') { ConvertTo-NvidiaVersion $_.DriverVersion } else { $_.DriverVersion })" }) -join "`n"
    $GpuIcon.Content = New-Icon (Get-VendorIcon $hw.Gpus[0].Name) 36 'G'
} else { $GpuText.Text = 'Nenhuma detectada' }

$BoardBtn.Add_Click({
    $q = [uri]::EscapeDataString("$($hw.BoardMfr) $($hw.Board) support drivers BIOS")
    Start-Process "https://www.google.com/search?q=$q"
})

# Situação (página inicial): linhas sem interruptor
$script:HomePend = 0
function Add-Status([string]$Glyph, [string]$Color, [string]$Title, [string]$Sub, [string]$Badge, [string]$Kind) {
    if ($Kind -in 'new', 'warn') { $script:HomePend++ }
    [void](Add-Row $HomeStatus (New-Glyph $Glyph 40 $Color) $Title $Sub $null $false $Badge $Kind)
}

$intelDsaAdded = $false

[void](Add-Section $DriverPanel 'Chipset')
switch ($hw.CpuVendor) {
    'AMD' {
        $url = $boot.AmdChipsetUrl
        $ver = if ($url) { [regex]::Match($url, 'software_([\d\.]+?)\.exe').Groups[1].Value } else { '' }
        $title = if ($ver) { "AMD Chipset Software $ver" } else { 'AMD Chipset Software' }
        # Versão instalada: o pacote registra "AMD Chipset Software" na lista de programas
        $cur = @(foreach ($k in 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*') {
            Get-ItemProperty $k -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -eq 'AMD Chipset Software' -and $_.DisplayVersion } | ForEach-Object { [string]$_.DisplayVersion }
        }) | Select-Object -First 1
        $state = 'unknown'
        if ($cur -and $ver) {
            try { $state = if ([version]$cur -ge [version]$ver) { 'ok' } else { 'old' } } catch { $state = if ($cur -eq $ver) { 'ok' } else { 'old' } }
        } elseif (-not $cur) { $state = 'missing' }
        switch ($state) {
            'ok'      { $badge = 'Atualizado'; $kind = 'ok'; $col = '#4F8CFF'; $sub = "Você já tem a versão mais recente ($cur)." }
            'old'     { $badge = 'Atualização disponível'; $kind = 'new'; $col = '#FFFFFF'; $sub = "Instalado: $cur  →  disponível: $ver" }
            'missing' { $badge = 'Não instalado'; $kind = 'warn'; $col = '#F5B451'; $sub = "Versão mais recente: $(if ($ver) { $ver } else { 'consultada na hora de instalar' })" }
            default   { $badge = 'Recomendado'; $kind = 'new'; $col = '#FFFFFF'; $sub = "Instalado: $cur · não consegui consultar a versão mais recente agora." }
        }
        $rowSub = 'Driver de chipset oficial da AMD para Ryzen (AM4 e AM5)' + $(if ($cur) { " · instalado: $cur" } else { '' }) + ' · instalação silenciosa.'
        [void](Add-Row $DriverPanel (New-Icon 'vendor-amd' 40 'A') $title $rowSub `
            (New-Task 'amdchipset' 'Driver de chipset AMD' 1 @{ Url = $url }) $false $badge $kind)
        Add-Status ([string][char]0xE950) $col 'Driver de chipset AMD' $sub $badge $kind
    }
    'Intel' {
        [void](Add-Row $DriverPanel (New-Icon 'vendor-intel' 40 'I') 'Intel Driver & Support Assistant' 'Assistente oficial da Intel: chipset, vídeo integrado, Wi-Fi e Bluetooth.' `
            (New-Task 'inteldsa' 'Intel Driver & Support Assistant' 1) $false 'Recomendado' 'new')
        $intelDsaAdded = $true
        Add-Status ([string][char]0xE950) '#FFFFFF' 'Drivers Intel' 'O Intel Driver & Support Assistant mantém o chipset atualizado.' 'Recomendado' 'new'
    }
    default { [void](Add-Row $DriverPanel (New-Glyph ([char]0xE950) 40 '#929292') 'Processador não reconhecido' 'Use a busca do Windows Update abaixo.' $null $false) }
}

[void](Add-Section $DriverPanel 'Placa de vídeo')
if (-not $hw.Gpus.Count) { [void](Add-Row $DriverPanel (New-Glyph ([char]0xE7F4) 40 '#929292') 'Nenhuma placa de vídeo física encontrada' '' $null $false) }
foreach ($g in $hw.Gpus) {
    switch ($g.Vendor) {
        'NVIDIA' {
            $info = $boot.Nvidia[$g.DevId]
            $cur = ConvertTo-NvidiaVersion $g.DriverVersion
            if ($info) {
                $upToDate = ($cur -eq $info.Version)
                $badge = if ($upToDate) { 'Atualizado' } else { 'Atualização disponível' }
                $kind  = if ($upToDate) { 'ok' } else { 'new' }
                [void](Add-Row $DriverPanel (New-Icon 'vendor-nvidia' 40 'N') "Driver NVIDIA $($info.Version)" `
                    "$($g.Name) · instalado: $cur · download direto da NVIDIA, instalação silenciosa." `
                    (New-Task 'nvidia' "Driver NVIDIA $($info.Version)" 2 @{ Url = $info.Url; DevId = $g.DevId }) $false $badge $kind)
                Add-Status ([string][char]0xE7F4) $(if ($upToDate) { '#4F8CFF' } else { '#FFFFFF' }) "Driver de vídeo NVIDIA" `
                    $(if ($upToDate) { "Você já tem a versão mais recente ($cur)." } else { "Instalado: $cur  →  disponível: $($info.Version)" }) $badge $kind
            } else {
                [void](Add-Row $DriverPanel (New-Icon 'vendor-nvidia' 40 'N') 'NVIDIA App' "Não consegui consultar a NVIDIA agora. O NVIDIA App baixa o driver da $($g.Name)." `
                    (New-Task 'nvapp' 'NVIDIA App' 2) $false)
                Add-Status ([string][char]0xE7F4) '#F5B451' 'Driver de vídeo NVIDIA' "Instalado: $cur · não consegui consultar a versão mais recente agora." 'Não verificado' 'warn'
            }
        }
        'AMD' {
            [void](Add-Row $DriverPanel (New-Icon 'vendor-amd' 40 'A') 'AMD Software: Adrenalin Edition' "$($g.Name) · abre o assistente oficial, que detecta a placa e instala o driver." `
                (New-Task 'amdgpu' 'Driver de vídeo AMD (Adrenalin)' 2) $false 'Recomendado' 'new')
            Add-Status ([string][char]0xE7F4) '#FFFFFF' 'Driver de vídeo AMD' 'O assistente da AMD instala a versão mais recente.' 'Recomendado' 'new'
        }
        'Intel' {
            if (-not $intelDsaAdded) {
                [void](Add-Row $DriverPanel (New-Icon 'vendor-intel' 40 'I') 'Intel Driver & Support Assistant' "$($g.Name) · assistente oficial da Intel." `
                    (New-Task 'inteldsa' 'Intel Driver & Support Assistant' 2) $false)
                $intelDsaAdded = $true
            }
        }
        default { [void](Add-Row $DriverPanel (New-Glyph ([char]0xE7F4) 40 '#929292') $g.Name 'Fabricante sem instalador automático: use o Windows Update abaixo.' $null $false) }
    }
}

function Set-WUPlaceholder([string]$Text) {
    $WUPanel.Children.Clear()
    [void](Add-Row $WUPanel (New-Icon 'vendor-windows' 40 'W') 'Outros drivers' $Text $null $false)
}
Set-WUPlaceholder 'Clique em "Procurar no Windows Update" para listar drivers pendentes de áudio, rede, Wi-Fi, Bluetooth, monitor...'

# Programas
Set-Splash 97
$installed = $boot.Installed
if ($boot.HasWinhance) { [void]$installed.Add('memstechtips.Winhance') }
if ($boot.HasPI) { [void]$installed.Add('Orbmu2k.nvidiaProfileInspector') }
if ($boot.HasLasso) { [void]$installed.Add('BitSum.ProcessLasso') }
foreach ($a in $Apps) {
    if ($a.Kind -eq 'portable' -and (Test-Path -LiteralPath (Get-PortablePath $a.Folder $a.Exe))) { [void]$installed.Add($a.Id) }
    if ($a.Kind -eq 'setup') {
        $hit = foreach ($k in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                              'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*') {
            Get-ItemProperty $k -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -match $a.Product }
        }
        if ($hit) { [void]$installed.Add($a.Id) }
    }
}
if (-not $wingetPath) {
    [void](Add-Row $AppPanel (New-Glyph ([char]0xE7BA) 40 '#F5B451') 'winget não encontrado' 'Instale o "Instalador de Aplicativo" pela Microsoft Store para instalar programas.' $null $false)
}
foreach ($cat in ($Apps | ForEach-Object { $_.Cat } | Select-Object -Unique)) {
    $h = Add-Section $AppPanel $cat
    $h.Margin = '2,4,0,10'
    $wrap = New-Object Windows.Controls.WrapPanel
    $wrap.Margin = '0,0,-12,8'   # compensa a margem direita da última coluna
    [void]$AppPanel.Children.Add($wrap)
    foreach ($a in ($Apps | Where-Object { $_.Cat -eq $cat })) { Add-AppTile $wrap $a $installed.Contains($a.Id) $h }
}
# Cartões responsivos: quantas colunas cabem (mínimo 200 px cada) e esticados para preencher a linha
function Update-TileWidth {
    $avail = $AppPanel.ActualWidth
    if ($avail -lt 50) { return }
    $cols = [Math]::Max(1, [Math]::Floor(($avail + 12) / (200 + 12)))
    $w = [Math]::Floor(($avail + 12) / $cols) - 0.5
    if ($script:TileW -eq $w) { return }
    $script:TileW = $w
    foreach ($tl in $script:Tiles) { $tl.Check.Width = $w }
}
$AppPanel.Add_SizeChanged({ Update-TileWidth })

# Presets
# "Ver configurações": lista Nome -> Valor que abre e fecha embaixo da descrição
function Add-Details($Row, $Rows) {
    if (-not @($Rows).Count) { return }
    $details = New-Object Windows.Controls.Border
    $details.Background = '#111111'; $details.CornerRadius = 8; $details.Padding = '14,10'; $details.Margin = '0,10,0,0'; $details.Visibility = 'Collapsed'
    $grid = New-Object Windows.Controls.Grid
    foreach ($w in '*', 'Auto') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = $w; $grid.ColumnDefinitions.Add($cd) }
    $i = 0
    foreach ($item in $Rows) {
        $rd = New-Object Windows.Controls.RowDefinition; $rd.Height = 'Auto'; $grid.RowDefinitions.Add($rd)
        $a = New-Text $item.Nome 12 '#AFAFAF'; $a.Margin = '0,2'
        $b = New-Text "$($item.Valor)" 12 '#F5F5F5' 'SemiBold'; $b.Margin = '20,2,0,2'; $b.TextAlignment = 'Right'
        [Windows.Controls.Grid]::SetRow($a, $i); [Windows.Controls.Grid]::SetRow($b, $i); [Windows.Controls.Grid]::SetColumn($b, 1)
        [void]$grid.Children.Add($a); [void]$grid.Children.Add($b)
        $i++
    }
    $details.Child = $grid
    $btn = New-Object Windows.Controls.Button
    $btn.Style = $win.FindResource('Link'); $btn.Content = 'Ver configurações  ▾'; $btn.Margin = '0,6,0,0'
    $btn.Tag = $details
    $btn.Add_Click({
        param($s, $e)
        $d = $s.Tag
        if ($d.Visibility -eq 'Visible') { $d.Visibility = 'Collapsed'; $s.Content = 'Ver configurações  ▾' }
        else { $d.Visibility = 'Visible'; $s.Content = 'Ocultar configurações  ▴' }
    })
    [void]$Row.Stack.Children.Add($btn)
    [void]$Row.Stack.Children.Add($details)
}

# Quantos CCDs o processador tem, contando os grupos de cache L3 que o Windows informa.
# No Zen 2 (Ryzen 3000/4000) cada CCD tem 2 CCX, cada um com seu L3, então divide por 2.
function Get-CcdCount([string]$CpuName) {
    try {
        if (-not ('HaycanOptimizer.CpuTopo' -as [type])) {
            Add-Type -Namespace HaycanOptimizer -Name CpuTopo -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError = true)]
static extern bool GetLogicalProcessorInformationEx(int relationship, IntPtr buffer, ref uint length);
public static int CountL3() {
    uint len = 0;
    GetLogicalProcessorInformationEx(2, IntPtr.Zero, ref len);
    if (len == 0) return -1;
    IntPtr buf = Marshal.AllocHGlobal((int)len);
    try {
        if (!GetLogicalProcessorInformationEx(2, buf, ref len)) return -1;
        int count = 0, off = 0;
        while (off < len) {
            int rel = Marshal.ReadInt32(buf, off);
            int size = Marshal.ReadInt32(buf, off + 4);
            if (rel == 2 && Marshal.ReadByte(buf, off + 8) == 3) count++;
            if (size <= 0) break;
            off += size;
        }
        return count;
    } finally { Marshal.FreeHGlobal(buf); }
}
'@
        }
        $l3 = [HaycanOptimizer.CpuTopo]::CountL3()
    } catch { $l3 = 1 }
    if ($l3 -lt 1) { $l3 = 1 }
    if ($CpuName -match 'Ryzen.*\b[34]\d{3}') { $l3 = [Math]::Max(1, [int][Math]::Floor($l3 / 2)) }
    $l3
}

# Resumo legível das regras do prolasso.ini
function Get-LassoSummary([string[]]$Lines) {
    $ini = @{}
    foreach ($l in $Lines) { if ($l -match '^\s*([^=\[;]+?)=(.*)$') { $ini[$Matches[1].Trim()] = $Matches[2].Trim() } }
    $groups = {
        param([string]$v, [int]$n)
        $p = @($v -split ',' | Where-Object { $_ -ne '' })
        $list = New-Object Collections.ArrayList
        for ($i = 0; $i + $n - 1 -lt $p.Count; $i += $n) { [void]$list.Add([string[]]$p[$i..($i + $n - 1)]) }
        , $list
    }
    $onOff = { param($v) if ($v -eq 'true') { 'Ligado' } else { 'Desligado' } }
    $prio = @{ idle = 'Baixa'; belownormal = 'Abaixo do normal'; normal = 'Normal'; abovenormal = 'Acima do normal'; high = 'Alta'; realtime = 'Tempo real' }
    $io   = @{ '0' = 'Muito baixa'; '1' = 'Baixa'; '2' = 'Normal'; '3' = 'Alta' }
    $rows = New-Object Collections.ArrayList
    $add = { param($n, $v) [void]$rows.Add([pscustomobject]@{ Nome = $n; Valor = $v }) }
    & $add 'ProBalance' (& $onOff $ini['OocOn'])
    foreach ($g in (& $groups $ini['DefaultPriorities'] 2)) { & $add "Prioridade de CPU · $($g[0])" $(if ($prio[$g[1]]) { $prio[$g[1]] } else { $g[1] }) }
    foreach ($g in (& $groups $ini['DefaultIOPriorities'] 2)) { & $add "Prioridade de E/S · $($g[0])" $(if ($io[$g[1]]) { $io[$g[1]] } else { $g[1] }) }
    foreach ($g in (& $groups $ini['DefaultAffinitiesEx'] 3)) { & $add "Afinidade de CPU · $($g[0])" "núcleos $($g[2])" }
    foreach ($g in (& $groups $ini['EfficiencyMode'] 2)) { & $add "Modo de eficiência · $($g[0])" $(if ($g[1] -eq '1') { 'Ligado' } else { 'Desligado' }) }
    foreach ($g in (& $groups $ini['DefaultGPUAdapterPreferences'] 2)) {
        & $add "GPU preferida · $(Split-Path $g[0] -Leaf)" $(switch ($g[1]) { '2' { 'Alto desempenho' } '1' { 'Economia de energia' } default { 'Padrão' } })
    }
    if ($ini['StartWithPowerPlan']) { & $add 'Plano de energia ao iniciar' $ini['StartWithPowerPlan'] }
    & $add 'Modo jogo' (& $onOff $ini['GamingModeEnabled'])
    & $add 'SmartTrim (memória)' (& $onOff $ini['SmartTrimIsEnabled'])
    & $add 'Impulsionar janela em primeiro plano' (& $onOff $ini['BoostForegroundProcess'])
    @($rows)
}

# Resumo legível do plano de energia (valores na tomada)
function Get-PowerSummary($Plan) {
    $min  = { param($v) if ($v -eq 0) { 'Nunca' } elseif ($v % 60) { "$v s" } else { "$($v / 60) min" } }
    $pct  = { param($v) "$v%" }
    $onoff = { param($v) if ($v) { 'Sim' } else { 'Não' } }
    $map = [ordered]@{
        '893dee8e-2bef-41e0-89c6-b55d0929964c' = @('Estado mínimo do processador', $pct)
        'bc5038f7-23e0-4960-96da-33abaf5935ec' = @('Estado máximo do processador', $pct)
        'be337238-0d82-4146-a960-4f3749d470c7' = @('Modo de boost do processador', { param($v) @('Desativado', 'Ativado', 'Agressivo', 'Eficiente', 'Eficiente agressivo', 'Agressivo garantido', 'Eficiente agressivo garantido')[$v] })
        '0cc5b647-c1df-4637-891a-dec35c318583' = @('Núcleos mínimos ativos (core parking)', $pct)
        '36687f9e-e3a5-4dbf-b1dc-15eb381c6863' = @('Preferência de energia (EPP, 0 = desempenho)', $pct)
        '5d76a2ca-e8c0-402f-a133-2158492d58ad' = @('Desativar ociosidade do processador', $onoff)
        'ee12f906-d277-404b-b6da-e5fa1a576df5' = @('Economia de energia do PCI Express', { param($v) @('Desligada', 'Moderada', 'Máxima')[$v] })
        '48e6b7a6-50f5-4782-a5d4-53bb8f07e226' = @('Suspensão seletiva USB', { param($v) if ($v) { 'Ativada' } else { 'Desativada' } })
        '0b2d69d7-a2a1-449c-9680-f91c70521c60' = @('Economia de energia do SATA (AHCI)', { param($v) if ($v) { 'Ativada' } else { 'Desativada' } })
        '3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e' = @('Desligar o vídeo após', $min)
        '6738e2c4-e8a5-4a42-b16a-e040e769756e' = @('Desligar o disco após', $min)
        '29f6c1db-86da-48c5-9fdb-f2b67b1f44da' = @('Suspender após', $min)
        '9d7815a6-7ee4-497e-8888-515a05f02364' = @('Hibernar após', $min)
    }
    $rows = New-Object Collections.ArrayList
    foreach ($k in $map.Keys) {
        $c = @($Plan.Configuracoes | Where-Object { $_.Setting -eq $k })[0]
        if ($c) { [void]$rows.Add([pscustomobject]@{ Nome = $map[$k][0]; Valor = [string](& $map[$k][1] ([int64]$c.AC)) }) }
    }
    @($rows)
}

$cs2File = Join-Path $PresetDir 'CS2 - NVIDIA Profile Inspector.nip'
$powerFile = Join-Path $PresetDir 'Plano de energia.json'
$PowerGuid = '7f3c9a1e-5b2d-4e8f-a6c4-0d9e8b7a6c51'   # GUID fixo do plano importado: reimportar atualiza o mesmo plano
$powerPlan = if (Test-Path -LiteralPath $powerFile) { try { Get-Content -LiteralPath $powerFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $null } }
$lassoFile = Join-Path $PresetDir 'Process Lasso - prolasso.ini'
$cs2Sum  = Join-Path $PresetDir 'CS2 - NVIDIA Profile Inspector.resumo.json'
$whFile  = Join-Path $PresetDir 'Winhance - Meu perfil.winhance'

[void](Add-Section $PresetPanel 'Jogos')
if (Test-Path -LiteralPath $cs2File) {
    $rows = if (Test-Path -LiteralPath $cs2Sum) { @(Get-Content -LiteralPath $cs2Sum -Raw -Encoding UTF8 | ConvertFrom-Json) } else { @() }
    $hasNvidia = [bool]($hw.Gpus | Where-Object { $_.Vendor -eq 'NVIDIA' })
    $sub = "Perfil do driver NVIDIA para cs2.exe com $($rows.Count) configurações (energia no máximo desempenho, V-Sync desligado, filtragem de textura em alto desempenho...). Aplicado em silêncio pelo NVIDIA Profile Inspector."
    $r = Add-Row $PresetPanel (New-Icon 'Orbmu2k.nvidiaProfileInspector' 40 'N') 'Counter-Strike 2 — perfil NVIDIA' $sub `
        (New-Task 'preset-cs2' 'Preset CS2 (NVIDIA Profile Inspector)' 8 @{ File = $cs2File; Count = $rows.Count }) $false `
        $(if ($hasNvidia) { 'Seu perfil atual' } else { 'Requer placa NVIDIA' }) $(if ($hasNvidia) { 'ok' } else { 'warn' })
    if (-not $hasNvidia) { $r.Check.IsEnabled = $false }
    Add-Details $r $rows
}

# ---- Limpar shaders do CS2: verificar arquivos, desligar o cache NVIDIA, reiniciar, apagar shaders, religar, reiniciar
$script:ShHasNvidia = [bool]($hw.Gpus | Where-Object { $_.Vendor -eq 'NVIDIA' })
$shCard = New-Object Windows.Controls.Border
$shCard.Style = $win.FindResource('Card'); $shCard.Margin = '0,0,0,12'
$shG = New-Object Windows.Controls.Grid
foreach ($w in 'Auto', '*', 'Auto') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = $w; $shG.ColumnDefinitions.Add($cd) }
$shIc = New-Icon 'game.cs2' 40 'CS'; $shIc.VerticalAlignment = 'Top'; $shIc.Margin = '0,2,16,0'
[void]$shG.Children.Add($shIc)
$shSp = New-Object Windows.Controls.StackPanel
[Windows.Controls.Grid]::SetColumn($shSp, 1)
[void]$shSp.Children.Add((New-Text 'Limpar Shaders' 14 '#F5F5F5' 'SemiBold'))
$shDesc = if ($script:ShHasNvidia) {
    'Verifica os arquivos do CS2 na Steam, desliga o cache de shaders da NVIDIA, reinicia o PC, apaga os shaders da NVIDIA e da Steam, religa o cache e reinicia de novo. O programa abre sozinho depois de cada reinício e continua de onde parou.'
} else {
    'Verifica os arquivos do CS2 na Steam e apaga os shaders do driver de vídeo e da Steam. Bom depois de toda atualização do CS2.'
}
$shD = New-Text $shDesc 12 '#929292'; $shD.Margin = '0,4,16,0'; [void]$shSp.Children.Add($shD)
$script:ShStatus = New-Text '' 12 '#858585'; $script:ShStatus.Margin = '0,8,0,0'; [void]$shSp.Children.Add($script:ShStatus)
[void]$shG.Children.Add($shSp)
$shBp = New-Object Windows.Controls.StackPanel
$shBp.Orientation = 'Horizontal'; $shBp.VerticalAlignment = 'Center'
[Windows.Controls.Grid]::SetColumn($shBp, 2)
$script:ShCancel = New-Object Windows.Controls.Button; $script:ShCancel.Style = $win.FindResource('Btn'); $script:ShCancel.Content = 'Cancelar'; $script:ShCancel.Margin = '0,0,8,0'
$script:ShBtn = New-Object Windows.Controls.Button; $script:ShBtn.Style = $win.FindResource('Primary'); $script:ShBtn.Content = 'Limpar shaders'
[void]$shBp.Children.Add($script:ShCancel); [void]$shBp.Children.Add($script:ShBtn)
[void]$shG.Children.Add($shBp)
$shCard.Child = $shG

function Update-ShaderCard {
    $s = Get-ShaderState
    if ($s) {
        $script:ShStatus.Text = "Em andamento: etapa $($s.Etapa) de 3. Continua sozinho depois de reiniciar o PC."
        $script:ShStatus.Foreground = '#F5B451'
        $script:ShCancel.Visibility = 'Visible'
        $script:ShBtn.Content = 'Continuar'
    } else {
        $script:ShStatus.Text = $(if ($script:ShHasNvidia) { 'Leva alguns minutos e reinicia o PC duas vezes.' } else { 'Leva alguns minutos, sem reiniciar o PC.' })
        $script:ShStatus.Foreground = '#858585'
        $script:ShCancel.Visibility = 'Collapsed'
        $script:ShBtn.Content = 'Limpar shaders'
    }
}

function Register-ShaderResume {
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $arg = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$PSCommandPath`""
    if ($HaycanExe) { $arg += " -HaycanExe `"$HaycanExe`"" }
    $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arg
    $trg = New-ScheduledTaskTrigger -AtLogOn -User $me
    $pr  = New-ScheduledTaskPrincipal -UserId $me -LogonType Interactive -RunLevel Highest
    $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 4)
    Register-ScheduledTask -TaskName $ShaderTaskName -Action $act -Trigger $trg -Principal $pr -Settings $set -Force | Out-Null
}
function Clear-ShaderState {
    Remove-ShaderResumeTask
    Remove-Item -LiteralPath $ShaderStateFile -Force -ErrorAction SilentlyContinue
    Update-ShaderCard
}
function Invoke-ShaderReboot([string]$Para) {
    Update-ShaderCard
    if ($TesteFecharEm -gt 0) { Write-Log "(teste) aqui o PC reiniciaria para $Para."; return }
    & shutdown.exe /r /t 30 /c "Haycan: reiniciando para $Para. O programa abre sozinho depois." | Out-Null
    Write-Log "Reiniciando o PC em 30 segundos para $Para..."
    $r = (Show-Message ("O PC vai reiniciar em 30 segundos para $Para.`n`nSalve o que estiver aberto. O Haycan abre sozinho depois do reinício e continua de onde parou.`n`nOK: reiniciar agora`nCancelar: não reiniciar agora (a limpeza continua quando você reiniciar o PC)") ('Limpar shaders do CS2') ('OKCancel') ('Information'))
    if ($r -eq 'OK') {
        & shutdown.exe /a | Out-Null
        & shutdown.exe /r /t 0 | Out-Null
    } else {
        & shutdown.exe /a | Out-Null
        Write-Log 'Reinício adiado: a limpeza continua quando você reiniciar o PC.'
    }
}
function Start-ShaderWork([string]$Mode, [string[]]$Kinds) {
    $nomes = @{ 'shaders-verificar' = 'Verificar arquivos do CS2 (Steam)'; 'shaders-desligar' = 'Desligar o cache de shaders da NVIDIA'
                'shaders-limpar' = 'Apagar os shaders (NVIDIA/AMD/Intel e Steam)'; 'shaders-religar' = 'Religar o cache de shaders da NVIDIA' }
    $sync.ShaderVerifyOk = $true
    Show-Page 'NavLog'
    Start-Work $Mode @($Kinds | ForEach-Object { New-Task $_ $nomes[$_] 5 }) $true 'Pronto.'
}

function Start-ShaderClean {
    if ($script:Job) { return }
    $s = Get-ShaderState
    if ($s) { Resume-ShaderClean; return }
    if ($script:ShHasNvidia) {
        $q = "Limpar os shaders do CS2?`n`n1. A Steam verifica os arquivos do CS2.`n2. O cache de shaders da NVIDIA é desligado e o PC reinicia.`n3. Depois do reinício, os shaders da NVIDIA e da Steam são apagados, o cache volta como estava e o PC reinicia de novo.`n`nO Haycan abre sozinho depois de cada reinício. Salve o que estiver aberto antes.`n`nNos primeiros minutos de jogo o CS2 pode travar um pouco enquanto recria os shaders: para medir FPS, jogue umas partidas antes."
    } else {
        $q = "Limpar os shaders do CS2?`n`n1. A Steam verifica os arquivos do CS2.`n2. Os shaders do driver de vídeo e da Steam são apagados (a Steam é fechada).`n`nNos primeiros minutos de jogo o CS2 pode travar um pouco enquanto recria os shaders."
    }
    if ((Show-Message ($q) ('Limpar shaders do CS2') ('YesNo') ('Question')) -ne 'Yes') { return }
    if (-not (Find-Cs2Library)) { [void](Show-Message ('Não achei o CS2 instalado pela Steam neste PC.') ('Limpar shaders do CS2') ('OK') ('Warning')); return }
    if (Get-Process cs2 -ErrorAction SilentlyContinue) {
        if ((Show-Message ('O CS2 está aberto. Fechar o jogo agora?') ('Limpar shaders do CS2') ('YesNo') ('Warning')) -ne 'Yes') { return }
        Get-Process cs2 -ErrorAction SilentlyContinue | Stop-Process -Force
        Start-Sleep -Seconds 2
    }
    Write-Log 'Iniciando a limpeza de shaders do CS2...'
    if ($script:ShHasNvidia) {
        Save-ShaderState @{ Etapa = 1; Nvidia = $true }
        if ($TesteFecharEm -le 0) {
            try { Register-ShaderResume } catch {
                Remove-Item -LiteralPath $ShaderStateFile -Force -ErrorAction SilentlyContinue
                [void](Show-Message ("Não consegui agendar a reabertura do programa depois do reinício:`n$($_.Exception.Message)") ('Limpar shaders do CS2') ('OK') ('Warning')); return
            }
        }
        Update-ShaderCard
        Start-ShaderWork 'shaders1' @('shaders-verificar', 'shaders-desligar')
    } else {
        Start-ShaderWork 'shaders-simples' @('shaders-verificar', 'shaders-limpar')
    }
}

# Chamado ao abrir o programa (e pelo botão Continuar): segue a etapa salva
function Resume-ShaderClean {
    if ($script:Job) { return }
    $s = Get-ShaderState
    if (-not $s) {
        Remove-ShaderResumeTask
        return
    }
    $etapa = [int]$s.Etapa
    if ($etapa -le 1) {
        if ($s.Desligado) { $etapa = 2; Save-ShaderState @{ Etapa = 2 } }
        else {
            Write-Log 'A limpeza de shaders anterior parou antes de mudar qualquer coisa: cancelada.'
            Clear-ShaderState; return
        }
    }
    if ($etapa -eq 2) {
        Write-Log 'Continuando a limpeza de shaders do CS2 (etapa 2 de 3)...'
        Start-ShaderWork 'shaders2' @('shaders-limpar', 'shaders-religar')
    } else {
        Clear-ShaderState
        Write-Log 'Limpeza de shaders do CS2 concluída.'
        Show-Page 'NavClean'
        [void](Show-Message ("Limpeza de shaders do CS2 concluída!`n`nOs arquivos do jogo foram verificados, os shaders apagados e o cache de shaders da NVIDIA voltou como estava.`n`nNos primeiros minutos de jogo o CS2 recria os shaders e pode travar um pouco: para medir FPS, jogue umas partidas (ou rode o mapa de benchmark algumas vezes) antes.") ('Limpar shaders do CS2') ('OK') ('Information'))
    }
}

function Cancel-ShaderClean {
    if ($script:Job) { return }
    $s = Get-ShaderState
    if (-not $s) { Update-ShaderCard; return }
    if ((Show-Message ('Cancelar a limpeza de shaders? O cache de shaders da NVIDIA volta como estava.') ('Limpar shaders do CS2') ('YesNo') ('Question')) -ne 'Yes') { return }
    if ($s.Desligado) { Start-ShaderWork 'shaders-cancelar' @('shaders-religar') } else { Clear-ShaderState; Write-Log 'Limpeza de shaders cancelada.' }
}

# Fim de cada etapa (chamado pelo Complete-Work)
function Complete-ShaderStage([string]$Mode, [int]$Fails) {
    switch ($Mode) {
        'shaders-simples' {
            $msg = if ($Fails) { 'A limpeza terminou com erro. Veja os detalhes no Registro.' }
                   else { "Shaders do CS2 limpos!`n`nNos primeiros minutos de jogo o CS2 recria os shaders e pode travar um pouco." }
            if (-not $sync.ShaderVerifyOk) { $msg += "`n`nNão consegui confirmar a verificação dos arquivos: confira na Steam." }
            [void](Show-Message ($msg) ('Limpar shaders do CS2') ('OK') ('Information'))
        }
        'shaders1' {
            $s = Get-ShaderState
            if (-not $s -or -not $s.Desligado) {
                Clear-ShaderState
                [void](Show-Message ('Não consegui desligar o cache de shaders da NVIDIA, então a limpeza foi cancelada sem mudar nada. Veja os detalhes no Registro.') ('Limpar shaders do CS2') ('OK') ('Warning'))
                return
            }
            if ($Fails -or -not $sync.ShaderVerifyOk) {
                $r = (Show-Message ("A verificação dos arquivos do CS2 não foi confirmada (veja o Registro).`n`nContinuar a limpeza e reiniciar o PC mesmo assim?") ('Limpar shaders do CS2') ('YesNo') ('Warning'))
                if ($r -ne 'Yes') { Start-ShaderWork 'shaders-cancelar' @('shaders-religar'); return }
            }
            Save-ShaderState @{ Etapa = 2 }
            Invoke-ShaderReboot 'apagar os shaders (etapa 2 de 3)'
        }
        'shaders2' {
            Save-ShaderState @{ Etapa = 3 }
            if ($Fails) { [void](Show-Message ('A etapa 2 terminou com erro (veja o Registro). Se o cache de shaders não voltou, ajuste no Painel de Controle da NVIDIA.') ('Limpar shaders do CS2') ('OK') ('Warning')) }
            Invoke-ShaderReboot 'terminar a limpeza (etapa 3 de 3)'
        }
        'shaders-cancelar' {
            Clear-ShaderState
            Write-Log 'Limpeza de shaders cancelada.'
            [void](Show-Message ($(if ($Fails) { 'Não consegui voltar o cache de shaders da NVIDIA: ajuste no Painel de Controle da NVIDIA (Configurações 3D > Tamanho do cache de shaders).' } else { 'Limpeza cancelada. O cache de shaders da NVIDIA voltou como estava.' })) ('Limpar shaders do CS2') ('OK') ('Information'))
        }
    }
    Update-ShaderCard
}

$script:ShBtn.Add_Click({ Start-ShaderClean })
$script:ShCancel.Add_Click({ Cancel-ShaderClean })
Update-ShaderCard

# ---- Usar OBS para clipar: OBS abre com o Windows, minimizado, com o Replay Buffer ligado (obs-bandeja.bat) + atalho "Salvar replay"
# Cópia embutida do obs-bandeja.bat: se a pessoa não tiver o .bat, ele é criado na pasta scripts do programa
$ObsBatSrc = @'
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
'@
function Get-ObsBat {
    $f = @((Join-Path $Root 'scripts\obs-bandeja.bat'), (Join-Path ([Environment]::GetFolderPath('Desktop')) 'obs\obs-bandeja.bat'),
           'C:\Users\Usuario\Desktop\obs\obs-bandeja.bat' | Where-Object { Test-Path -LiteralPath $_ })[0]
    if ($f) { return $f }
    $f = Join-Path $Root 'scripts\obs-bandeja.bat'
    New-Item -ItemType Directory -Force -Path (Split-Path $f) | Out-Null
    [IO.File]::WriteAllText($f, (($ObsBatSrc -replace "`r?`n", "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
    Write-Log "OBS: obs-bandeja.bat criado em $f"
    return $f
}
$script:ObsKey = $null   # @{ Key = 'OBS_KEY_F9'; Ctrl; Shift; Alt; Text }
function ConvertTo-ObsKey([Windows.Input.Key]$k) {
    $n = $k.ToString()
    if ($n -match '^[A-Z]$' -or $n -match '^F([1-9]|1\d|2[0-4])$') { return "OBS_KEY_$n" }
    if ($n -match '^D(\d)$') { return "OBS_KEY_$($Matches[1])" }
    if ($n -match '^NumPad(\d)$') { return "OBS_KEY_NUM$($Matches[1])" }
    $map = @{ Multiply='NUMASTERISK'; Add='NUMPLUS'; Subtract='NUMMINUS'; Decimal='NUMPERIOD'; Divide='NUMSLASH'; Insert='INSERT'; Delete='DELETE'
              Home='HOME'; End='END'; PageUp='PAGEUP'; Next='PAGEDOWN'; Prior='PAGEUP'; PageDown='PAGEDOWN'; Snapshot='PRINT'; PrintScreen='PRINT'; Pause='PAUSE'
              Scroll='SCROLLLOCK'; Space='SPACE'; Tab='TAB'; Return='RETURN'; Enter='RETURN'; Up='UP'; Down='DOWN'; Left='LEFT'; Right='RIGHT' }
    if ($map.ContainsKey($n)) { return "OBS_KEY_$($map[$n])" }
    return $null
}
function Set-ObsIni([string]$Path, [string]$Section, [string]$Key, [string]$Value) {
    $lines = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $Path) { [IO.File]::ReadAllText($Path).TrimEnd("`r", "`n") -split "`r?`n" | ForEach-Object { $lines.Add($_) } }
    $start = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim() -eq "[$Section]") { $start = $i; break } }
    if ($start -lt 0) { if ($lines.Count) { $lines.Add('') }; $lines.Add("[$Section]"); $lines.Add("$Key=$Value") }
    else {
        $end = $lines.Count
        for ($i = $start + 1; $i -lt $lines.Count; $i++) { if ($lines[$i].TrimStart().StartsWith('[')) { $end = $i; break } }
        $found = $false
        for ($i = $start + 1; $i -lt $end; $i++) { if ($lines[$i] -match "^\s*$([regex]::Escape($Key))\s*=") { $lines[$i] = "$Key=$Value"; $found = $true; break } }
        if (-not $found) { $ins = $end; while ($ins -gt $start + 1 -and $lines[$ins - 1].Trim() -eq '') { $ins-- }; $lines.Insert($ins, "$Key=$Value") }
    }
    [IO.File]::WriteAllText($Path, (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
}

# ---- Campo de atalho (OBS e Discord): clique para gravar, aperte a tecla; as teclas aparecem como "keycaps"
function New-KeyCap([string]$Text) {
    $b = New-Object Windows.Controls.Border
    $b.Background = '#262626'; $b.BorderBrush = '#3B3B3B'; $b.BorderThickness = '1,1,1,2'; $b.CornerRadius = 6
    $b.Padding = '9,3'; $b.MinWidth = 28; $b.VerticalAlignment = 'Center'
    $t = New-Text $Text 12 '#F5F5F5' 'SemiBold'; $t.HorizontalAlignment = 'Center'; $t.TextWrapping = 'NoWrap'
    $b.Child = $t
    return $b
}
function New-HotkeyField([string]$Caption, [string]$Kind, [string]$Tip) {
    $wrap = [Windows.Markup.XamlReader]::Parse(@'
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Margin="0,12,0,0" HorizontalAlignment="Left">
  <TextBlock Name="Caption" FontSize="10" FontWeight="SemiBold" Foreground="#717171"/>
  <Border Name="Box" Focusable="True" Cursor="Hand" Margin="0,6,0,0" HorizontalAlignment="Left"
          Background="#111111" BorderBrush="#2E2E2E" BorderThickness="1" CornerRadius="8" Padding="10,6">
    <StackPanel Orientation="Horizontal">
      <TextBlock Text="&#xE765;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="14" Foreground="#4F8CFF"
                 VerticalAlignment="Center" Margin="0,0,10,0"/>
      <StackPanel Name="Caps" Orientation="Horizontal" MinHeight="24" VerticalAlignment="Center" Margin="0,0,2,0"/>
    </StackPanel>
  </Border>
</StackPanel>
'@)
    $box = $wrap.FindName('Box')
    $box.FocusVisualStyle = $null
    $box.ToolTip = $Tip
    $wrap.FindName('Caption').Text = $Caption
    $st = @{ Border = $box; Caps = $wrap.FindName('Caps'); Rec = $false; Key = $null; Kind = $Kind; Status = $null }
    $box.Tag = $st; $wrap.Tag = $st
    $box.Add_MouseEnter({ param($s) Update-HotkeyField $s })
    $box.Add_MouseLeave({ param($s) Update-HotkeyField $s })
    $box.Add_LostKeyboardFocus({ param($s) Stop-HotkeyRec $s })
    $box.Add_PreviewMouseDown({
        param($s, $e)
        $e.Handled = $true
        $st = $s.Tag
        if ($st.Rec -and $e.ChangedButton -in 'XButton1', 'XButton2') {
            $n = if ($e.ChangedButton -eq 'XButton1') { 4 } else { 5 }
            Set-HotkeyFromInput $s @{ Obs = "OBS_KEY_MOUSE$n"; Vk = 0; Mouse = $n; Label = "Mouse $n" }
            return
        }
        if ($e.ChangedButton -eq 'Left') {
            if ($st.Rec) { Stop-HotkeyRec $s; return }
            [void]$s.Focus(); [void][Windows.Input.Keyboard]::Focus($s)
            $st.Rec = $true; Update-HotkeyField $s
        }
    })
    $box.Add_PreviewKeyDown({
        param($s, $e)
        $st = $s.Tag
        if (-not $st.Rec) { return }
        $e.Handled = $true
        $k = switch ($e.Key) { 'System' { $e.SystemKey } 'DeadCharProcessed' { $e.DeadCharProcessedKey } 'ImeProcessed' { $e.ImeProcessedKey } default { $e.Key } }
        if ($k -in 'LeftCtrl', 'RightCtrl', 'LeftShift', 'RightShift', 'LeftAlt', 'RightAlt', 'LWin', 'RWin') { return }
        if ($k -eq 'Escape') { Stop-HotkeyRec $s; return }
        $o = ConvertTo-ObsKey $k
        if ($st.Kind -eq 'obs' -and -not $o) {
            if ($st.Status) { $st.Status.Text = "A tecla $k não é suportada: use letras, números, F1-F24, teclado numérico ou o botão lateral do mouse."; $st.Status.Foreground = '#F5B451' }
            return
        }
        $lbl = switch -regex ($k.ToString()) { '^D(\d)$' { $Matches[1] } '^NumPad(\d)$' { "Num $($Matches[1])" } '^Next$' { 'PageDown' } '^Prior$' { 'PageUp' } '^Snapshot$' { 'PrintScreen' } '^Oem' { $k.ToString() -replace '^Oem', '' } default { $k.ToString() } }
        Set-HotkeyFromInput $s @{ Obs = $o; Vk = [Windows.Input.KeyInterop]::VirtualKeyFromKey($k); Mouse = 0; Label = $lbl }
    })
    $wrap
}
# Redesenha o campo: teclas gravadas, gravando ("Pressione a tecla...") ou vazio
function Update-HotkeyField($Box) {
    $st = $Box.Tag; $b = $st.Border; $c = $st.Caps; $c.Children.Clear()
    if ($st.Rec) {
        $b.BorderBrush = '#4F8CFF'; $b.Background = '#121C33'
        $t = New-Text 'Pressione uma tecla…' 12 '#4F8CFF' 'SemiBold'; $t.VerticalAlignment = 'Center'; [void]$c.Children.Add($t)
        $esc = New-KeyCap 'Esc'; $esc.Margin = '10,0,0,0'; $esc.Opacity = 0.6; [void]$c.Children.Add($esc)
        return
    }
    $hover = $b.IsMouseOver
    $b.BorderBrush = $(if ($hover) { '#3F3F3F' } else { '#2E2E2E' }); $b.Background = $(if ($hover) { '#161616' } else { '#111111' })
    if ($st.Key) {
        $parts = @($st.Key.Text -split '\s*\+\s*')
        for ($i = 0; $i -lt $parts.Count; $i++) {
            if ($i) { $p = New-Text '+' 12 '#656565'; $p.Margin = '5,0'; $p.VerticalAlignment = 'Center'; [void]$c.Children.Add($p) }
            [void]$c.Children.Add((New-KeyCap $parts[$i]))
        }
    } else {
        $t = New-Text 'Escolher atalho' 12 '#858585'; $t.VerticalAlignment = 'Center'; [void]$c.Children.Add($t)
    }
}
function Stop-HotkeyRec($Box) { if ($Box.Tag.Rec) { $Box.Tag.Rec = $false; Update-HotkeyField $Box } }
function Set-HotkeyFromInput($Box, [hashtable]$In) {
    $m = [Windows.Input.Keyboard]::Modifiers
    $ctrl  = $m.HasFlag([Windows.Input.ModifierKeys]::Control)
    $shift = $m.HasFlag([Windows.Input.ModifierKeys]::Shift)
    $alt   = $m.HasFlag([Windows.Input.ModifierKeys]::Alt)
    $parts = @(); if ($ctrl) { $parts += 'Ctrl' }; if ($shift) { $parts += 'Shift' }; if ($alt) { $parts += 'Alt' }
    $key = @{ Key = $In.Obs; Vk = [int]$In.Vk; Mouse = [int]$In.Mouse; Ctrl = $ctrl; Shift = $shift; Alt = $alt; Text = (($parts + $In.Label) -join ' + ') }
    $st = $Box.Tag
    $st.Key = $key; $st.Rec = $false
    Update-HotkeyField $Box
    try {
        if ($st.Kind -eq 'obs') { $script:ObsKey = $key; Save-ObsHotkey }
        elseif ($st.Kind -eq 'discord') { $script:DiscordKey = $key; Save-DiscordHotkey }
    } catch {
        if ($st.Status) { $st.Status.Text = "Erro ao gravar o atalho: $($_.Exception.Message)"; $st.Status.Foreground = '#F5B451' }
    }
}

$obCard = New-Object Windows.Controls.Border
$obCard.Style = $win.FindResource('Card'); $obCard.Margin = '0,0,0,12'
$obG = New-Object Windows.Controls.Grid
foreach ($w in 'Auto', '*', 'Auto') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = $w; $obG.ColumnDefinitions.Add($cd) }
$obIc = New-Icon 'OBSProject.OBSStudio' 40 'OBS'; $obIc.VerticalAlignment = 'Top'; $obIc.Margin = '0,2,16,0'
[void]$obG.Children.Add($obIc)
$obSp = New-Object Windows.Controls.StackPanel
[Windows.Controls.Grid]::SetColumn($obSp, 1)
[void]$obSp.Children.Add((New-Text 'Usar o OBS para clipar' 14 '#F5F5F5' 'SemiBold'))
$obD = New-Text 'O OBS abre junto com o Windows, minimizado na bandeja e com o Replay Buffer ligado. Aperte o atalho abaixo para salvar os últimos segundos (Salvar replay).' 12 '#929292'
$obD.Margin = '0,4,16,0'; [void]$obSp.Children.Add($obD)
$script:ObsKeyBox = New-HotkeyField 'ATALHO PARA SALVAR REPLAY' 'obs' 'Clique e aperte a tecla ou combinação (ex.: F9, Ctrl+Shift+S ou o botão lateral do mouse): ela vai direto para o Salvar replay do OBS.'
[void]$obSp.Children.Add($script:ObsKeyBox)
$script:ObsStatus = New-Text '' 12 '#858585'; $script:ObsStatus.Margin = '0,8,0,0'; [void]$obSp.Children.Add($script:ObsStatus)
$script:ObsKeyBox.Tag.Status = $script:ObsStatus
[void]$obG.Children.Add($obSp)
$script:ObsBtn = New-Object Windows.Controls.Button; $script:ObsBtn.Style = $win.FindResource('Primary'); $script:ObsBtn.Content = 'Iniciar com o Windows'
$script:ObsBtn.VerticalAlignment = 'Center'; [Windows.Controls.Grid]::SetColumn($script:ObsBtn, 2)
[void]$obG.Children.Add($script:ObsBtn)
$obCard.Child = $obG

$obCfg = try { Get-Content -LiteralPath (Join-Path $env:LOCALAPPDATA 'HaycanOptimizer\config.json') -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $null }
if ($obCfg -and $obCfg.PSObject.Properties['ObsKey'] -and $obCfg.ObsKey) {
    $ok = $obCfg.ObsKey
    $script:ObsKey = @{ Key = $ok.Key; Ctrl = [bool]$ok.Ctrl; Shift = [bool]$ok.Shift; Alt = [bool]$ok.Alt; Text = $ok.Text }
    $script:ObsKeyBox.Tag.Key = $script:ObsKey
}
Update-HotkeyField $script:ObsKeyBox
$script:ObsStatus.Text = if (Test-Path -LiteralPath (Join-Path $PresetDir 'obs\basic.ini')) { 'Ao clicar em "Iniciar com o Windows", a configuração do OBS do Haycan (cenas, fontes, filtros, áudio e gravação) também é importada.' } else { '' }

function Get-ObsProfiles {
    @(Get-ChildItem -LiteralPath (Join-Path $env:APPDATA 'obs-studio\basic\profiles') -Directory -ErrorAction SilentlyContinue |
      Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'basic.ini') })
}
# Abre o OBS minimizado na bandeja com o Replay Buffer (pela tarefa do obs-bandeja.bat, se existir)
function Start-ObsTray {
    try { Start-ScheduledTask -TaskName 'OBS Studio (bandeja)' -ErrorAction Stop; return } catch {}
    $dir = $null
    try { $dir = (Get-ItemProperty 'HKLM:\SOFTWARE\OBS Studio').'(default)' } catch {}
    if (-not $dir) { $dir = Join-Path $env:ProgramFiles 'obs-studio' }
    $bin = Join-Path $dir 'bin\64bit'
    Start-Process -FilePath (Join-Path $bin 'obs64.exe') -WorkingDirectory $bin -ArgumentList '--minimize-to-tray --startreplaybuffer --disable-shutdown-check'
}
# Fecha o OBS (pergunta antes). O OBS regrava as configurações ao fechar, então os arquivos só podem mudar com ele fechado.
function Close-ObsForConfig([string]$Why) {
    if (-not (Get-Process obs64 -ErrorAction SilentlyContinue)) { return $true }
    if ((Show-Message ("O OBS está aberto e precisa reiniciar para $Why.`n`nReiniciar o OBS agora? (pare a gravação/live antes)") ('Usar o OBS para clipar') ('YesNo') ('Question')) -ne 'Yes') { return $false }
    Get-Process obs64 -ErrorAction SilentlyContinue | Stop-Process -Force
    for ($i = 0; $i -lt 20 -and (Get-Process obs64 -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 250 }
    Start-Sleep -Milliseconds 500
    return $true
}
function Write-ObsHotkey {
    $k = $script:ObsKey
    $h = [ordered]@{ key = $k.Key }
    if ($k.Shift) { $h.shift = $true }; if ($k.Ctrl) { $h.control = $true }; if ($k.Alt) { $h.alt = $true }
    $bind = $h | ConvertTo-Json -Compress
    foreach ($p in Get-ObsProfiles) {
        $ini = Join-Path $p.FullName 'basic.ini'
        Copy-Item -LiteralPath $ini -Destination "$ini.bak" -Force
        # OBS 30+: atalho "Salvar replay" em [Hotkeys] OBSBasic.SaveReplayBuffer
        Set-ObsIni $ini 'Hotkeys' 'OBSBasic.SaveReplayBuffer' ('{"bindings":[' + $bind + ']}')
        # Versões antigas do OBS guardavam no atalho da própria saída do replay
        if ([IO.File]::ReadAllText($ini) -match '(?m)^\s*ReplayBuffer\s*=') { Set-ObsIni $ini 'Hotkeys' 'ReplayBuffer' ('{"ReplayBuffer.Save":[' + $bind + ']}') }
        Set-ObsIni $ini 'SimpleOutput' 'RecRB' 'true'
        Set-ObsIni $ini 'AdvOut' 'RecRB' 'true'
        Write-Log "OBS: atalho Salvar replay = $($k.Text) no perfil $($p.Name) (backup: basic.ini.bak)"
    }
    Update-ObsSceneTitle $k.Text
    $script:Config | Add-Member -NotePropertyName ObsKey -NotePropertyValue ([pscustomobject]$k) -Force
    try { Save-Config } catch {}
}
# Cenas com nome "... | <TECLA> SALVA REPLAY" passam a mostrar a tecla escolhida (ex.: "CS2 | CTRL+F10 SALVA REPLAY")
function Update-ObsSceneTitle([string]$KeyText) {
    $label = ($KeyText -replace '\s*\+\s*', '+').ToUpper()
    foreach ($f in Get-ChildItem -LiteralPath (Join-Path $env:APPDATA 'obs-studio\basic\scenes') -Filter *.json -ErrorAction SilentlyContinue) {
        $txt = [IO.File]::ReadAllText($f.FullName)
        $olds = @([regex]::Matches($txt, '"((?:[^"\\]|\\.)*?\sSALVA REPLAY)"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        $changed = $false
        foreach ($old in $olds) {
            $m = [regex]::Match($old, '^(.*\|\s*|)(.*?)(\s+SALVA REPLAY)$')
            $new = $m.Groups[1].Value + $label + $m.Groups[3].Value
            if ($new -ne $old) { $txt = $txt.Replace("`"$old`"", "`"$new`""); $changed = $true; Write-Log "OBS: cena `"$old`" renomeada para `"$new`"" }
        }
        if ($changed) {
            Copy-Item -LiteralPath $f.FullName -Destination "$($f.FullName).bak" -Force
            [IO.File]::WriteAllText($f.FullName, $txt, (New-Object System.Text.UTF8Encoding($false)))
        }
    }
}
# Chamado assim que a pessoa escolhe a tecla: grava direto no "Salvar replay" do OBS
function Save-ObsHotkey {
    if (-not (Get-ObsProfiles).Count) {
        $script:ObsStatus.Text = 'Ainda não há configuração do OBS neste PC: clique em "Iniciar com o Windows" (o atalho escolhido vai junto).'; $script:ObsStatus.Foreground = '#F5B451'; return
    }
    $wasOpen = [bool](Get-Process obs64 -ErrorAction SilentlyContinue)
    if (-not (Close-ObsForConfig 'trocar o atalho')) {
        $script:ObsStatus.Text = 'O atalho não foi gravado: o OBS precisa reiniciar. Escolha a tecla de novo quando puder.'; $script:ObsStatus.Foreground = '#F5B451'; return
    }
    Write-ObsHotkey
    if ($wasOpen) { Start-ObsTray; Write-Log 'OBS reaberto com o novo atalho.' }
    $script:ObsStatus.Text = "Atalho gravado no OBS (Salvar replay): $($script:ObsKey.Text)"; $script:ObsStatus.Foreground = '#4F8CFF'
}

$script:ObsBtn.Add_Click({ try { Invoke-ObsSetup } catch { [void](Show-Message ("Erro ao configurar o OBS:`n$($_.Exception.Message)") ('Usar o OBS para clipar') ('OK') ('Error')) } })
# Importa a configuração do OBS que vem com o programa (presets\obs) como perfil e coleção de cenas "Haycan" e deixa ativos.
# Os perfis e cenas que já existem no OBS continuam lá. A pasta de gravação vai para a pasta Vídeos do Windows.
function Import-ObsConfig {
    $src = Join-Path $PresetDir 'obs'
    if (-not (Test-Path -LiteralPath (Join-Path $src 'basic.ini'))) { return $false }
    $cfg = Join-Path $env:APPDATA 'obs-studio'
    $prof = Join-Path $cfg 'basic\profiles\Haycan'
    $scn  = Join-Path $cfg 'basic\scenes'
    New-Item -ItemType Directory -Force -Path $prof, $scn | Out-Null

    # Perfil: saída (gravação, Replay Buffer), vídeo, áudio e atalhos
    $ini = Join-Path $prof 'basic.ini'
    if (Test-Path -LiteralPath $ini) { Copy-Item -LiteralPath $ini -Destination "$ini.bak" -Force }
    Copy-Item -LiteralPath (Join-Path $src 'basic.ini') -Destination $ini -Force
    Set-ObsIni $ini 'General' 'Name' 'Haycan'
    $vid = [Environment]::GetFolderPath('MyVideos') -replace '\\', '/'
    Set-ObsIni $ini 'SimpleOutput' 'FilePath' $vid
    Set-ObsIni $ini 'AdvOut' 'RecFilePath' $vid
    Set-ObsIni $ini 'AdvOut' 'FFFilePath' $vid
    # Codificador: o da configuração é NVENC; sem placa NVIDIA usa o da placa (AMD/Intel) ou o x264
    $vendors = @($hw.Gpus | ForEach-Object { $_.Vendor })
    $encs = @(Get-ChildItem -LiteralPath $src -Filter '*Encoder.json' -ErrorAction SilentlyContinue)
    if ($vendors -contains 'NVIDIA') {
        foreach ($e in $encs) { Copy-Item -LiteralPath $e.FullName -Destination (Join-Path $prof $e.Name) -Force }
    } else {
        $adv, $simple = if ($vendors -contains 'AMD') { 'h264_texture_amf', 'amd' } elseif ($vendors -contains 'Intel') { 'obs_qsv11_v2', 'qsv' } else { 'obs_x264', 'x264' }
        Set-ObsIni $ini 'AdvOut' 'Encoder' $adv; Set-ObsIni $ini 'AdvOut' 'RecEncoder' $adv
        Set-ObsIni $ini 'SimpleOutput' 'StreamEncoder' $simple; Set-ObsIni $ini 'SimpleOutput' 'RecEncoder' $simple
        foreach ($e in $encs) { Remove-Item -LiteralPath (Join-Path $prof $e.Name) -Force -ErrorAction SilentlyContinue }
        Write-Log "OBS: sem placa NVIDIA, codificador trocado para $adv."
    }

    # Coleção de cenas: cenas, fontes, filtros e propriedades avançadas de áudio
    $sj = Join-Path $scn 'Haycan.json'
    if (Test-Path -LiteralPath $sj) { Copy-Item -LiteralPath $sj -Destination "$sj.bak" -Force }
    $txt = [IO.File]::ReadAllText((Join-Path $src 'scenes.json'))
    $txt = ([regex]'"name"\s*:\s*"(?:[^"\\]|\\.)*"').Replace($txt, '"name":"Haycan"', 1)
    [IO.File]::WriteAllText($sj, $txt, (New-Object System.Text.UTF8Encoding($false)))

    # Deixa o perfil e as cenas ativos (user.ini no OBS 31+, global.ini nas versões antigas)
    $inis = @('user.ini', 'global.ini' | ForEach-Object { Join-Path $cfg $_ } | Where-Object { Test-Path -LiteralPath $_ })
    if (-not $inis.Count) { $inis = @((Join-Path $cfg 'user.ini'), (Join-Path $cfg 'global.ini')) }
    foreach ($g in $inis) {
        if (Test-Path -LiteralPath $g) { Copy-Item -LiteralPath $g -Destination "$g.bak" -Force }
        Set-ObsIni $g 'General' 'FirstRun' 'true'   # não abre o assistente de configuração automática
        Set-ObsIni $g 'Basic' 'Profile' 'Haycan'
        Set-ObsIni $g 'Basic' 'ProfileDir' 'Haycan'
        Set-ObsIni $g 'Basic' 'SceneCollection' 'Haycan'
        Set-ObsIni $g 'Basic' 'SceneCollectionFile' 'Haycan.json'
    }
    Write-Log "OBS: configuração importada (perfil e cenas `"Haycan`"). Gravações em: $vid"
    return $true
}

function Invoke-ObsSetup([switch]$NoAsk) {
    $t = 'Usar o OBS para clipar'
    $obsDir = $null
    try { $obsDir = (Get-ItemProperty 'HKLM:\SOFTWARE\OBS Studio').'(default)' } catch {}
    if (-not $obsDir) { $obsDir = Join-Path $env:ProgramFiles 'obs-studio' }
    $hasObs = Test-Path -LiteralPath (Join-Path $obsDir 'bin\64bit\obs64.exe')
    if (-not $hasObs -and $NoAsk) {
        [void](Show-Message ('Não encontrei o OBS Studio depois de instalar. Veja os detalhes no Registro.') ($t) ('OK') ('Warning')); return
    }
    if (-not $hasObs -and -not $wingetPath) {
        [void](Show-Message ('O OBS Studio não está instalado e o winget não foi encontrado para instalá-lo. Instale o "Instalador de Aplicativo" pela Microsoft Store e clique aqui de novo.') ($t) ('OK') ('Warning')); return
    }
    $hasCfg = Test-Path -LiteralPath (Join-Path $PresetDir 'obs\basic.ini')
    $q = "O OBS vai abrir junto com o Windows, minimizado e com o Replay Buffer ligado."
    if ($hasCfg) { $q += "`n`nTambém vai importar a configuração do OBS do Haycan: cenas, fontes, filtros, propriedades avançadas de áudio e gravação (salva na pasta Vídeos). Ela entra como perfil e coleção de cenas `"Haycan`"; os seus perfis e cenas atuais continuam no OBS." }
    if (-not $hasObs) { $q = "O OBS Studio não está instalado: ele vai ser instalado primeiro (pelo winget).`n`n$q" }
    if (-not $NoAsk -and (Show-Message ("$q`n`nContinuar?") ($t) ('YesNo') ('Question')) -ne 'Yes') { return }
    if (-not $hasObs) {
        # Instala em segundo plano; quando terminar sem erro, volta aqui e configura sem perguntar de novo
        Write-Log 'OBS Studio não encontrado: instalando antes de configurar...'
        $script:AfterWork = { Invoke-ObsSetup -NoAsk }
        Show-Page 'NavLog'
        Start-Work 'install' @(New-Task 'winget' 'OBS Studio' 5 @{ Id = 'OBSProject.OBSStudio'; AsUser = $false }) $true
        return
    }
    if (-not (Close-ObsForConfig 'aplicar a configuração')) { return }
    if ($hasCfg) { [void](Import-ObsConfig) }
    if ($script:ObsKey -and (Get-ObsProfiles).Count) { Write-ObsHotkey }
    $bat = Get-ObsBat
    Write-Log "OBS: rodando $bat..."
    Start-Process -FilePath $bat -Wait
    Start-ObsTray
    Write-Log 'OBS aberto na bandeja com o Replay Buffer ligado.'
    $txt = if ($script:ObsKey) { " Salvar replay: $($script:ObsKey.Text)" } else { '' }
    $script:ObsStatus.Text = "Configurado: o OBS abre com o Windows, minimizado e com o Replay Buffer ligado.$txt"; $script:ObsStatus.Foreground = '#4F8CFF'
    [void](Show-Message ("Pronto!`n`nO OBS abre com o Windows, minimizado e com o Replay Buffer ligado.$(if ($script:ObsKey) { "`nAperte $($script:ObsKey.Text) para salvar o replay (clipe)." })") ($t) ('OK') ('Information'))
}

# ---- Steam e Discord: configurações copiadas do PC do Haycan (presets\steam.json e presets\discord.json)
$steamFile   = Join-Path $PresetDir 'steam.json'
$discordFile = Join-Path $PresetDir 'discord.json'
[void](Add-Section $PresetPanel 'Programas')

if (Test-Path -LiteralPath $steamFile) {
    $sp = try { Get-Content -LiteralPath $steamFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $null }
    $n = if ($sp) { @($sp.Registro.PSObject.Properties).Count + @($sp.ConfigVdf.PSObject.Properties).Count + @($sp.LocalConfig.PSObject.Properties).Count + @($sp.LocalConfigConta.PSObject.Properties).Count + 1 } else { 0 }
    $sub = "Suas configurações atuais da Steam ($n opções de Steam > Configurações): idioma, biblioteca em modo de baixo desempenho, overlay com contador de FPS, notificações e sons de amigos, voz, downloads, controle e mais. " +
           'Vale para todas as contas da Steam do PC. A Steam é fechada e reaberta sozinha; login, amigos e jogos não mudam. ' +
           'Se a Steam não estiver instalada, ela é instalada antes e abre para você fazer login.'
    [void](Add-Row $PresetPanel (New-Icon 'Valve.Steam' 40 'S') 'Steam — minhas configurações' $sub `
        (New-Task 'preset-steam' 'Preset da Steam' 9 @{ File = $steamFile }) $false 'Seu perfil atual' 'ok')
}

function ConvertTo-DiscordBind($K) {
    $a = New-Object System.Collections.ArrayList
    if ($K.Ctrl)  { [void]$a.Add(@(0, 162, '0:0')) }
    if ($K.Shift) { [void]$a.Add(@(0, 160, '0:0')) }
    if ($K.Alt)   { [void]$a.Add(@(0, 164, '0:0')) }
    if ($K.Mouse) { [void]$a.Add(@(1, [int]$K.Mouse, '0:0')) } else { [void]$a.Add(@(0, [int]$K.Vk, '0:0')) }
    ConvertTo-Json -InputObject $a -Compress -Depth 5
}
# Chamado assim que a pessoa escolhe a tecla: grava direto no atalho "Ativar/desativar microfone" do Discord
function Save-DiscordHotkey {
    $k = $script:DiscordKey
    $st = $script:DcKeyBox.Tag.Status
    $bind = ConvertTo-DiscordBind $k
    $script:Config | Add-Member -NotePropertyName DiscordKey -NotePropertyValue ([pscustomobject]@{ Text = $k.Text; Bind = $bind; Vk = $k.Vk; Mouse = $k.Mouse; Ctrl = $k.Ctrl; Shift = $k.Shift; Alt = $k.Alt }) -Force
    try { Save-Config } catch {}
    if (-not (Test-Path -LiteralPath (Get-DiscordLdbDir))) {
        $st.Text = 'O Discord ainda não foi aberto neste PC: o atalho vai junto quando o preset for importado.'; $st.Foreground = '#F5B451'; return
    }
    $was = [bool](Get-Process Discord -ErrorAction SilentlyContinue)
    if ($was) {
        if ((Show-Message ("O Discord está aberto e precisa reiniciar para trocar o atalho.`n`nReiniciar o Discord agora?") ('Atalho de mutar do Discord') ('YesNo') ('Question')) -ne 'Yes') {
            $st.Text = 'O atalho não foi gravado: o Discord precisa reiniciar. Escolha a tecla de novo quando puder.'; $st.Foreground = '#F5B451'; return
        }
        [void](Stop-Discord)
    }
    $cur = Read-DiscordStorage
    $kb = if ($cur.ContainsKey('keybinds')) { $cur['keybinds'] | ConvertFrom-Json } else { [pscustomobject]@{ _state = [pscustomobject]@{}; _version = 5 } }
    Set-DiscordMuteBind $kb (ConvertFrom-Json $bind)
    Write-DiscordStorage @{ keybinds = (ConvertTo-Json $kb -Depth 20 -Compress) }
    Write-Log "Discord: atalho de mutar = $($k.Text)"
    if ($was) { $de = Find-DiscordExe; if ($de) { Start-AsUser $de; Write-Log 'Discord reaberto com o novo atalho.' } }
    $st.Text = "Atalho gravado no Discord (Ativar/desativar microfone): $($k.Text)"; $st.Foreground = '#4F8CFF'
}

if (Test-Path -LiteralPath $discordFile) {
    $sub = 'Suas configurações atuais do Discord: voz e vídeo (detecção de voz, Krisp, cancelamento de eco, volumes), atalhos, transmissão, clipes, acessibilidade e aceleração de hardware desligada. ' +
           'O Discord é fechado e reaberto sozinho (e instalado antes, se faltar). Volumes de cada pessoa, dispositivos e configurações da conta (tema, notificações, privacidade) não mudam.'
    $r = Add-Row $PresetPanel (New-Icon 'Discord.Discord' 40 'D') 'Discord — minhas configurações' $sub `
        (New-Task 'preset-discord' 'Preset do Discord' 9 @{ File = $discordFile }) $false 'Seu perfil atual' 'ok'
    $script:DcKeyBox = New-HotkeyField 'ATALHO PARA MUTAR O MICROFONE' 'discord' 'Clique e aperte a tecla ou combinação (ex.: PageDown, Ctrl+M ou o botão lateral do mouse): ela vai direto para o atalho "Ativar/desativar microfone" do Discord.'
    [void]$r.Stack.Children.Add($script:DcKeyBox)
    $dcStatus = New-Text 'A tecla escolhida já é gravada no Discord e também vai junto quando o preset for importado.' 12 '#858585'; $dcStatus.Margin = '0,8,0,0'
    [void]$r.Stack.Children.Add($dcStatus)
    $script:DcKeyBox.Tag.Status = $dcStatus
    # Atalho atual: o salvo no programa ou o do preset
    $dk = $null
    if ($obCfg -and $obCfg.PSObject.Properties['DiscordKey'] -and $obCfg.DiscordKey) {
        $o = $obCfg.DiscordKey; $dk = @{ Key = $null; Vk = [int]$o.Vk; Mouse = [int]$o.Mouse; Ctrl = [bool]$o.Ctrl; Shift = [bool]$o.Shift; Alt = [bool]$o.Alt; Text = $o.Text }
    } else {
        try {
            $kb = (Get-Content -LiteralPath $discordFile -Raw -Encoding UTF8 | ConvertFrom-Json).Substituir.keybinds._state
            $mb = @($kb.PSObject.Properties | Where-Object { $_.Value.action -eq 'TOGGLE_MUTE' })[0].Value.shortcut
            $names = @{ 162 = 'Ctrl'; 163 = 'Ctrl'; 160 = 'Shift'; 161 = 'Shift'; 164 = 'Alt'; 165 = 'Alt' }
            $txt = @(foreach ($x in $mb) {
                if ([int]$x[0] -eq 1) { "Mouse $($x[1])" }
                elseif ($names.ContainsKey([int]$x[1])) { $names[[int]$x[1]] }
                else { ([Windows.Input.KeyInterop]::KeyFromVirtualKey([int]$x[1])).ToString() -replace '^Next$', 'PageDown' -replace '^Prior$', 'PageUp' -replace '^D(\d)$', '$1' }
            })
            if ($txt.Count) { $dk = @{ Text = ($txt -join ' + ') } }
        } catch {}
    }
    $script:DcKeyBox.Tag.Key = $dk
    Update-HotkeyField $script:DcKeyBox
}
$obCard.Margin = '0,0,0,10'
[void]$PresetPanel.Children.Add($obCard)

[void](Add-Section $PresetPanel 'Windows')
if (Test-Path -LiteralPath $whFile) {
    $whCount = 0
    try {
        $wj = Get-Content -LiteralPath $whFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($s in 'Customize', 'Optimize') { foreach ($f in $wj.$s.Features.PSObject.Properties) { $whCount += @($f.Value.Items).Count } }
    } catch {}
    $sub = "Seu perfil atual do Winhance: $whCount configurações de Personalizar e Otimizar (serviços, privacidade, jogos, energia, notificações...). " +
           'O Winhance é instalado se faltar, o arquivo fica em Documentos\Winhance Presets e o Winhance abre para você importar com um clique.'
    [void](Add-Row $PresetPanel (New-Icon 'memstechtips.Winhance' 40 'W') 'Winhance — meu perfil' $sub `
        (New-Task 'preset-winhance' 'Preset do Winhance' 9 @{ File = $whFile }) $false 'Seu perfil atual' 'ok')
}

if ($powerPlan) {
    $sub = "Meu plano de energia atual (FPSHeaven Performance) com $(@($powerPlan.Configuracoes).Count) configurações: processador sempre em 100%, sem suspensão e sem economia de energia no PCI Express e no USB. " +
           "É criado como `"$($powerPlan.Nome)`" e ativado; os seus outros planos continuam disponíveis em Opções de energia."
    $r = Add-Row $PresetPanel (New-Icon 'preset.power' 40 'E') 'Plano de energia — meu plano' $sub `
        (New-Task 'preset-power' 'Preset do plano de energia' 8 @{ File = $powerFile; Guid = $PowerGuid }) $false 'Seu plano atual' 'ok'
    Add-Details $r (Get-PowerSummary $powerPlan)
}

if (Test-Path -LiteralPath $lassoFile) {
    $ccds = Get-CcdCount $hw.CpuName
    $lassoRows = try { Get-LassoSummary (Get-LassoIniLines $lassoFile $ccds) } catch { @() }
    $ccdText = if ($ccds -le 1) {
        'Seu processador tem 1 CCD: as suas regras de afinidade não são importadas; o cs2.exe só deixa de usar as CPUs 0 e 1.'
    } else {
        "Seu processador tem $ccds CCDs: as suas regras de afinidade de núcleos são importadas como estão."
    }
    $sub = 'Suas regras atuais do Process Lasso: prioridade alta para o CS2, ProBalance, plano de energia e mais. ' + $ccdText + ' ' +
           'O Process Lasso é instalado se faltar; a configuração anterior ganha um backup antes de ser substituída.'
    $r = Add-Row $PresetPanel (New-Icon 'BitSum.ProcessLasso' 40 'P') 'Process Lasso — minhas configurações' $sub `
        (New-Task 'preset-lasso' 'Preset do Process Lasso' 9 @{ File = $lassoFile; Ccds = $ccds; PowerGuid = $PowerGuid; PowerName = $(if ($powerPlan) { $powerPlan.Nome } else { '' }) }) $false 'Seu perfil atual' 'ok'
    Add-Details $r $lassoRows
}

$PresetFolderBtn.Add_Click({ Start-Process explorer.exe -ArgumentList "`"$PresetDir`"" })

# Plugins: cada .zip em plugins\premiere e plugins\aftereffects vira uma linha
Add-Type -AssemblyName System.IO.Compression.FileSystem
$PluginInfo = @{
    'Effects 2'    = 'Um segundo painel de Efeitos: busca efeitos, transições e os seus presets e aplica com dois cliques nos clipes selecionados. Abre em Janela > Extensões.'
    'Quick Search' = 'Busca rápida no estilo Spotlight: aperte Ctrl+Espaço no Premiere, digite e aplique efeitos, transições ou presets. Também cria atalhos de teclado para presets.'
}
$cepDir = Join-Path $env:APPDATA 'Adobe\CEP\extensions'
$aeDirs = @(Get-AeSupportDirs)

function Add-PluginZipRows([string]$Dir, [string]$App, [string]$Icon, [string]$Short, [string]$AppName, [bool]$HasApp) {
    $zips = @(Get-ChildItem -LiteralPath $Dir -Filter *.zip -ErrorAction SilentlyContinue | Sort-Object Name)
    foreach ($z in $zips) {
        $cep = @(); $aex = $false
        try {
            $za = [IO.Compression.ZipFile]::OpenRead($z.FullName)
            $cep = @($za.Entries | ForEach-Object { if ($_.FullName -match '(?:^|/)([^/]+)/CSXS/manifest\.xml$') { $matches[1] } } | Select-Object -Unique)
            $aex = [bool]($za.Entries | Where-Object { $_.Name -like '*.aex' })
            $za.Dispose()
        } catch {}
        $name = $z.BaseName
        $isInst = $false
        if ($cep.Count) { $isInst = -not @($cep | Where-Object { -not (Test-Path -LiteralPath (Join-Path $cepDir $_)) }).Count }
        elseif ($aex)   { $isInst = [bool]($aeDirs | Where-Object { Test-Path -LiteralPath (Join-Path $_ "Plug-ins\$name") }) }
        $sub = if ($PluginInfo.ContainsKey($name)) { $PluginInfo[$name] } else { "Plugin do $AppName." }
        $badge, $kind = if ($isInst) { 'Instalado', 'ok' } elseif (-not $HasApp) { "$AppName não encontrado", 'warn' } else { '', 'info' }
        [void](Add-Row $PluginPanel (New-Icon $Icon 40 $Short) $name $sub (New-Task 'plugin-cep' $name 6 @{ File = $z.FullName; App = $App }) $false $badge $kind)
    }
    $zips.Count
}

$hasPremiere = [bool](Get-ChildItem -Path (Join-Path $env:ProgramFiles 'Adobe') -Filter 'Adobe Premiere Pro*' -Directory -ErrorAction SilentlyContinue)
$hasAe = [bool]$aeDirs.Count

[void](Add-Section $PluginPanel 'Premiere Pro e After Effects')
$plugApps = @(foreach ($k in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*') {
    Get-ItemProperty $k -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -in 'Threshold App', 'PrimeMod' } })
$thr = @($plugApps | Where-Object { $_.DisplayName -eq 'Threshold App' })[0]
$badge, $kind = if ($thr) { "Instalado $($thr.DisplayVersion)", 'ok' } elseif (-not ($hasPremiere -or $hasAe)) { 'Premiere/After Effects não encontrado', 'warn' } else { 'Grátis', 'info' }
[void](Add-Row $PluginPanel (New-Icon 'plugin.threshold' 40 'T') 'Threshold App (Threshold Editor)' `
    'Gerenciador da Threshold Editor: com a sua conta, instala e atualiza as extensões (KPrime, PrimeLevel, PrimeNotes, PrimeSearch...) e os efeitos e transições da pasta Threshold. Baixa sempre a versão mais recente do site oficial.' `
    (New-Task 'plugin-setup' 'Threshold App' 6 @{ Page = 'https://www.threshold-editor.com/pt'; Pattern = '/downloads/threshold-app-[\d.]+-x64-setup\.exe'
        Url = 'https://www.threshold-editor.com/downloads/threshold-app-0.1.5-x64-setup.exe'; Product = 'Threshold App'; Process = 'threshold-app'
        Notice = 'Threshold App: abra o app, entre na sua conta e escolha as extensões e efeitos para instalar.' }) $false $badge $kind)

[void](Add-Section $PluginPanel 'Adobe Premiere Pro')
$pmod = @($plugApps | Where-Object { $_.DisplayName -eq 'PrimeMod' })[0]
$badge, $kind = if ($pmod) { "Instalado $($pmod.DisplayVersion)", 'ok' } elseif (-not $hasPremiere) { 'Premiere Pro não encontrado', 'warn' } else { 'Grátis', 'info' }
[void](Add-Row $PluginPanel (New-Icon 'plugin.primemod' 40 'PM') 'PrimeMod (Threshold Editor)' `
    'Mods para o Premiere em um painel só, cada um com o seu interruptor: curvas, texto animado, puppet, expressões, temas, minimapa e outros. Premiere 2020 ou mais novo. É um protótipo, sem assinatura digital: trabalhe em uma cópia do projeto.' `
    (New-Task 'plugin-setup' 'PrimeMod' 6 @{ Repo = 'CakeDev4k/primemod'; AssetPattern = '^PrimeMod_[\d.]+_x64-setup\.exe$'; Product = 'PrimeMod'; Process = 'primemod'
        Notice = 'PrimeMod: com o Premiere fechado, abra o app PrimeMod e escolha os mods. Depois, no Premiere, ligue cada um em Janela > Extensões > PrimeMod.' }) $false $badge $kind)
if (-not (Add-PluginZipRows $PluginDir 'pr' 'adobe-premiere' 'Pr' 'Premiere Pro' $hasPremiere)) {
    [void](Add-Row $PluginPanel (New-Icon 'adobe-premiere' 40 'Pr') 'Nenhum plugin na pasta' 'Coloque os .zip dos plugins na pasta plugins\premiere do programa (botão Abrir pasta) e abra o programa de novo.' $null $false)
}

[void](Add-Section $PluginPanel 'Adobe After Effects')
$fxInst = [bool]($aeDirs | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'Plug-ins\VideoCopilot\FXConsole.aex') })
$badge, $kind = if ($fxInst) { 'Instalado', 'ok' } elseif (-not $hasAe) { 'After Effects não encontrado', 'warn' } else { 'Grátis', 'info' }
[void](Add-Row $PluginPanel (New-Icon 'plugin.fxconsole' 40 'FX') 'FX Console (Video Copilot)' `
    'Busca rápida de efeitos e presets no After Effects: aperte Ctrl+Espaço, digite e aplique. Baixado do site oficial da Video Copilot; o instalador abre para você escolher as versões do After Effects.' `
    (New-Task 'plugin-vc' 'FX Console' 6 @{ Url = 'https://www.videocopilot.net/dl/saxT2sTajE/'; Folder = 'FXConsole'; Signer = 'Video Copilot' }) $false $badge $kind)
[void](Add-PluginZipRows $AePluginDir 'ae' 'adobe-aftereffects' 'Ae' 'After Effects' $hasAe)

# ---------------------------------------------------------------- Backup do Premiere / After Effects
$ConfigFile = Join-Path $env:LOCALAPPDATA 'HaycanOptimizer\config.json'
$script:Config = try { Get-Content -LiteralPath $ConfigFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $null }
function Save-Config {
    New-Item -ItemType Directory -Force -Path (Split-Path $ConfigFile) | Out-Null
    [IO.File]::WriteAllText($ConfigFile, ($script:Config | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
}
if (-not $script:Config) { $script:Config = [pscustomobject]@{} }
if (-not $script:Config.PSObject.Properties['BackupDir']) {
    # Padrão: uma pasta que já tenha PR_Backup/AE_Backup (ex.: E:\BACKUPS); depois, a "Backup Adobe" que as versões antigas
    # criavam ao lado do programa; senão, Documentos
    $guess = @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.Root 'BACKUPS' } |
               Where-Object { (Test-Path -LiteralPath (Join-Path $_ 'PR_Backup')) -or (Test-Path -LiteralPath (Join-Path $_ 'AE_Backup')) })[0]
    if (-not $guess) {
        $guess = @(@($(if ($HaycanExe) { Split-Path $HaycanExe }), $Root) | Where-Object { $_ } | ForEach-Object { Join-Path $_ 'Backup Adobe' } |
                   Where-Object { Test-Path -LiteralPath $_ })[0]
    }
    $script:Config | Add-Member -NotePropertyName BackupDir -NotePropertyValue $(if ($guess) { $guess } else { Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Backup Adobe' })
}
$script:BkCards = @{}

function Update-BackupStatus {
    $BkFolderText.Text = $script:Config.BackupDir
    foreach ($app in $script:BkCards.Keys) {
        $c = $script:BkCards[$app]
        $root = Join-Path $script:Config.BackupDir $(switch ($app) { 'pr' { 'PR_Backup' } 'ae' { 'AE_Backup' } default { 'CS2_Backup' } })
        if (Test-Path -LiteralPath $root) {
            $marker = Join-Path $root $(switch ($app) { 'cs2' { 'autoexec.cfg' } default { 'haycan-backup.txt' } })
            $quando = if (Test-Path -LiteralPath $marker) { (Get-Item -LiteralPath $marker).LastWriteTime } else { (Get-Item -LiteralPath $root).LastWriteTime }
            $c.Status.Text = "Backup encontrado · de $($quando.ToString('dd/MM/yyyy HH:mm'))"
            $c.Status.Foreground = '#4F8CFF'
            $c.Restore.IsEnabled = $true
        } else {
            $c.Status.Text = 'Nenhum backup nesta pasta ainda'
            $c.Status.Foreground = '#858585'
            $c.Restore.IsEnabled = $false
        }
    }
}

function Start-AdobeBackup([string]$App, [bool]$Restore) {
    $nome = if ($App -eq 'pr') { 'Premiere Pro' } else { 'After Effects' }
    $dir = $script:Config.BackupDir
    $root = Join-Path $dir $(if ($App -eq 'pr') { 'PR_Backup' } else { 'AE_Backup' })
    if ($Restore) {
        $q = "Restaurar o backup do $nome?`n`nDe: $root`n`nAs configurações atuais do $nome serão substituídas pelas do backup. Feche o $nome$(if ($App -eq 'pr') { ' e o Media Encoder' }) antes."
    } else {
        $q = "Fazer backup do $nome?`n`nPara: $root"
        if ($dir -match '^[Cc]:') { $q += "`n`nAtenção: a pasta está no disco C:. Copie o backup para um pendrive, HD externo ou nuvem antes de formatar." }
    }
    if ((Show-Message ($q) ('Backup') ('YesNo') ('Question')) -ne 'Yes') { return }
    $kind = if ($Restore) { 'adobe-restore' } else { 'adobe-backup' }
    $label = if ($Restore) { "Restaurar backup do $nome" } else { "Backup do $nome" }
    Write-Log "Iniciando: $label..."
    Show-Page 'NavLog'
    Start-Work 'install' @(New-Task $kind $label 5 @{ App = $App; Dir = $dir }) $true $(if ($Restore) { "Backup do $nome restaurado!" } else { "Backup do $nome salvo em:`n$root" })
}

function Add-BackupCard([string]$App, [string]$Title, [string]$Icon, [string]$Short, [string]$Desc) {
    $card = New-Object Windows.Controls.Border
    $card.Style = $win.FindResource('Card'); $card.Margin = '0,0,0,12'
    $g = New-Object Windows.Controls.Grid
    foreach ($w in 'Auto', '*', 'Auto') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = $w; $g.ColumnDefinitions.Add($cd) }
    $ic = New-Icon $Icon 40 $Short; $ic.VerticalAlignment = 'Top'; $ic.Margin = '0,2,16,0'
    [void]$g.Children.Add($ic)
    $sp = New-Object Windows.Controls.StackPanel
    [Windows.Controls.Grid]::SetColumn($sp, 1)
    [void]$sp.Children.Add((New-Text $Title 14 '#F5F5F5' 'SemiBold'))
    $d = New-Text $Desc 12 '#929292'; $d.Margin = '0,4,16,0'; [void]$sp.Children.Add($d)
    $st = New-Text '' 12 '#858585'; $st.Margin = '0,8,0,0'; [void]$sp.Children.Add($st)
    [void]$g.Children.Add($sp)
    $bp = New-Object Windows.Controls.StackPanel
    $bp.Orientation = 'Horizontal'; $bp.VerticalAlignment = 'Center'
    [Windows.Controls.Grid]::SetColumn($bp, 2)
    $rb = New-Object Windows.Controls.Button; $rb.Style = $win.FindResource('Btn'); $rb.Content = 'Restaurar'; $rb.Margin = '0,0,8,0'
    $eb = New-Object Windows.Controls.Button; $eb.Style = $win.FindResource('Primary'); $eb.Content = 'Fazer backup'
    $rb.Tag = $App; $eb.Tag = $App
    $rb.Add_Click({ param($s) switch ($s.Tag) { 'cs2' { Start-Cs2Backup $true } default { Start-AdobeBackup $s.Tag $true } } })
    $eb.Add_Click({ param($s) switch ($s.Tag) { 'cs2' { Start-Cs2Backup $false } default { Start-AdobeBackup $s.Tag $false } } })
    [void]$bp.Children.Add($rb); [void]$bp.Children.Add($eb)
    [void]$g.Children.Add($bp)
    $card.Child = $g
    [void]$BkPanel.Children.Add($card)
    $script:BkCards[$App] = @{ Status = $st; Restore = $rb }
}

Add-BackupCard 'pr' 'Adobe Premiere Pro' 'adobe-premiere' 'Pr' 'Preferências, workspaces, atalhos de teclado, presets de efeitos, MOGRTs, Essential Graphics, LUTs, presets de exportação do Media Encoder, extensões (painéis) e plug-ins.'
Add-BackupCard 'ae' 'Adobe After Effects' 'adobe-aftereffects' 'Ae' 'Preferências, workspaces, atalhos de teclado, presets do usuário, scripts, plug-ins da pasta do programa e plug-ins compartilhados.'
# Counter-Strike 2: backup do autoexec.cfg (cópia direta, é um arquivo pequeno)
function Find-Cs2CfgDir {
    $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if (-not $steam) { return $null }
    $libs = @($steam)
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    if (Test-Path -LiteralPath $vdf) {
        $libs += @(Select-String -LiteralPath $vdf -Pattern '"path"\s+"([^"]+)"' | ForEach-Object { $_.Matches[0].Groups[1].Value -replace '\\\\', '\' })
    }
    foreach ($l in ($libs | Select-Object -Unique)) {
        $c = Join-Path $l 'steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg'
        if (Test-Path -LiteralPath $c) { return (Resolve-Path -LiteralPath $c).Path }
    }
    $null
}

function Start-Cs2Backup([bool]$Restore) {
    $cfg = Find-Cs2CfgDir
    $bk = Join-Path $script:Config.BackupDir 'CS2_Backup'
    $bkFile = Join-Path $bk 'autoexec.cfg'
    try {
        if (-not $Restore) {
            $src = if ($cfg) { Join-Path $cfg 'autoexec.cfg' } else { $null }
            if (-not $src -or -not (Test-Path -LiteralPath $src)) { throw 'Não achei o autoexec.cfg do CS2 neste PC.' }
            New-Item -ItemType Directory -Force -Path $bk | Out-Null
            Copy-Item -LiteralPath $src -Destination $bkFile -Force
            Write-Log "Backup do autoexec do CS2 salvo em $bkFile"
            [void](Show-Message ("Backup do autoexec salvo em:`n$bkFile") ('Backup do CS2') ('OK') ('Information'))
        } else {
            if (-not (Test-Path -LiteralPath $bkFile)) { throw "Não achei o autoexec.cfg no backup ($bk)." }
            if (-not $cfg) { throw 'Não achei o CS2 instalado neste PC. Instale pela Steam e abra o jogo uma vez antes de restaurar.' }
            $dest = Join-Path $cfg 'autoexec.cfg'
            $q = "Restaurar o autoexec do CS2?`n`nDe: $bkFile`nPara: $dest"
            if (Test-Path -LiteralPath $dest) { $q += "`n`nO autoexec atual ganha uma cópia .bak antes." }
            if ((Show-Message ($q) ('Backup do CS2') ('YesNo') ('Question')) -ne 'Yes') { return }
            if (Test-Path -LiteralPath $dest) {
                $bak = "$dest.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
                Copy-Item -LiteralPath $dest -Destination $bak
                Write-Log "autoexec atual guardado em $bak"
            }
            Copy-Item -LiteralPath $bkFile -Destination $dest -Force
            Write-Log "autoexec do CS2 restaurado em $dest"
            [void](Show-Message ("autoexec restaurado em:`n$dest") ('Backup do CS2') ('OK') ('Information'))
        }
    } catch {
        [void](Show-Message ($_.Exception.Message) ('Backup do CS2') ('OK') ('Warning'))
    }
    Update-BackupStatus
}
Add-BackupCard 'cs2' 'Counter-Strike 2: autoexec' 'game.cs2' 'CS' 'O seu autoexec.cfg (binds, sensibilidade e comandos). Restaurar coloca ele de volta na pasta cfg do CS2; o autoexec que já estiver lá ganha uma cópia .bak antes.'
$bkNote = New-Text 'A restauração só coloca plug-ins na mesma versão do programa que estava no backup (como os seus .bat) e não troca arquivos mais novos do PC por versões antigas. Instale o Premiere/After Effects antes de restaurar. Plugins pagos podem precisar ser reativados.' 12 '#717171'
$bkNote.Margin = '2,4,0,0'
[void]$BkPanel.Children.Add($bkNote)
Update-BackupStatus

$BkBatBtn.Add_Click({
    $src = Join-Path $Root 'scripts'
    $bats = @(Get-ChildItem -LiteralPath $src -Filter *.bat -ErrorAction SilentlyContinue)
    if (-not $bats.Count) { [void](Show-Message ("Não achei os .bat na pasta $src.") ('Backup') ('OK') ('Warning')); return }
    $d = $script:Config.BackupDir
    $existem = @($bats | Where-Object { Test-Path -LiteralPath (Join-Path $d $_.Name) } | ForEach-Object { $_.Name })
    $q = "Criar estes arquivos em $d ?`n`n" + (($bats | ForEach-Object { "  •  $($_.Name)" }) -join "`n") +
         "`n`nCom eles dá para fazer e restaurar o backup sem este programa: o backup fica nas pastas PR_Backup e AE_Backup ao lado deles."
    if ($existem.Count) { $q += "`n`nJá existem e serão substituídos: $($existem -join ', ')" }
    if ((Show-Message ($q) ('Criar .bat') ('YesNo') ('Question')) -ne 'Yes') { return }
    try {
        New-Item -ItemType Directory -Force -Path $d | Out-Null
        foreach ($b in $bats) { Copy-Item -LiteralPath $b.FullName -Destination (Join-Path $d $b.Name) -Force }
        Write-Log "Arquivos .bat de backup criados em $d"
        Start-Process explorer.exe -ArgumentList "`"$d`""
    } catch {
        [void](Show-Message ("Não consegui criar os arquivos: $($_.Exception.Message)") ('Backup') ('OK') ('Error'))
    }
})

$BkOpenBtn.Add_Click({
    $d = $script:Config.BackupDir
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
    Start-Process explorer.exe -ArgumentList "`"$d`""
})
$BkPickBtn.Add_Click({
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Escolha a pasta do backup (a que tem ou vai ter as pastas PR_Backup e AE_Backup)'
    $dlg.ShowNewFolderButton = $true
    if (Test-Path -LiteralPath $script:Config.BackupDir) { $dlg.SelectedPath = $script:Config.BackupDir }
    if ($dlg.ShowDialog() -eq 'OK') {
        $script:Config.BackupDir = $dlg.SelectedPath
        try { Save-Config } catch {}
        Update-BackupStatus
    }
})

$PluginFolderBtn.Add_Click({
    foreach ($d in $PluginDir, $AePluginDir) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
    Start-Process explorer.exe -ArgumentList "`"$PluginRoot`""
})

# ---------------------------------------------------------------- navegação, janela e eventos
# ---------------------------------------------------------------- limpeza do sistema
$script:CleanChecks = New-Object System.Collections.ArrayList
$script:CleanRows = @{}
$script:CleanScanned = $false
$CleanItems = @(
    @{ Kind = 'clean-temp'; Title = 'Limpar arquivos temporários'; Glyph = [char]0xE8B7; Color = '#FFFFFF'; On = $true
       Sub = 'Pastas Temp do usuário e do Windows: sobras de instaladores, atualizações e programas. Arquivos da última hora e os que estão em uso ficam.' }
    @{ Kind = 'clean-prefetch'; Title = 'Limpar arquivos Prefetch'; Glyph = [char]0xE945; Color = '#FFFFFF'; On = $true
       Sub = 'Pasta Prefetch do Windows, que guarda rastros dos programas abertos. O Windows recria aos poucos: o primeiro início de cada programa pode ficar um pouco mais lento.' }
    @{ Kind = 'clean-recycle'; Title = 'Esvaziar Lixeira'; Glyph = [char]0xE74D; Color = '#FFFFFF'; On = $false
       Sub = 'Apaga de vez os arquivos da Lixeira em todos os discos. Não dá para recuperar depois.' }
    @{ Kind = 'clean-wucache'; Title = 'Limpar cache do Windows Update'; Glyph = [char]0xE895; Color = '#FFFFFF'; On = $true
       Sub = 'Atualizações já baixadas e instaladas (SoftwareDistribution\Download). O serviço do Windows Update para durante a limpeza e volta em seguida.' }
    @{ Kind = 'clean-thumbs'; Title = 'Limpar cache de miniaturas'; Glyph = [char]0xE91B; Color = '#FFFFFF'; On = $true
       Sub = 'Miniaturas de fotos e vídeos guardadas pelo Explorer. A área de trabalho e a barra de tarefas piscam por um instante, e as janelas do Explorer abertas são fechadas.' }
)
[void](Add-Section $CleanPanel 'Windows')
foreach ($ci in $CleanItems) {
    $r = Add-Row $CleanPanel (New-Glyph ([string]$ci.Glyph) 40 $ci.Color) $ci.Title $ci.Sub (New-Task $ci.Kind $ci.Title 5) $ci.On 'Analisando…' 'info' $script:CleanChecks
    $badge = $r.Stack.Children[0].Children[1]
    $script:CleanRows[$ci.Kind] = @{ Badge = $badge; Check = $r.Check }
    $r.Check.Add_Checked({ Update-CleanTotal }); $r.Check.Add_Unchecked({ Update-CleanTotal })
}
# Limpar Shaders: no topo da aba, acima do título "Limpeza do sistema"
$shH = New-Object Windows.Controls.TextBlock; $shH.Style = $win.FindResource('H1'); $shH.Text = 'Limpar Shaders do CS2'
$shSub = New-Object Windows.Controls.TextBlock; $shSub.Style = $win.FindResource('Sub')
$shSub.Text = 'Depois de atualizações do CS2 ou do driver de vídeo, os shaders antigos que ficam guardados podem não combinar mais com o jogo e causar travadinhas (stutter), quedas de FPS e frametime instável. Limpar faz o jogo recriar todos os shaders do zero, certinhos para a versão atual.'
$shCard.Margin = '0,0,0,26'
$CleanPanel.Parent.Children.Insert(0, $shCard)
$CleanPanel.Parent.Children.Insert(0, $shSub)
$CleanPanel.Parent.Children.Insert(0, $shH)
function Set-CleanBadge($Badge, [string]$Text, [string]$Kind) {
    $c = $BadgeColors[$Kind]; $Badge.Background = $c[0]; $Badge.Child.Foreground = $c[1]; $Badge.Child.Text = $Text
}
function Update-CleanTotal {
    $sizes = $sync.CleanSizes
    if (-not $script:CleanScanned -or -not $sizes) { return }
    $sum = 0L; $n = 0
    foreach ($k in $script:CleanRows.Keys) { if ($script:CleanRows[$k].Check.IsChecked -and $sizes[$k] -gt 0) { $sum += $sizes[$k] }; if ($script:CleanRows[$k].Check.IsChecked) { $n++ } }
    $all = 0L; foreach ($v in $sizes.Values) { if ($v -gt 0) { $all += $v } }
    $CleanTotal.Text = "$(Format-Bytes $sum) para liberar"
    $CleanSub.Text = "$n de $($script:CleanRows.Count) opções selecionadas · $(Format-Bytes $all) encontrados no total"
}
function Update-CleanSizes {
    $script:CleanScanned = $true
    $sizes = $sync.CleanSizes
    foreach ($k in $script:CleanRows.Keys) {
        $v = if ($sizes) { $sizes[$k] } else { -1 }
        if ($v -lt 0) { Set-CleanBadge $script:CleanRows[$k].Badge 'Não foi possível analisar' 'warn' }
        elseif ($v -ge 1MB) { Set-CleanBadge $script:CleanRows[$k].Badge (Format-Bytes $v) 'new' }
        else { Set-CleanBadge $script:CleanRows[$k].Badge 'Já está limpo' 'ok' }
    }
    Update-CleanTotal
}
function Start-CleanScan {
    if ($script:Job) { return }
    $CleanTotal.Text = 'Analisando...'; $CleanSub.Text = 'Calculando o espaço de cada opção.'
    foreach ($k in $script:CleanRows.Keys) { Set-CleanBadge $script:CleanRows[$k].Badge 'Analisando…' 'info' }
    $sync.CleanSizes = $null
    Start-Work 'clean-scan' @($CleanItems | ForEach-Object { New-Task $_.Kind $_.Title 5 }) $true
}
function Complete-Clean {
    $msg = if ($sync.Fails) { "Limpeza concluída com $($sync.Fails) erro(s). Veja os detalhes no Registro." } else { "Limpeza concluída!`n`n$(Format-Bytes ([long]$sync.Freed)) liberados." }
    [void](Show-Message ($msg) ('Limpeza do sistema') ('OK') ('Information'))
    Start-CleanScan
}
$CleanScanBtn.Add_Click({ Start-CleanScan })
$CleanBtn.Add_Click({
    if ($script:Job) { return }
    $tasks = @(foreach ($c in $script:CleanChecks) { if ($c.IsChecked) { $c.Tag } })
    if (-not $tasks.Count) { [void](Show-Message ('Selecione pelo menos uma opção de limpeza.') ('Limpeza do sistema')); return }
    $lista = ($tasks | ForEach-Object { "  •  $($_.Name)" }) -join "`n"
    $extra = if ($tasks.Kind -contains 'clean-recycle') { "`n`nOs arquivos da Lixeira não poderão ser recuperados." } else { '' }
    if ((Show-Message ("Serão limpos:`n`n$lista$extra`n`nContinuar?") ('Limpeza do sistema') ('YesNo') ('Question')) -ne 'Yes') { return }
    $sync.Freed = 0L
    Write-Log "Limpeza do sistema: $($tasks.Count) opção(ões)..."
    Start-Work 'clean' $tasks $true 'Limpeza concluída!'
})
# Analisa na primeira vez que a aba é aberta
$NavClean.Add_Checked({ if (-not $script:CleanScanned -and -not $script:Job) { Start-CleanScan } })

# ---------------------------------------------------------------- aba Debloat (ajustes do Windows, aplicados pelo próprio programa)
$script:DbChecks = New-Object Collections.ArrayList
$DebloatFile = Join-Path $PresetDir 'debloat.json'
$DbGlyphs = @{
    'Privacidade' = 0xE72E; 'Copilot e IA' = 0xE99A; 'Jogos e desempenho' = 0xE7FC; 'Energia' = 0xE945; 'Serviços' = 0xE912
    'Notificações e sons' = 0xEA8F; 'Segurança' = 0xEA18; 'Atualizações' = 0xE895; 'Aparência' = 0xE771; 'Explorador de Arquivos' = 0xEC50; 'Rede e região' = 0xE774
}
function Update-DebloatTotal {
    $sel = @($script:DbChecks | Where-Object { $_.IsChecked })
    $n = 0; foreach ($c in $sel) { $n += $c.Tag.Ajustes }
    $DbTotal.Text = if ($sel.Count -eq 1) { '1 opção selecionada' } else { "$($sel.Count) opções selecionadas" }
    $DbSub.Text = if ($sel.Count) { "$n ajustes do Windows · de $($script:DbChecks.Count) opções" } else { "Escolha abaixo ou use o Recomendado, que aplica o meu preset." }
}
try {
    $dbItems = @((Get-Content -LiteralPath $DebloatFile -Raw -Encoding UTF8 | ConvertFrom-Json).Itens)
    $dbCat = ''
    foreach ($it in $dbItems) {
        if ($it.Cat -ne $dbCat) { $dbCat = $it.Cat; [void](Add-Section $DbPanel $dbCat) }
        $task = New-Task 'debloat' $it.Titulo 5 @{ Id = $it.Id; Ops = @($it.Ops); Aviso = $it.Aviso; Reinicia = [bool]$it.Reinicia; Ajustes = [int]$it.Ajustes }
        $r = Add-Row $DbPanel (New-Glyph ([string][char]$DbGlyphs[$it.Cat]) 40 '#FFFFFF') $it.Titulo $it.Sub $task $false '' 'info' $script:DbChecks
        if ($it.Aviso) { $w = New-Text $it.Aviso 12 '#F5B451'; $w.Margin = '0,3,0,0'; [void]$r.Stack.Children.Add($w) }
        $r.Check.Add_Checked({ Update-DebloatTotal }); $r.Check.Add_Unchecked({ Update-DebloatTotal })
    }
    Update-DebloatTotal
} catch {
    Write-Log "ERRO ao ler o debloat.json: $($_.Exception.Message)"
    $DbTotal.Text = 'Não foi possível carregar as opções'; $DbSub.Text = 'O arquivo presets\debloat.json está faltando ou com erro.'
    $DbRecBtn.IsEnabled = $false; $DbApplyBtn.IsEnabled = $false
}
function Start-Debloat([string]$Title) {
    if ($script:Job) { return }
    $tasks = @(foreach ($c in $script:DbChecks) { if ($c.IsChecked) { $c.Tag } })
    if (-not $tasks.Count) { [void](Show-Message ('Selecione pelo menos uma opção ou use o Recomendado.') ('Debloat')); return }
    $n = 0; foreach ($t in $tasks) { $n += $t.Ajustes }
    $msg = "$(if ($tasks.Count -eq 1) { '1 opção será aplicada' } else { "$($tasks.Count) opções serão aplicadas" }) ($n ajustes do Windows)."
    # Os avisos mais sérios aparecem inteiros; os outros estão em amarelo na própria lista
    $serio = @($tasks | Where-Object { $_.Id -in 'uac', 'sac', 'rede', 'onedrive', 'biometria', 'svcimpressao', 'svcloja', 'svcdiscos', 'svchorario', 'edgeupd' } | ForEach-Object { "  •  $($_.Name): $($_.Aviso)" })
    if ($serio.Count) { $msg += "`n`nAtenção:`n$($serio -join "`n")" }
    $msg += "`n`nA barra de tarefas pisca e as janelas do Explorador abertas são fechadas."
    $msg += ' Um ponto de restauração é sempre criado antes.'
    if ((Show-Message ("$msg`n`nContinuar?") ($Title) ('YesNo') ($(if ($serio.Count) { 'Warning' } else { 'Question' }))) -ne 'Yes') { return }
    Write-Log "$($Title): $($tasks.Count) opção(ões)..."
    $sync.DbRefused = 0
    Show-Page 'NavLog'
    Start-Work 'debloat' (@($tasks) + (New-Task 'debloat-fim' 'Atualizar a área de trabalho' 9)) $false 'Debloat aplicado!'
}
function Complete-Debloat {
    foreach ($c in $script:DbChecks) {
        if (-not @($sync.Done | Where-Object { $_.Kind -eq 'debloat' -and $_.Id -eq $c.Tag.Id }).Count) { continue }
        $c.IsChecked = $false
        $head = $script:CheckUi[$c].Head
        while ($head.Children.Count -gt 1) { $head.Children.RemoveAt(1) }
        [void]$head.Children.Add((New-Badge 'Aplicado' 'ok'))
    }
    if ($sync.DbRefused) { [void]$sync.Notices.Add("O Windows recusou $($sync.DbRefused) ajuste(s). A lista está no Registro.") }
}
$DbRecBtn.Add_Click({
    if ($script:Job) { return }
    foreach ($c in $script:DbChecks) { $c.IsChecked = $true }
    Start-Debloat 'Debloat recomendado'
})
$DbApplyBtn.Add_Click({ Start-Debloat 'Debloat' })
$DbNoneBtn.Add_Click({ foreach ($c in $script:DbChecks) { $c.IsChecked = $false } })

# ---------------------------------------------------------------- aba Eventos (Visualizador de Eventos)
if (-not ('HaycanOptimizer.EvRow' -as [type])) {
    Add-Type -TypeDefinition @'
namespace HaycanOptimizer {
    public class EvRow {
        public string Glyph { get; set; }
        public string GlyphFg { get; set; }
        public string GlyphBg { get; set; }
        public string Title { get; set; }
        public string Meta { get; set; }
        public string When { get; set; }
        public string SevText { get; set; }
        public string SevFg { get; set; }
        public string SevBg { get; set; }
        public string SevVis { get; set; }
        public string CountText { get; set; }
        public string CountVis { get; set; }
        public object Data { get; set; }
    }
}
'@
}

# Lido em outro runspace para a janela não travar; sempre 30 dias, os filtros de período são aplicados aqui
$EvLoadScript = {
    param([int]$Days)
    $evs = Get-WinEvent -FilterHashtable @{ LogName = 'System', 'Application'; Level = 1, 2; StartTime = (Get-Date).AddDays(-$Days) } -MaxEvents 3000 -ErrorAction SilentlyContinue
    foreach ($e in $evs) {
        $m = ''; try { $m = [string]$e.Message } catch {}
        $a = @(foreach ($p in $e.Properties) { if ($p.Value -is [byte[]]) { '' } else { [string]$p.Value } })
        [pscustomobject]@{ Time = $e.TimeCreated; Level = [int]$e.Level; Log = [string]$e.LogName; Prov = [string]$e.ProviderName; Id = [int]$e.Id; Msg = $m; Args = $a }
    }
}

$SevStyle = @{
    alta  = @('Atenção', '#3A1A1E', '#F87171')
    media = @('Verificar', '#3A2A10', '#F5B451')
    baixa = @('Geralmente inofensivo', '#14233F', '#4F8CFF')
}
$SevRank = @{ alta = 0; media = 1; '' = 2; baixa = 3 }

# Telas azuis: código -> nome, causa, o que fazer
$BugChecks = @{
    'A'        = @('IRQL_NOT_LESS_OR_EQUAL', 'um driver acessou uma área de memória que não podia, ou a RAM está instável.', 'Atualize drivers (vídeo, chipset, rede) e desligue o XMP/EXPO da RAM para testar.')
    '19'       = @('BAD_POOL_HEADER', 'a memória usada pelos drivers foi corrompida: driver com defeito (antivírus, VPN, RGB) ou RAM instável.', 'Atualize ou remova drivers de programas instalados recentemente e teste a RAM sem XMP/EXPO.')
    '1A'       = @('MEMORY_MANAGEMENT', 'erro no gerenciamento da memória RAM, quase sempre RAM com defeito ou instável (perfil XMP/EXPO, overclock de memória, pente mal encaixado).', 'Desligue o XMP/EXPO na BIOS, rode o Diagnóstico de Memória do Windows ou o MemTest86 e teste um pente por vez.')
    '1E'       = @('KMODE_EXCEPTION_NOT_HANDLED', 'um driver gerou um erro que o Windows não conseguiu tratar.', 'Atualize os drivers, principalmente os instalados ou atualizados pouco antes de o problema começar.')
    '24'       = @('NTFS_FILE_SYSTEM', 'erro no sistema de arquivos do disco: disco com problema ou arquivos do sistema corrompidos.', 'Rode chkdsk C: /f e confira a saúde do disco no CrystalDiskInfo.')
    '3B'       = @('SYSTEM_SERVICE_EXCEPTION', 'um driver falhou ao atender um pedido do sistema. Os culpados comuns são o driver de vídeo, o antivírus e o anticheat.', 'Reinstale o driver de vídeo (aba Drivers) e atualize o anticheat e o antivírus.')
    '50'       = @('PAGE_FAULT_IN_NONPAGED_AREA', 'o sistema buscou na memória dados que não existiam: RAM instável, driver com defeito ou antivírus.', 'Teste a RAM sem XMP/EXPO e atualize os drivers.')
    '7A'       = @('KERNEL_DATA_INPAGE_ERROR', 'o Windows não conseguiu ler do disco um dado que precisava: SSD/HD com problema, cabo SATA ou RAM.', 'Confira a saúde do disco no CrystalDiskInfo, troque o cabo/porta SATA e teste a RAM.')
    '7E'       = @('SYSTEM_THREAD_EXCEPTION_NOT_HANDLED', 'um driver gerou um erro dentro de uma tarefa do sistema.', 'Atualize os drivers, começando pelo de vídeo.')
    '1000007E' = @('SYSTEM_THREAD_EXCEPTION_NOT_HANDLED', 'um driver gerou um erro dentro de uma tarefa do sistema.', 'Atualize os drivers, começando pelo de vídeo.')
    '7F'       = @('UNEXPECTED_KERNEL_MODE_TRAP', 'falha do processador ao executar o Windows, ligada a hardware instável (overclock, voltagem ou temperatura).', 'Tire overclocks e undervolts (CPU e RAM) e confira as temperaturas.')
    '9F'       = @('DRIVER_POWER_STATE_FAILURE', 'um driver não respondeu ao suspender, hibernar ou acordar o PC.', 'Atualize o driver de vídeo, de rede e o chipset; se persistir, desative a suspensão híbrida.')
    'A0'       = @('INTERNAL_POWER_ERROR', 'erro no gerenciamento de energia (suspender ou hibernar).', 'Atualize a BIOS e o chipset e desative a hibernação para testar (powercfg /h off).')
    'C2'       = @('BAD_POOL_CALLER', 'um driver usou a memória do sistema de forma errada.', 'Atualize ou remova drivers de programas instalados recentemente.')
    'D1'       = @('DRIVER_IRQL_NOT_LESS_OR_EQUAL', 'um driver acessou memória de forma inválida. Os culpados comuns são os drivers de rede/Wi-Fi, áudio e vídeo.', 'Atualize os drivers de rede e de vídeo (aba Drivers).')
    'EF'       = @('CRITICAL_PROCESS_DIED', 'um processo essencial do Windows fechou: arquivos do sistema corrompidos ou disco com problema.', 'Rode sfc /scannow e DISM /Online /Cleanup-Image /RestoreHealth e confira o disco.')
    '101'      = @('CLOCK_WATCHDOG_TIMEOUT', 'um núcleo do processador parou de responder: overclock/undervolt instável (como o Curve Optimizer) ou voltagem insuficiente.', 'Volte a CPU para as configurações padrão da BIOS e teste de novo.')
    '10E'      = @('VIDEO_MEMORY_MANAGEMENT_INTERNAL', 'erro na memória da placa de vídeo ou no driver dela.', 'Reinstale o driver de vídeo e tire o overclock de memória da GPU.')
    '116'      = @('VIDEO_TDR_FAILURE', 'a placa de vídeo travou e o Windows não conseguiu recuperá-la: driver, overclock/undervolt da GPU, temperatura ou fonte.', 'Reinstale o driver de vídeo, tire o overclock da GPU, confira temperaturas e os cabos de energia da placa.')
    '117'      = @('VIDEO_TDR_TIMEOUT_DETECTED', 'a placa de vídeo parou de responder por alguns segundos.', 'Reinstale o driver de vídeo e tire o overclock da GPU.')
    '119'      = @('VIDEO_SCHEDULER_INTERNAL_ERROR', 'erro no agendador da placa de vídeo, quase sempre o driver de vídeo.', 'Reinstale o driver de vídeo (instalação limpa).')
    '124'      = @('WHEA_UNCORRECTABLE_ERROR', 'erro de hardware que não pôde ser corrigido: overclock/undervolt (CPU, RAM/XMP/EXPO), voltagem insuficiente, temperatura ou peça com defeito.', 'Volte CPU e RAM para o padrão da BIOS (sem XMP/EXPO e sem undervolt) e confira as temperaturas.')
    '133'      = @('DPC_WATCHDOG_VIOLATION', 'um driver demorou demais para responder. Comum com o driver ou o firmware do SSD e com drivers antigos.', 'Atualize o firmware do SSD, o chipset e o driver de armazenamento.')
    '139'      = @('KERNEL_SECURITY_CHECK_FAILURE', 'o Windows detectou dados corrompidos dentro do sistema: driver incompatível ou RAM instável.', 'Atualize os drivers e teste a RAM sem XMP/EXPO.')
    '154'      = @('UNEXPECTED_STORE_EXCEPTION', 'erro ao ler dados guardados, quase sempre o disco/SSD.', 'Confira a saúde do disco no CrystalDiskInfo e atualize o firmware do SSD.')
    'C000021A' = @('STATUS_SYSTEM_PROCESS_TERMINATED', 'um processo vital do Windows fechou: arquivos do sistema corrompidos.', 'Rode sfc /scannow e DISM /Online /Cleanup-Image /RestoreHealth.')
}
$ExcText = @{
    'c0000005' = 'Código c0000005: o programa tentou usar uma área de memória que não devia (acesso inválido).'
    'c0000409' = 'Código c0000409: o próprio programa se encerrou de propósito ao detectar um erro interno.'
    'c0000374' = 'Código c0000374: a memória interna do programa (heap) foi corrompida.'
    'c00000fd' = 'Código c00000fd: estouro de pilha (stack overflow) dentro do programa.'
    'c000001d' = 'Código c000001d: instrução inválida para o processador, sinal de CPU instável (overclock/undervolt) ou programa incompatível com a sua CPU.'
    '80000003' = 'Código 80000003: o programa parou num ponto de verificação interno, um erro dele mesmo.'
    'e0434352' = 'Código e0434352: erro do .NET que o programa não tratou.'
    'e06d7363' = 'Código e06d7363: erro C++ que o programa não tratou.'
    'c000041d' = 'Código c000041d: falha ao tratar outra falha; costuma acompanhar outro erro no mesmo momento.'
    'c0000006' = 'Código c0000006: erro ao ler o programa do disco (disco com problema, desconectado ou arquivo numa pasta de nuvem).'
    'c0000142' = 'Código c0000142: o programa não conseguiu iniciar porque uma DLL falhou ao carregar.'
    'c0000135' = 'Código c0000135: falta uma DLL que o programa precisa (Visual C++ ou DirectX, por exemplo).'
    'c0000417' = 'Código c0000417: o programa passou um parâmetro inválido para o Visual C++ (erro do programa).'
}
$SvcErr = @{
    '%%2'    = 'o arquivo dele não existe mais. Quase sempre é sobra de um programa ou driver desinstalado que ficou registrado.'
    '%%3'    = 'a pasta dele não existe mais. Quase sempre é sobra de um programa desinstalado.'
    '%%5'    = 'o acesso foi negado.'
    '%%1053' = 'ele não respondeu a tempo.'
    '%%1058' = 'ele (ou um serviço do qual depende) está desativado, o que é comum depois de otimizações que desligam serviços.'
    '%%1068' = 'um serviço do qual ele depende não iniciou.'
    '%%193'  = 'o arquivo dele não é um programa válido (corrompido ou de outra versão do Windows).'
    '%%577'  = 'o Windows bloqueou o arquivo porque a assinatura digital é inválida. Isso é comum com drivers antigos e com a Integridade de Memória ligada.'
    '%%1275' = 'o Windows bloqueou o driver (incompatível ou bloqueado pela Integridade de Memória).'
}

function Get-EvBugCheck([string]$Text) {
    if ($Text -notmatch '0x([0-9a-fA-F]{1,16})') { return $null }
    $code = [Convert]::ToUInt64($Matches[1], 16)
    if ($code -eq 0) { return $null }
    Get-EvBugCheckCode $code
}
function Get-EvBugCheckCode([uint64]$Code) {
    $k = '{0:X}' -f $Code
    $b = $BugChecks[$k]
    $hex = '0x' + $k.PadLeft(8, '0')
    if ($b) { @{ Key = $k; Hex = $hex; Name = $b[0]; C = $b[1]; F = $b[2] } }
    else { @{ Key = $k; Hex = $hex; Name = "código $hex"; C = 'um driver ou peça de hardware causou uma falha grave.'; F = 'Pesquise o código na internet (botão Pesquisar) e atualize os drivers; se repetir, tire overclocks e teste a RAM.' } }
}

function Get-EvModuleKind([string]$Mod, [string]$App, [string]$ModPath, [string]$AppPath) {
    $m = $Mod.ToLower()
    switch -Wildcard ($m) {
        { $_ -match '^(nvwgf2um|nvd3dum|nvoglv|nvgpucomp|nvcuda|nvumdshim|nvldumd|nvapi|nvwgf2|nvrtum|nvdxgdmal)' } { return 'nvidia' }
        { $_ -match '^(atidxx|amdxx|atiumd|amdxc|aticfx|amdenc|amfrt|amdihk|amdvlk|atio6axx)' } { return 'amd' }
        { $_ -match '^(igd|igc|igxe|ig9icd|ig11|intelocl|igdgmm)' } { return 'intel' }
        { $_ -match '^(d3d1|d3d9|dxgi|d3dcompiler|vulkan-1|dxcore)' } { return 'dx' }
        'gameoverlayrenderer*' { return 'ov:Overlay da Steam' }
        { $_ -match '^(discordhook|discord_hook|discord_overlay)' } { return 'ov:Overlay do Discord' }
        'rtsshooks*' { return 'ov:RivaTuner (contador de FPS do MSI Afterburner)' }
        { $_ -match '^(graphics-hook|obs-vulkan|obs-opengl)' } { return 'ov:Captura de jogo do OBS' }
        'nvspcap*' { return 'ov:Overlay da NVIDIA (ShadowPlay/NVIDIA App)' }
        { $_ -match '^(msvcp|vcruntime|msvcr|ucrtbase|concrt)' } { return 'vc' }
        { $_ -match '^(clr\.dll|coreclr|clrjit|mscorwks)' } { return 'net' }
        { $_ -match '^(libcef|chrome_elf|chrome\.dll|electron|cefsharp|msedgewebview|embeddedbrowser)' } { return 'cef' }
        { $_ -match '^(kernelbase|ntdll|kernel32|combase|user32|win32u)' } { return 'win' }
        { $_ -eq '' -or $_ -like 'stackhash*' -or $_ -eq 'unknown' } { return 'win' }
    }
    if ($m -eq $App.ToLower()) { return 'self' }
    if ($ModPath -match '\\Windows Defender\\' -and $AppPath -match '\\Windows Defender\\') { return 'self' }
    try {
        if ($ModPath -and $AppPath) {
            $ad = Split-Path $AppPath -Parent; $md = Split-Path $ModPath -Parent
            $root = (Split-Path $ad -Parent)
            if ($md -like "$ad*" -or ($root -and $root.Length -gt 3 -and $md -like "$root*")) { return 'self' }
        }
    } catch {}
    'other'
}

# Base de conhecimento: devolve título amigável, causa, o que fazer, gravidade e chave de agrupamento
function Get-EvCause($x) {
    $p = $x.Prov -replace '^Microsoft-Windows-', ''
    $id = $x.Id; $a = @($x.Args); $m = [string]$x.Msg
    $all = ($a -join ' ') + ' ' + $m
    $r = @{ T = ''; C = ''; F = ''; S = ''; K = ''; Q = "$($x.Prov) event ID $id"; Mem = $false; Hw = $false; Gpu = $false }
    $svc = "$($a[0])"

    switch -Regex ("$p|$id") {
        '^Kernel-Power\|41$' {
            $code = [uint64]0; [void][uint64]::TryParse("$($a[0])", [ref]$code)
            if ($code -ne 0) {
                $b = Get-EvBugCheckCode $code
                $r.T = "Reinício por tela azul ($($b.Name))"; $r.S = 'alta'; $r.K = $b.Key; $r.Mem = $true; $r.Hw = $true
                $r.C = "O PC reiniciou por causa de uma tela azul ($($b.Name), $($b.Hex)): $($b.C)"
                $r.F = $b.F; $r.Q = "BSOD $($b.Name) $($b.Hex)"
            } elseif ("$($a[6])" -notin '', '0' -or "$($a[15])" -eq 'True') {
                $r.T = 'Desligado no botão'; $r.S = 'media'; $r.K = 'botao'
                $r.C = 'O PC foi desligado ou reiniciado no botão, sem desligar o Windows antes. Se foi porque o PC tinha travado, o problema real é o travamento.'
                $r.F = 'Se o PC travou antes de você desligar, veja os outros erros do mesmo horário e confira temperaturas, drivers e overclocks. Se foi de propósito, pode ignorar.'
            } elseif ("$($a[5])" -notin '', '0') {
                $r.T = 'Desligamento inesperado durante a suspensão'; $r.S = 'media'; $r.K = 'sono'
                $r.C = 'O PC perdeu energia ou travou enquanto estava em suspensão ou hibernação. É comum com drivers antigos, BIOS desatualizada ou a suspensão híbrida.'
                $r.F = 'Atualize a BIOS, o chipset e o driver de vídeo. Se continuar, desative a suspensão híbrida ou a hibernação (powercfg /h off).'
            } else {
                $r.T = 'Desligamento inesperado (perda de energia ou travamento)'; $r.S = 'alta'; $r.K = 'energia'; $r.Mem = $true; $r.Hw = $true; $r.Gpu = $true
                $r.C = 'O Windows reiniciou sem ter sido desligado corretamente e sem registrar tela azul. Isso acontece quando o PC trava por completo ou perde energia de uma vez: queda ou oscilação de energia, fonte fraca ou com defeito, superaquecimento, overclock/undervolt instável (CPU, RAM/XMP/EXPO ou placa de vídeo) ou o botão de reset.'
                $r.F = 'Se foi queda de luz, pode ignorar. Se o PC desliga ou reinicia sozinho, principalmente em jogo: tire overclocks e o XMP/EXPO para testar e confira as temperaturas da CPU e da placa de vídeo. Se continuar, suspeite da fonte (desligar sob carga de jogo é o sintoma mais comum).'
            }
            break
        }
        '^EventLog\|6008$' {
            $r.T = 'O desligamento anterior foi inesperado'; $r.S = 'media'; $r.Mem = $true; $r.Hw = $true
            $r.C = 'O Windows registrou que o desligamento anterior não foi feito do jeito certo: o PC travou, reiniciou sozinho, ficou sem energia ou foi desligado no botão. Este aviso é só uma consequência: a causa costuma aparecer num "Desligamento inesperado" (Kernel-Power 41) ou numa tela azul do mesmo horário.'
            $r.F = 'Veja os eventos logo depois deste na lista. Se você não desligou no botão nem faltou luz, confira temperaturas, fonte e overclocks.'
            break
        }
        '^(WER-SystemErrorReporting|BugCheck)\|1001$' {
            $b = Get-EvBugCheck $all
            if (-not $b) { $b = @{ Key = '?'; Hex = '?'; Name = 'código desconhecido'; C = 'um driver ou peça de hardware causou uma falha grave.'; F = 'Atualize os drivers e, se repetir, tire overclocks e teste a RAM.' } }
            $r.T = "Tela azul: $($b.Name)"; $r.S = 'alta'; $r.K = $b.Key; $r.Mem = $true; $r.Hw = $true
            $r.C = "O Windows travou com uma tela azul ($($b.Hex)). Causa mais comum deste código: $($b.C)"
            $r.F = $b.F + ' O relatório (dump) fica em C:\Windows\Minidump; o WhoCrashed ou o BlueScreenView mostram qual driver estava envolvido.'
            $r.Q = "BSOD $($b.Name) $($b.Hex)"
            break
        }
        '^WER-SystemErrorReporting\|1019$' {
            $drv = $svc; $r.K = $drv; $r.S = 'alta'; $r.T = "Tela azul: driver suspeito $drv"; $r.Mem = $true; $r.Hw = $true
            $hint = switch -Regex ($drv) {
                '^nvlddmkm' { 'É o driver da placa de vídeo NVIDIA: driver com bug, overclock da GPU ou placa instável.' }
                '^(amdkmd|atikmd|amdwddmg)' { 'É o driver da placa de vídeo AMD: driver com bug, overclock da GPU ou placa instável.' }
                '^(ntfs|fltmgr)' { 'É o sistema de arquivos do disco. Pode ser o disco, mas também é muito comum que a RAM instável corrompa dados que passam por ele.' }
                '^(stor|nvme|iastor|storahci|stornvme)' { 'É o driver do SSD/HD: firmware do SSD, driver de armazenamento ou o próprio disco.' }
                '^(tcpip|ndis|netio|rt|e1|e2f|netwtw|netwbw|killer)' { 'É a parte de rede: driver da placa de rede ou do Wi-Fi.' }
                '^(dxgkrnl|dxgmms)' { 'É o subsistema de vídeo do Windows: normalmente o driver de vídeo.' }
                '^(ntoskrnl|hal)' { 'É o núcleo do Windows, que costuma só ser o lugar onde o erro apareceu: RAM, overclock ou outro driver.' }
                default { 'Esse arquivo é o principal suspeito: veja de qual programa ou driver ele é e atualize-o.' }
            }
            $r.C = "Depois da tela azul o Windows apontou o driver provavelmente envolvido: $drv. $hint"
            $r.F = 'Atualize ou reinstale o driver indicado (aba Drivers para vídeo e chipset). Se não for driver de programa, tire overclocks e teste a RAM.'
            $r.Q = "BSOD $drv"
            break
        }
        '^(Display\|4101|nvlddmkm\|.*)$' {
            $r.T = if ($p -eq 'nvlddmkm' -and $all -notmatch 'TDR' -and $id -notin 153, 4101, 13, 14) { 'Erro do driver de vídeo NVIDIA' } else { 'Driver de vídeo travou e se recuperou (TDR)' }
            $r.S = 'alta'; $r.Gpu = $true
            $r.C = 'O driver da placa de vídeo parou de responder e o Windows o reiniciou: a tela pisca ou fica preta por um instante, ou o jogo fecha. Causas mais comuns: overclock ou undervolt da placa instável, driver com bug ou corrompido, temperatura alta, fonte sem folga ou cabo de energia PCIe mal encaixado.'
            $r.F = 'Volte a placa para o padrão (perfil padrão no MSI Afterburner), reinstale o driver de vídeo pela aba Drivers e confira as temperaturas e os cabos de energia da placa. Se começou depois de atualizar o driver, teste a versão anterior.'
            $r.Q = "nvlddmkm event $id TDR"
            break
        }
        '^(amdkmdag|amdkmdap|amdwddmg|atikmdag|atikmpag)\|' {
            $r.T = 'Erro do driver de vídeo AMD'; $r.S = 'alta'; $r.Gpu = $true
            $r.C = 'O driver da placa de vídeo AMD travou ou foi reiniciado: a tela pisca ou fica preta, ou o jogo fecha. Causas comuns: driver com bug, undervolt/overclock da placa (Adrenalin), temperatura ou fonte.'
            $r.F = 'Restaure o ajuste de desempenho padrão no AMD Adrenalin, reinstale o driver (instalação limpa) e confira temperaturas e cabos de energia.'
            break
        }
        '^(igfx|igfxn|igdkmd64|igdkmdn64)\|' {
            $r.T = 'Erro do driver de vídeo Intel'; $r.S = 'media'; $r.Gpu = $true
            $r.C = 'O driver do vídeo integrado Intel teve um erro ou foi reiniciado.'
            $r.F = 'Atualize o driver de vídeo da Intel pelo site da Intel ou do fabricante do PC.'
            break
        }
        '^WHEA-Logger\|(1|18|20|46|48)$' {
            $r.T = 'Erro grave de hardware (WHEA)'; $r.S = 'alta'; $r.Hw = $true; $r.Mem = $true
            $r.C = 'O processador relatou um erro de hardware que não pôde ser corrigido; normalmente vem junto com tela azul 0x124 ou reinício. Causas: overclock/undervolt (CPU, Curve Optimizer, RAM/XMP/EXPO), voltagem insuficiente, temperatura ou peça com defeito.'
            $r.F = 'Carregue os padrões da BIOS (Load Optimized Defaults), sem XMP/EXPO e sem undervolt, e teste por alguns dias. Se parar, reative uma coisa por vez para achar o culpado.'
            break
        }
        '^WHEA-Logger\|19$' {
            $r.T = 'Erro corrigido no processador (WHEA)'; $r.S = 'media'; $r.Hw = $true
            $r.C = 'O processador detectou e corrigiu um erro interno. Um de vez em quando não preocupa, mas vários seguidos indicam CPU no limite: overclock/undervolt (Curve Optimizer), Infinity Fabric/RAM alta demais ou voltagem baixa.'
            $r.F = 'Se aparece com frequência, volte CPU e RAM para o padrão da BIOS e veja se para.'
            break
        }
        '^WHEA-Logger\|17$' {
            $r.T = 'Erro corrigido no PCI Express (WHEA)'; $r.S = 'baixa'
            $r.C = 'Um dispositivo PCI Express (placa de vídeo, SSD NVMe, placa de rede) teve um erro de comunicação que foi corrigido sozinho. Muitas vezes vem da economia de energia do PCIe (ASPM) ou de um slot/riser com mau contato.'
            $r.F = 'Se não há travamentos, pode ignorar. Se aparecer muito, desative o ASPM/economia de energia do PCIe no plano de energia ou na BIOS e confira o encaixe da placa.'
            break
        }
        '^WHEA-Logger\|47$' {
            $r.T = 'Erro de memória corrigido (WHEA)'; $r.S = 'media'; $r.Mem = $true
            $r.C = 'A RAM devolveu um dado errado que foi corrigido. É um aviso de memória no limite da estabilidade.'
            $r.F = 'Teste a RAM sem XMP/EXPO (MemTest86) e confira se os pentes estão bem encaixados.'
            break
        }
        '^WHEA-Logger\|' {
            $r.T = 'Erro de hardware (WHEA)'; $r.S = 'media'; $r.Hw = $true
            $r.C = 'O Windows registrou um erro de hardware relatado pelo processador ou pela placa-mãe. Overclock, undervolt e temperatura são as causas mais comuns.'
            $r.F = 'Volte CPU e RAM para o padrão da BIOS e confira temperaturas. Se repetir, pesquise o código na internet.'
            break
        }
        '^MemoryDiagnostics-Results\|' {
            if ($all -match 'Fail|detected hardware errors|erros de hardware') {
                $r.T = 'Teste de memória encontrou erros na RAM'; $r.S = 'alta'; $r.K = 'fail'
                $r.C = 'O Diagnóstico de Memória do Windows testou a RAM e encontrou erros: a memória devolveu dados errados. Isso causa telas azuis, travamentos, jogos fechando e arquivos corrompidos. Causas: perfil XMP/EXPO instável, pente com defeito, mau contato ou slot com problema.'
                $r.F = 'Desligue o XMP/EXPO na BIOS e teste de novo (MemTest86 é mais completo). Se continuar falhando, teste um pente por vez para achar o defeituoso e troque-o. Enquanto isso não for resolvido, os outros erros da lista provavelmente vêm daqui.'
            } else {
                $r.T = 'Resultado do teste de memória'; $r.S = 'baixa'
                $r.C = 'Registro do Diagnóstico de Memória do Windows.'; $r.F = 'Leia a mensagem original para ver o resultado.'
            }
            break
        }
        '^disk\|(7|11|51|153|154)$' {
            $dev = $svc
            switch ($id) {
                7 { $r.T = 'Setor defeituoso no disco'; $r.S = 'alta'; $r.C = "O disco ($dev) tem uma área que não pode mais ser lida. Isso costuma piorar com o tempo e pode corromper arquivos." ; $r.F = 'Faça backup do que é importante, confira a saúde no CrystalDiskInfo e planeje trocar o disco.' }
                11 { $r.T = 'Erro de comunicação com o disco'; $r.S = 'alta'; $r.C = "O controlador perdeu a comunicação com o disco ($dev): cabo SATA ruim, porta com problema, falta de energia no disco ou o disco falhando." ; $r.F = 'Troque o cabo SATA e a porta, confira o cabo de energia e veja a saúde no CrystalDiskInfo.' }
                51 { $r.T = 'Erro de disco durante a paginação'; $r.S = 'media'; $r.C = "O Windows teve um erro ao ler ou gravar no disco ($dev) enquanto usava o arquivo de paginação. Às vezes é um disco USB desconectado; se for interno, pode ser cabo ou disco." ; $r.F = 'Se foi um disco externo removido, ignore. Se for interno, confira cabos e a saúde no CrystalDiskInfo.' }
                default { $r.T = 'O disco demorou a responder'; $r.S = 'media'; $r.C = "Pedidos ao disco ($dev) precisaram ser repetidos ou foram cancelados por demora: disco lento ou falhando, cabo, firmware do SSD ou economia de energia." ; $r.F = 'Atualize o firmware do SSD e o chipset e confira a saúde no CrystalDiskInfo.' }
            }
            $r.K = $dev; break
        }
        '^disk\|' {
            $r.T = 'Erro de disco'; $r.S = 'media'
            $r.C = 'O Windows registrou um erro ao acessar um disco.'; $r.F = 'Confira a saúde do disco no CrystalDiskInfo e os cabos.'
            break
        }
        '^Ntfs\|' {
            $r.T = 'Sistema de arquivos com erro (NTFS)'; $r.S = 'alta'; $r.Mem = $true
            $r.C = 'A estrutura de arquivos de um disco está corrompida ou não pôde ser lida. Causas: desligamentos inesperados, disco falhando ou RAM instável corrompendo dados.'
            $r.F = 'Rode chkdsk C: /f no Prompt como administrador (ele corrige na próxima inicialização) e confira a saúde do disco no CrystalDiskInfo.'
            break
        }
        '^volmgr\|162$' {
            $r.T = 'Relatório de tela azul salvo'; $r.S = 'baixa'
            $r.C = 'Apesar de aparecer como erro, é só o aviso de que o Windows conseguiu salvar o relatório (dump) de uma tela azul. A causa está na tela azul do mesmo horário.'
            $r.F = 'Nada a fazer aqui: veja a tela azul ou o desligamento inesperado do mesmo horário.'
            break
        }
        '^volmgr\|' {
            $r.T = 'Falha ao salvar o relatório de tela azul'; $r.S = 'baixa'
            $r.C = 'O Windows não conseguiu gravar o relatório (dump) de uma tela azul, normalmente porque o arquivo de paginação está desativado ou é pequeno demais.'
            $r.F = 'Deixe o arquivo de paginação "gerenciado pelo sistema" no disco C: para que as próximas telas azuis gerem relatório.'
            break
        }
        '^Volsnap\|' {
            $r.T = 'Pontos de restauração antigos apagados'; $r.S = 'baixa'
            $r.C = 'O espaço reservado para pontos de restauração acabou e o Windows apagou os mais antigos para criar novos.'
            $r.F = 'Nada. Se quiser guardar mais pontos, aumente o espaço em Proteção do sistema > Configurar.'
            break
        }
        '^VSS\|' {
            $r.T = 'Falha no serviço de Cópias de Sombra (VSS)'; $r.S = 'baixa'
            $r.C = 'O serviço usado por pontos de restauração e backups teve um erro. Quando a mensagem fala em "sistema está sendo desligado", aconteceu durante o desligamento e não tem importância.'
            $r.F = 'Se os pontos de restauração e backups funcionam, pode ignorar.'
            break
        }
        '^Service Control Manager\|(\d+)$' {
            if ($id -in 7009, 7011) { $svc = "$($a[1])" }
            $why = $SvcErr["$($a[1])"]; $r.K = $svc
            switch ($id) {
                7000 {
                    $r.T = "Serviço não iniciou: $svc"
                    $r.S = if ("$($a[1])" -in '%%577', '%%1275') { 'media' } else { 'baixa' }
                    $r.C = "O serviço ou driver '$svc' não conseguiu iniciar com o Windows" + $(if ($why) { ": $why" } else { '.' })
                    $r.F = if ("$($a[1])" -in '%%2', '%%3') { 'Se nada parou de funcionar, pode ignorar. Para o erro sumir, reinstale o programa dono do serviço ou remova o serviço que sobrou.' }
                           elseif ("$($a[1])" -in '%%577', '%%1275') { 'Atualize ou desinstale o programa dono desse driver (RGB, anticheat, controle, utilitário da placa-mãe).' }
                           elseif ("$($a[1])" -eq '%%1058') { 'Se algum recurso parou de funcionar, reative o serviço em services.msc; senão, ignore.' }
                           else { 'Se nada parou de funcionar, pode ignorar. Se algo depende desse serviço, reinstale o programa dono dele.' }
                }
                { $_ -in 7009, 7011, 7022 } {
                    $r.T = "Serviço demorou a iniciar: $svc"; $r.S = 'baixa'
                    $r.C = "O serviço '$svc' não respondeu no tempo esperado ao ligar o PC. É comum quando muita coisa carrega junto com o Windows; normalmente ele inicia logo depois."
                    $r.F = 'Pode ignorar se o programa funciona. Menos programas iniciando com o Windows ajudam.'
                }
                { $_ -in 7023, 7024 } {
                    $r.T = "Serviço parou com erro: $svc"; $r.S = 'baixa'
                    $r.C = "O serviço '$svc' terminou com um erro" + $(if ($why) { ": $why" } else { '.' }) + ' Muitos serviços do Windows fazem isso quando o recurso deles não é usado (mapas, Xbox, Bluetooth sem dispositivo) ou foi limitado por otimizações.'
                    $r.F = 'Pode ignorar se tudo funciona. Se algum recurso do Windows parou, reinicie ou reative o serviço em services.msc.'
                }
                { $_ -in 7031, 7034 } {
                    $r.T = "Serviço fechou inesperadamente: $svc"; $r.S = 'media'
                    $r.C = "O serviço '$svc' travou e fechou (o Windows costuma reiniciá-lo sozinho). Uma vez ou outra é normal; muitas vezes seguidas indicam programa com problema ou arquivos do sistema corrompidos."
                    $r.F = 'Atualize o programa dono do serviço. Se for do Windows e repetir muito, rode sfc /scannow.'
                }
                { $_ -in 7043, 7044 } {
                    $r.T = "Serviço demorou para desligar: $svc"; $r.S = 'baixa'
                    $r.C = "O serviço '$svc' não terminou a tempo enquanto o Windows desligava. Acontece muito com o Windows Update terminando uma instalação; não tem importância."
                    $r.F = 'Nada a fazer.'
                }
                { $_ -in 7001, 7003 } {
                    $r.T = "Serviço não iniciou por dependência: $svc"; $r.S = 'baixa'
                    $r.C = "O serviço '$svc' não iniciou porque outro serviço do qual ele depende não iniciou ou está desativado."
                    $r.F = 'Veja na lista o erro do serviço do qual ele depende. Se nada parou de funcionar, ignore.'
                }
                7026 {
                    $r.T = 'Driver de inicialização não carregou'; $r.S = 'baixa'
                    $r.C = "Drivers que deveriam carregar com o Windows não carregaram: $svc. Geralmente é sobra de hardware ou programa removido."
                    $r.F = 'Se nenhum dispositivo parou de funcionar, ignore.'
                }
                { $_ -in 7038, 7041 } {
                    $r.T = "Serviço não conseguiu fazer login: $svc"; $r.S = 'media'
                    $r.C = "O serviço '$svc' não conseguiu entrar com a conta configurada para ele (senha trocada ou permissão faltando)."
                    $r.F = 'Reinstale o programa dono do serviço ou ajuste a conta em services.msc > Propriedades > Logon.'
                }
                default {
                    $r.T = "Erro de serviço: $svc"; $r.S = 'baixa'
                    $r.C = "O gerenciador de serviços do Windows registrou um erro com '$svc'."
                    $r.F = 'Se nada parou de funcionar, pode ignorar.'
                }
            }
            $r.Q = "Service Control Manager $id $svc"
            break
        }
        '^DistributedCOM\|10016$' {
            $r.T = 'Permissão de componente do Windows (DCOM)'; $r.S = 'baixa'
            $r.C = 'Um componente do Windows pediu uma permissão que não tinha. A própria Microsoft documenta esse erro como seguro de ignorar.'
            $r.F = 'Nada a fazer.'
            break
        }
        '^DistributedCOM\|' {
            $r.T = 'Componente do Windows demorou a responder (DCOM)'; $r.S = 'baixa'
            $r.C = 'Um componente do Windows ou um app da Microsoft Store demorou para iniciar ou responder. Acontece muito ao ligar e desligar o PC e quando serviços foram desativados por otimizações; não causa problemas.'
            $r.F = 'Nada a fazer.'
            break
        }
        '^Windows Firewall With Advanced Security\|' {
            $r.T = 'Firewall não leu uma configuração'; $r.S = 'baixa'
            $r.C = 'O Firewall do Windows não conseguiu ler uma de suas configurações. É conhecido e inofensivo, comum quando serviços ou permissões foram ajustados por otimizadores.'
            $r.F = 'Se o Firewall está ligado e a internet funciona, ignore.'
            break
        }
        '^(Hyper-V-Hypervisor|Hyper-V-.*)\|' {
            $r.T = 'Virtualização desligada na BIOS'; $r.S = 'baixa'
            $r.C = 'O Hyper-V não pôde iniciar porque a virtualização da CPU (SVM na AMD, VT-x na Intel) está desligada na BIOS. É normal se você não usa máquinas virtuais, WSL ou o Windows Sandbox.'
            $r.F = 'Nada. Se precisar de máquinas virtuais, WSL ou emuladores, ligue o SVM Mode (AMD) ou Intel VT-x na BIOS.'
            break
        }
        '^Kernel-Boot\|124$' {
            $r.T = 'Segurança por virtualização (VBS) não iniciou'; $r.S = 'baixa'
            $r.C = 'A segurança baseada em virtualização (VBS/Integridade de Memória) não pôde ligar porque a virtualização está desligada na BIOS ou o recurso foi desativado. Para jogos isso até é bom: o VBS custa um pouco de desempenho.'
            $r.F = 'Nada a fazer.'
            break
        }
        '^Application Error\|1000$' {
            $app = "$($a[0])"; $mod = "$($a[3])"; $exc = "$($a[6])".ToLower() -replace '^0x', ''
            $r.K = $app; $r.T = "$app fechou sozinho (crash)"; $r.Q = "$app crash $mod $exc"
            $kind = Get-EvModuleKind $mod $app "$($a[11])" "$($a[10])"
            $r.S = 'media'
            $c = switch -Wildcard ($kind) {
                'nvidia' { $r.Gpu = $true; "Ele fechou dentro do driver da placa de vídeo NVIDIA ($mod). Causas mais comuns: driver com bug ou corrompido, overclock/undervolt da placa instável ou configuração forçada no Painel NVIDIA/Profile Inspector que o programa não aceita." }
                'amd' { $r.Gpu = $true; "Ele fechou dentro do driver da placa de vídeo AMD ($mod). Causas mais comuns: driver com bug, undervolt/overclock da placa ou recurso forçado no Adrenalin." }
                'intel' { "Ele fechou dentro do driver de vídeo Intel ($mod): driver desatualizado ou com bug." }
                'dx' { $r.Gpu = $true; "Ele fechou nos componentes do DirectX/Vulkan ($mod), que conversam com a placa de vídeo. Quase sempre é o driver de vídeo, a placa instável (overclock) ou falta de memória de vídeo." }
                'ov:*' { "Quem fechou foi um programa que se injeta no jogo: $($kind.Substring(3)) ($mod). Overlays são uma das causas mais comuns de crash em jogos." }
                'vc' { "Ele fechou numa biblioteca do Visual C++ ($mod). Pode ser o Visual C++ corrompido ou desatualizado, mas muitas vezes é o próprio programa encerrando por um erro interno." }
                'net' { "Ele fechou dentro do .NET ($mod), quase sempre por um bug do programa." }
                'cef' { "Ele fechou no navegador embutido do programa ($mod), a parte que mostra páginas e painéis dentro dele. Costuma ser bug do programa ou conflito com a aceleração por hardware." }
                'self' { "A falha aconteceu no próprio código do programa ($mod). Normalmente é bug do programa ou do jogo, arquivo corrompido, mod ou configuração." }
                'win' { $r.Mem = $true; "A falha foi registrada num componente genérico do Windows ($mod). Isso não quer dizer que o Windows está com problema: é só onde o programa quebrou, então a causa costuma estar no próprio programa, num mod/overlay ou, se vários programas fecham assim, em RAM ou overclock instáveis." }
                default { "Ele fechou no arquivo $mod, que não é do próprio programa ($("$($a[11])")). Programas que se injetam em outros (overlays, antivírus, gravadores, RGB, macros) são suspeitos comuns." }
            }
            $et = $ExcText[$exc]
            $r.C = $c + $(if ($et) { " $et" } elseif ($exc) { " Código do erro: $exc." } else { '' })
            if ($exc -in 'c0000005', 'c0000374', 'c000001d') { $r.Mem = $true }
            if ($exc -eq 'c000001d') { $r.Hw = $true }
            $r.F = switch -Wildcard ($kind) {
                'nvidia' { 'Reinstale o driver de vídeo pela aba Drivers, volte a placa para o padrão (sem overclock/undervolt) e, se aplicou um perfil NVIDIA nesse jogo, teste sem ele.' }
                'amd' { 'Reinstale o driver (instalação limpa) e restaure o ajuste padrão no AMD Adrenalin.' }
                'intel' { 'Atualize o driver de vídeo da Intel.' }
                'dx' { 'Reinstale o driver de vídeo, instale o DirectX (aba Programas) e tire o overclock da GPU.' }
                'ov:*' { "Desative ou atualize: $($kind.Substring(3)). Depois teste de novo." }
                'vc' { 'Instale/atualize os Visual C++ (aba Programas) e atualize ou reinstale o programa.' }
                'net' { 'Atualize ou reinstale o programa e repare o .NET Desktop Runtime (aba Programas).' }
                'cef' { 'Atualize o programa; se ele tiver opção de desligar a aceleração por hardware, teste.' }
                'self' { 'Atualize ou reinstale o programa e remova mods e opções de inicialização.' }
                'win' { 'Atualize ou reinstale o programa e desative overlays. Se muitos programas diferentes fecham assim, teste a RAM sem XMP/EXPO e tire overclocks.' }
                default { 'Veja pelo caminho de qual programa é esse arquivo e desative ou atualize esse programa.' }
            }
            if ("$($a[10])" -like '*steamapps*') { $r.F += ' Na Steam: botão direito no jogo > Propriedades > Arquivos instalados > Verificar integridade dos arquivos.' }
            break
        }
        '^Application Hang\|1002$' {
            $app = $svc; $r.K = $app; $r.T = "$app parou de responder"; $r.S = 'media'; $r.Q = "$app not responding"
            $r.C = 'O programa ficou "Não respondendo" e foi fechado, por você ou pelo Windows. Causas comuns: o programa esperando o disco ou a internet, bug, mod/overlay, pouca memória livre ou, se acontece com vários programas, driver de vídeo ou disco com problema.'
            $r.F = 'Atualize o programa' + $(if ("$($a[5])" -like '*steamapps*') { ' e verifique a integridade dos arquivos na Steam' } else { '' }) + '. Se vários programas travam assim, confira o disco (CrystalDiskInfo) e o driver de vídeo.'
            break
        }
        '^\.NET Runtime\|' {
            $app = if ($all -match 'Application:\s*(\S+)') { $Matches[1] } else { 'Um programa' }
            $ex = if ($all -match 'Exception Info:\s*([\w\.]+)') { " (erro: $($Matches[1]))" } else { '' }
            $r.K = $app; $r.T = "$app fechou por erro do .NET"; $r.S = 'media'; $r.Q = "$app .NET Runtime $id$ex"
            $r.C = "Um programa feito em .NET encontrou um erro que não tratou e fechou$ex. Quase sempre é bug do próprio programa ou configuração corrompida; raramente é o .NET em si."
            $r.F = 'Atualize ou reinstale o programa. Se vários programas .NET fecham, repare o .NET Desktop Runtime (aba Programas).'
            break
        }
        '^WindowsUpdateClient\|' {
            $code = 0; $hx = if ([int]::TryParse("$($a[0])", [ref]$code)) { '0x{0:X8}' -f $code } else { '' }
            $upd = "$($a[1])"; $r.K = $upd
            $r.T = 'Atualização do Windows falhou'; $r.S = 'media'; $r.Q = "Windows Update $hx $upd"
            $r.C = "O Windows Update não conseguiu instalar: $upd" + $(if ($hx) { " (erro $hx)" } else { '' }) + '. Ele costuma tentar de novo sozinho. Causas: cache do Windows Update corrompido, pouco espaço em disco ou componente do sistema danificado.'
            $r.F = "Use 'Limpar cache do Windows Update' na aba Limpeza, reinicie e tente de novo. Se persistir, rode sfc /scannow e DISM /Online /Cleanup-Image /RestoreHealth."
            break
        }
        '^Resource-Exhaustion-Detector\|' {
            $r.T = 'Memória do PC quase esgotada'; $r.S = 'alta'
            $r.C = 'O Windows ficou quase sem memória virtual (RAM + arquivo de paginação). Os programas começam a fechar ou travar. Causas: arquivo de paginação desativado ou pequeno, ou um programa consumindo memória sem parar.'
            $r.F = 'Deixe o arquivo de paginação "gerenciado pelo sistema" e veja no Gerenciador de Tarefas qual programa está usando mais memória.'
            break
        }
        '^(DriverFrameworks-UserMode|Kernel-PnP)\|' {
            $r.T = 'Dispositivo ou driver não carregou'; $r.S = if ($id -eq 219) { 'baixa' } else { 'media' }
            $r.C = 'Um dispositivo (geralmente USB, Bluetooth ou um leitor) não teve o driver carregado ou parou de responder. Quando é durante o boot e tudo funciona, é inofensivo.'
            $r.F = 'Se algum dispositivo não funciona, troque a porta USB e reinstale o driver dele. Senão, ignore.'
            break
        }
        '^(SideBySide)\|' {
            $r.T = 'Programa não abriu: falta Visual C++'; $r.S = 'media'
            $r.C = 'Um programa não pôde abrir porque uma biblioteca do Visual C++ que ele precisa está faltando ou corrompida.'
            $r.F = 'Instale os Visual C++ pela aba Programas.'
            break
        }
        '^MsiInstaller\|' {
            $r.T = 'Instalação de programa falhou'; $r.S = 'media'
            $r.C = 'Uma instalação, atualização ou desinstalação de programa falhou ou foi cancelada.'
            $r.F = 'Tente instalar de novo como administrador. A mensagem original mostra qual programa foi.'
            break
        }
        '^TPM-WMI\|(1796|1801|1808)$' {
            $r.T = 'Certificados do Secure Boot pendentes'; $r.S = 'media'
            $r.C = 'O Windows precisa atualizar os certificados do Secure Boot guardados na placa-mãe e ainda não conseguiu. Geralmente é preciso uma BIOS mais nova.'
            $r.F = 'Atualize a BIOS da placa-mãe (botão Página de suporte na Visão geral) e mantenha o Windows atualizado.'
            break
        }
        '^(Tcpip|NDIS|e1\w*express|e2f\w*|rt\d+\w*|rtcx\w*|Netwtw\w*|Netwbw\w*|b57\w*|Killer\w*|WLAN-AutoConfig|Dhcp-Client|DNS-Client)\|' {
            $r.T = 'Erro de rede'; $r.S = 'media'
            $r.C = 'A placa de rede, o Wi-Fi ou a configuração de rede teve um erro: conexão caiu, endereço não obtido ou driver da placa reiniciado.'
            $r.F = 'Se a internet funciona normalmente, ignore. Se cai, atualize o driver da placa de rede (site da Intel, Realtek ou da placa-mãe) e desative a economia de energia do adaptador.'
            break
        }
        '^(storahci|stornvme|iaStor\w*|nvme\w*|StorPort|storport)\|' {
            $r.T = 'Erro no controlador do SSD/HD'; $r.S = 'alta'
            $r.C = 'O controlador de armazenamento reportou erro ou precisou reiniciar o disco: firmware do SSD, driver de armazenamento, cabo ou disco falhando.'
            $r.F = 'Atualize o firmware do SSD e o chipset e confira a saúde do disco no CrystalDiskInfo.'
            break
        }
        '^(ESENT|Perflib|WMI|CAPI2|Search|Security-SPP|Winlogon|User Profiles? Service|GroupPolicy|Bits-Client|AppModel-Runtime|AppXDeployment\w*|Store|Kernel-EventTracing|Time-Service|Schannel|DeviceAssociationService|Defrag|LsaSrv|CertificateServicesClient\w*|SecurityCenter|WinMgmt|Firefox Default Browser Agent|EventSystem|Wininit|Kernel-General|Spectrum|ACPI|AppReadiness|Application-Experience)\|' {
            $r.S = 'baixa'
            $r.T = switch -Regex ($p) {
                '^ESENT' { 'Banco de dados interno do Windows' }
                '^Perflib' { 'Contador de desempenho do Windows' }
                '^(WMI|WinMgmt)' { 'Consulta interna do Windows (WMI)' }
                '^Schannel' { 'Erro de conexão segura (TLS)' }
                '^Time-Service' { 'Sincronização do relógio' }
                '^Security-SPP' { 'Serviço de licença do Windows' }
                '^Firefox' { 'Agente do navegador padrão do Firefox' }
                '^DeviceAssociationService' { 'Falha ao procurar dispositivos' }
                '^(AppModel|AppX|Store|AppReadiness)' { 'App da Microsoft Store' }
                '^ACPI' { 'Aviso do firmware (ACPI)' }
                default { "Erro interno do Windows ($p)" }
            }
            $r.C = 'Componente interno do Windows ou de um app que registrou um erro pontual. Esse tipo de evento aparece em praticamente todo PC e não causa travamentos nem perda de desempenho.'
            $r.F = 'Nada a fazer, a não ser que algum recurso relacionado tenha parado de funcionar.'
            break
        }
        default {
            if ($x.Log -eq 'Application' -and $x.Prov -notlike 'Microsoft-*') {
                $r.T = "Erro do programa $($x.Prov)"; $r.K = ''
                $r.C = "Erro registrado pelo próprio programa '$($x.Prov)' no log de Aplicativos. Só ele sabe o que significa; a mensagem original costuma explicar."
                $r.F = 'Se o programa funciona normalmente, ignore. Se não, atualize ou reinstale o programa.'
            } else {
                $r.T = "$p (evento $id)"
                $r.C = 'Não há uma causa conhecida cadastrada para este erro. Erros isolados, que não coincidem com nenhum problema que você notou, geralmente podem ser ignorados.'
                $r.F = 'Leia a mensagem original e, se o erro se repetir muito ou coincidir com travamentos, pesquise na internet (botão Pesquisar).'
            }
        }
    }
    $r
}

function Format-EvTime([datetime]$t) {
    $d = $t.Date; $today = (Get-Date).Date
    if ($d -eq $today) { 'hoje ' + $t.ToString('HH:mm') }
    elseif ($d -eq $today.AddDays(-1)) { 'ontem ' + $t.ToString('HH:mm') }
    else { $t.ToString('dd/MM HH:mm') }
}

function Set-EvEmpty([string]$Text, [string]$Kind = 'ok') {
    if (-not $Text) { $EvEmpty.Visibility = 'Collapsed'; return }
    $EvEmpty.Visibility = 'Visible'; $EvEmptyText.Text = $Text
    switch ($Kind) {
        'ok'   { $EvEmptyIcon.Text = [string][char]0xE73E; $EvEmptyIcon.Foreground = '#4F8CFF' }
        'load' { $EvEmptyIcon.Text = [string][char]0xE895; $EvEmptyIcon.Foreground = '#4F8CFF' }
        'err'  { $EvEmptyIcon.Text = [string][char]0xEA39; $EvEmptyIcon.Foreground = '#F87171' }
    }
}

function Start-EvLoad {
    if ($script:EvPs) { return }
    $EvList.ItemsSource = $null; Show-EvDetail $null
    $EvCount.Text = ''
    Set-EvEmpty 'Lendo o Visualizador de Eventos…' 'load'
    $EvRefreshBtn.IsEnabled = $false
    $ps = [powershell]::Create()
    [void]$ps.AddScript($EvLoadScript.ToString()).AddArgument(30)
    $script:EvPs = @{ PS = $ps; H = $ps.BeginInvoke() }
    $t = New-Object Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromMilliseconds(150)
    $t.Add_Tick({ param($s, $e) if ($script:EvPs -and $script:EvPs.H.IsCompleted) { $s.Stop(); Complete-EvLoad } })
    $t.Start()
}

function Complete-EvLoad {
    $res = $null; $err = $null
    try { $res = $script:EvPs.PS.EndInvoke($script:EvPs.H) } catch { $err = $_ }
    $script:EvPs.PS.Dispose(); $script:EvPs = $null
    $EvRefreshBtn.IsEnabled = $true
    if ($err) { Set-EvEmpty "Não consegui ler os eventos: $($err.Exception.Message)" 'err'; return }
    $items = @($res | Where-Object { $_ })
    foreach ($x in $items) {
        $d = Get-EvCause $x
        $x | Add-Member -NotePropertyName D -NotePropertyValue $d
        $x | Add-Member -NotePropertyName Key -NotePropertyValue "$($x.Prov)|$($x.Id)|$($d.K)"
    }
    # Pistas que cruzam eventos: o teste de memória ou erros de hardware explicam muitos dos outros erros
    $ctx = @{}
    $mf = $items | Where-Object { $_.D.T -eq 'Teste de memória encontrou erros na RAM' } | Select-Object -First 1
    if ($mf) { $ctx.Mem = $mf.Time }
    $wh = $items | Where-Object { $_.Prov -like '*WHEA-Logger' -and $_.D.S -eq 'alta' } | Select-Object -First 1
    if ($wh) { $ctx.Whea = $wh.Time }
    $ctx.Gpu = @($items | Where-Object { $_.Prov -match '^(nvlddmkm|Display|amdkmdag|amdkmdap|amdwddmg|atikmdag|atikmpag)$' }).Count
    $script:EvCtx = $ctx
    $script:EvAll = $items
    Update-EvList
    if ($TestePagina -eq 'NavEvents' -and $EvList.Items.Count) { $EvList.SelectedIndex = 0 }
}

function Get-EvClue($x) {
    $c = $script:EvCtx; $d = $x.D; $out = @()
    if ($c.Mem -and $d.Mem -and $d.T -ne 'Teste de memória encontrou erros na RAM') {
        $out += "Em $($c.Mem.ToString('dd/MM')) o Diagnóstico de Memória do Windows encontrou erros na RAM deste PC. RAM com defeito ou instável explica bem esse problema: comece por ela (desligue o XMP/EXPO e teste um pente por vez)."
    }
    if ($c.Whea -and $d.Hw -and $x.Prov -notlike '*WHEA-Logger') {
        $out += "Em $($c.Whea.ToString('dd/MM')) houve um erro grave de hardware (WHEA). Overclock, undervolt ou XMP/EXPO instáveis são os suspeitos principais."
    }
    if ($c.Gpu -ge 3 -and $d.Gpu -and $x.Prov -notmatch 'nvlddmkm|Display|amdkmd') {
        $out += "O driver de vídeo travou $($c.Gpu) vezes nos últimos 30 dias. A placa de vídeo ou o driver dela são suspeitos fortes."
    }
    $out -join "`n`n"
}

function Update-EvList {
    if ($null -eq $script:EvAll) { return }
    $days = if ($EvP1.IsChecked) { 1 } elseif ($EvP30.IsChecked) { 30 } else { 7 }
    $since = (Get-Date).AddDays(-$days)
    $log = if ($EvLSys.IsChecked) { 'System' } elseif ($EvLApp.IsChecked) { 'Application' } else { '' }
    $crit = [bool]$EvCrit.IsChecked; $errs = [bool]$EvErr.IsChecked; $hide = [bool]$EvHide.IsChecked
    $f = @($script:EvAll | Where-Object {
        $_.Time -ge $since -and (-not $log -or $_.Log -eq $log) -and
        (($_.Level -eq 1 -and $crit) -or ($_.Level -ne 1 -and $errs)) -and
        (-not $hide -or $_.D.S -ne 'baixa')
    })
    $counts = @{}; foreach ($x in $f) { $counts[$x.Key] = 1 + [int]$counts[$x.Key] }
    $script:EvCounts = $counts; $script:EvDays = $days

    $nCrit = @($f | Where-Object Level -eq 1).Count
    $nAlta = @($f | Where-Object { $_.D.S -eq 'alta' } | ForEach-Object Key | Select-Object -Unique).Count
    $parts = @("$nCrit crítico$(if ($nCrit -ne 1) { 's' })", "$($f.Count - $nCrit) erro$(if (($f.Count - $nCrit) -ne 1) { 's' })")
    if ($nAlta) { $parts += "$nAlta pede$(if ($nAlta -ne 1) { 'm' }) atenção" }
    $EvCount.Text = $parts -join ' · '

    $list = if ($EvGroup.IsChecked) {
        $seen = @{}
        $first = foreach ($x in $f) { if (-not $seen.ContainsKey($x.Key)) { $seen[$x.Key] = 1; $x } }
        @($first | Sort-Object @{ Expression = { $SevRank[[string]$_.D.S] } }, @{ Expression = { $_.Time }; Descending = $true })
    } else { $f }

    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($x in $list) {
        $r = New-Object HaycanOptimizer.EvRow
        if ($x.Level -eq 1) { $r.Glyph = [string][char]0xEA39; $r.GlyphFg = '#F87171'; $r.GlyphBg = '#33181C' }
        else { $r.Glyph = [string][char]0xE7BA; $r.GlyphFg = '#F5B451'; $r.GlyphBg = '#30240F' }
        $r.Title = $x.D.T
        $lv = if ($x.Level -eq 1) { 'Crítico' } else { 'Erro' }
        $lg = if ($x.Log -eq 'System') { 'Sistema' } else { 'Aplicativos' }
        $r.Meta = "$lv · $($x.Prov -replace '^Microsoft-Windows-', '') · ID $($x.Id) · $lg"
        $r.When = Format-EvTime $x.Time
        $sv = $SevStyle[[string]$x.D.S]
        if ($sv) { $r.SevText = $sv[0]; $r.SevBg = $sv[1]; $r.SevFg = $sv[2]; $r.SevVis = 'Visible' } else { $r.SevVis = 'Collapsed'; $r.SevBg = '#000000'; $r.SevFg = '#000000' }
        $n = [int]$counts[$x.Key]
        if ($EvGroup.IsChecked -and $n -gt 1) { $r.CountText = "$n vezes"; $r.CountVis = 'Visible' } else { $r.CountText = ''; $r.CountVis = 'Collapsed' }
        $r.Data = $x
        $rows.Add($r)
    }
    $EvList.ItemsSource = $rows
    Show-EvDetail $null
    if ($rows.Count -eq 0) {
        $txt = if ($script:EvAll.Count -eq 0) { 'Nenhum erro ou evento crítico nos últimos 30 dias.' }
               else { "Nenhum evento com esses filtros nos últimos $(if ($days -eq 1) { '24 horas' } else { "$days dias" })." }
        Set-EvEmpty $txt 'ok'
    } else { Set-EvEmpty '' }
}

function Show-EvDetail($row) {
    if (-not $row) { $EvInfo.Visibility = 'Collapsed'; $EvNoSel.Visibility = 'Visible'; $script:EvSel = $null; return }
    $x = $row.Data; $d = $x.D; $script:EvSel = $x
    $EvNoSel.Visibility = 'Collapsed'; $EvInfo.Visibility = 'Visible'; $EvInfo.ScrollToTop()
    $EvTitle.Text = $d.T
    $sv = $SevStyle[[string]$d.S]
    if ($sv) { $EvSev.Visibility = 'Visible'; $EvSevText.Text = $sv[0]; $EvSev.Background = $sv[1]; $EvSevText.Foreground = $sv[2] } else { $EvSev.Visibility = 'Collapsed' }
    $lv = if ($x.Level -eq 1) { 'Crítico' } else { 'Erro' }
    $lg = if ($x.Log -eq 'System') { 'Sistema' } else { 'Aplicativos' }
    $n = [int]$script:EvCounts[$x.Key]
    $per = if ($script:EvDays -eq 1) { 'nas últimas 24 horas' } else { "nos últimos $($script:EvDays) dias" }
    $vez = if ($n -gt 1) { " · aconteceu $n vezes $per" } else { '' }
    $EvMeta.Text = "$lv · $($x.Prov) · ID $($x.Id) · $lg · $($x.Time.ToString('dd/MM/yyyy HH:mm:ss'))$vez"
    $EvCause.Text = $d.C; $EvFix.Text = $d.F
    $clue = Get-EvClue $x
    if ($clue) { $EvClue.Visibility = 'Visible'; $EvClueText.Text = $clue } else { $EvClue.Visibility = 'Collapsed' }
    $msg = ([string]$x.Msg).Trim()
    if (-not $msg) { $msg = "(O Windows não tem descrição para este evento. Dados registrados:)`r`n" + ((@($x.Args) | Where-Object { $_ }) -join "`r`n") }
    $EvMsg.Text = $msg; $EvMsg.Visibility = 'Collapsed'; $EvMsgBtnText.Text = 'Mensagem original'
}

$EvList.Add_SelectionChanged({ Show-EvDetail $EvList.SelectedItem })
$EvMsgBtn.Add_Click({
    if ($EvMsg.Visibility -eq 'Visible') { $EvMsg.Visibility = 'Collapsed'; $EvMsgBtnText.Text = 'Mensagem original' }
    else { $EvMsg.Visibility = 'Visible'; $EvMsgBtnText.Text = 'Esconder mensagem'; $EvMsg.UpdateLayout(); $EvMsg.BringIntoView() }
})
$EvSearchBtn.Add_Click({
    if (-not $script:EvSel) { return }
    Start-AsUser ('https://www.google.com/search?q=' + [uri]::EscapeDataString($script:EvSel.D.Q))
})
$EvRefreshBtn.Add_Click({ Start-EvLoad })
foreach ($c in $EvP1, $EvP7, $EvP30, $EvLAll, $EvLSys, $EvLApp) { $c.Add_Checked({ Update-EvList }) }
foreach ($c in $EvCrit, $EvErr, $EvGroup, $EvHide) { $c.Add_Checked({ Update-EvList }); $c.Add_Unchecked({ Update-EvList }) }
$NavEvents.Add_Checked({ if ($null -eq $script:EvAll -and -not $script:EvPs) { Start-EvLoad } })

# ---------------------------------------------------------------- aba Benchmark (motor, métricas e gráfico em lib\Benchmark.cs)
$BmDir = Join-Path $env:LOCALAPPDATA 'HaycanOptimizer\benchmarks'
$BmMap = '3240880604'   # CS2 FPS BENCHMARK DUST2, na Oficina Steam
$BmWarmups = 1; $BmLoad = 10; $BmSeconds = 105   # aquecimento, carregamento e gravação (o mapa dura de 105 a 107 s)
$BmPmUrl = 'https://github.com/GameTechDev/PresentMon/releases/download/v2.6.0/PresentMon-2.6.0-x64.exe'
$BmPmSha = 'b2a706bc6ad475749e3b7e3409263aa1e6906d45bdcf993f6dbc0f660188f1af'
$BmPt  = [Globalization.CultureInfo]::GetCultureInfo('pt-BR')
$BmColors = '#4F8CFF', '#E0762F', '#1FA98A', '#9B59D0'   # uma cor fixa por resultado comparado (até 4)
# Good: 1 = maior é melhor, -1 = menor é melhor, 0 = depende do caso
$BmMetrics = @(
    @{ Key = 'AvgFps';     Label = 'FPS médio';       Fmt = '{0:N1}';    Good = 1;  Tip = 'Quadros gravados divididos pelo tempo total.' }
    @{ Key = 'Low1';       Label = '1% low';          Fmt = '{0:N1}';    Good = 1;  Tip = 'Média de FPS do 1% de quadros mais lentos.' }
    @{ Key = 'PcLat';      Label = 'Latência do PC';  Fmt = '{0:N2} ms'; Good = -1; Tip = 'Do PC receber o comando do mouse ou teclado até o quadro ir para o monitor.' }
    @{ Key = 'StutterPct'; Label = 'Stuttering time'; Fmt = '{0:N2}%';   Good = -1; Tip = 'Parte do tempo gasta em quadros 2,5 vezes mais lentos que a média móvel.' }
    @{ Key = 'GpuWait';    Label = 'GPU wait';        Fmt = '{0:N2} ms'; Good = 0;  Tip = 'Tempo que a GPU ficou parada no meio de um quadro, por quadro.' }
    @{ Key = 'GpuBusy';    Label = 'GPU busy';        Fmt = '{0:N2} ms'; Good = -1; Tip = 'Tempo que a GPU trabalhou em cada quadro.' }
    @{ Key = 'GpuLat';     Label = 'GPU latency';     Fmt = '{0:N2} ms'; Good = 0;  Tip = 'Do começo do quadro na CPU até a GPU começar a trabalhar nele.' }
    @{ Key = 'MaxFrame';   Label = 'Pior quadro';     Fmt = '{0:N1} ms'; Good = -1; Tip = 'O frame time mais alto da gravação.' }
)
$script:BmRun   = $null                             # BenchRunner em andamento
$script:BmCards = @{}                               # id -> @{ Meta; Card; Slot; Check; Open; Title; Arrow }
$script:BmCmp   = New-Object Collections.ArrayList  # @{ Id; Color }, na ordem em que foram marcados
$script:BmReady = $false

function Format-Bm([string]$Fmt, $Value) { if ($null -eq $Value) { '–' } else { [string]::Format($BmPt, $Fmt, [double]$Value) } }
function Format-BmTime([double]$Seconds) {
    $m = [Math]::Floor($Seconds / 60); $s = [int][Math]::Floor($Seconds % 60)
    if ($m) { '{0} min {1:00} s' -f $m, $s } else { "$s s" }
}
# PowerShell 5.1 não lê NaN de volta do JSON: sem medida vira null
function ConvertTo-BmTable($M) {
    $h = [ordered]@{ Frames = $M.Frames; Seconds = [Math]::Round($M.Seconds, 2) }
    foreach ($k in 'AvgFps', 'Low1', 'PcLat', 'StutterPct', 'StutterSec', 'GpuWait', 'GpuBusy', 'GpuLat', 'CpuBusy', 'MaxFrame') {
        $h[$k] = $(if ([double]::IsNaN($M.$k)) { $null } else { [Math]::Round($M.$k, 4) })
    }
    [pscustomobject]$h
}
function Save-BmMeta($Meta) {
    [IO.File]::WriteAllText((Join-Path $BmDir "$($Meta.Id).json"), ($Meta | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
}
function Add-BmResult($Runs, [string]$Name, [datetime]$Date, [hashtable]$Extra) {
    New-Item -ItemType Directory -Force -Path $BmDir | Out-Null
    $id = '{0:yyyyMMdd-HHmmss}-{1}' -f $Date, [guid]::NewGuid().ToString('N').Substring(0, 6)
    $meta = [ordered]@{ Id = $id; Name = $Name; Date = $Date.ToString('s')
        Total = ConvertTo-BmTable ([HaycanOptimizer.Bench]::Compute($Runs))
        Runs = @(foreach ($r in $Runs) { ConvertTo-BmTable ([HaycanOptimizer.Bench]::Compute(@($r))) }) }
    foreach ($k in $Extra.Keys) { $meta[$k] = $Extra[$k] }
    $meta = [pscustomobject]$meta
    [HaycanOptimizer.Bench]::Save((Join-Path $BmDir "$id.dat"), $Runs)
    Save-BmMeta $meta
    $meta
}
# O vírgula no retorno impede o PowerShell de desmontar a lista de uma run só
function Read-BmRuns([string]$Id) { , [HaycanOptimizer.Bench]::Load((Join-Path $BmDir "$Id.dat")) }

# ---- Gráfico com escolha da run, corte de picos e zoom. Usado no resultado aberto e na comparação
function New-BmChart($Items) {   # Items: @{ Name; Color; Runs }
    $wrap = New-Object Windows.Controls.StackPanel
    $bar = New-Object Windows.Controls.DockPanel; $bar.Margin = '0,16,0,4'
    $right = New-Object Windows.Controls.StackPanel; $right.Orientation = 'Horizontal'; $right.VerticalAlignment = 'Top'
    [Windows.Controls.DockPanel]::SetDock($right, 'Right')
    $chart = New-Object HaycanOptimizer.FrameChart
    $chart.Height = 260; $chart.Font = $UiFont
    [Windows.Automation.AutomationProperties]::SetName($chart, 'Gráfico do frame time em milissegundos')

    $reset = New-Object Windows.Controls.Button
    $reset.Style = $win.FindResource('Btn'); $reset.Content = 'Ver tudo'; $reset.Padding = '12,6'; $reset.FontSize = 12; $reset.Margin = '0,0,8,8'; $reset.Visibility = 'Hidden'
    $reset.Tag = $chart; $reset.Add_Click({ param($s) $s.Tag.ResetZoom() })
    $chart.Tag = $reset
    $chart.Add_ViewChanged({ param($s) $s.Tag.Visibility = $(if ($s.Zoomed) { 'Visible' } else { 'Hidden' }) })
    [void]$right.Children.Add($reset)
    $clipBox = New-Object Windows.Controls.Border; $clipBox.Style = $win.FindResource('SegBox'); $clipBox.Margin = '0,0,0,8'
    $clip = New-Object Windows.Controls.CheckBox
    $clip.Style = $win.FindResource('Chip'); $clip.Tag = '#4F8CFF'; $clip.Content = 'Cortar picos'
    $clip.ToolTip = 'Limita a escala a 3 vezes a média, para ver melhor a linha quando há um pico muito alto'
    $clip.DataContext = $chart
    $clip.Add_Click({ param($s) $s.DataContext.ClipPeaks = [bool]$s.IsChecked; $s.DataContext.InvalidateVisual() })
    $clipBox.Child = $clip; [void]$right.Children.Add($clipBox)
    [void]$bar.Children.Add($right)

    $max = ($Items | ForEach-Object { $_.Runs.Count } | Measure-Object -Maximum).Maximum
    $segs = New-Object Windows.Controls.WrapPanel
    if ($max -gt 1) {
        $grp = 'bm' + [guid]::NewGuid().ToString('N')
        foreach ($n in 0..$max) {
            $rb = New-Object Windows.Controls.RadioButton
            $rb.Style = $win.FindResource('Seg'); $rb.GroupName = $grp; $rb.Content = $(if ($n) { "Run $n" } else { 'Todas as runs' })
            $rb.IsChecked = -not $n; $rb.Tag = @{ Chart = $chart; Items = $Items; Run = $n }
            $rb.Add_Checked({ param($s) Set-BmChartRun $s.Tag.Chart $s.Tag.Items $s.Tag.Run })
            [void]$segs.Children.Add($rb)
        }
        $box = New-Object Windows.Controls.Border; $box.Style = $win.FindResource('SegBox'); $box.HorizontalAlignment = 'Left'; $box.Child = $segs
        [void]$bar.Children.Add($box)
    } else {
        $t = New-Text 'Frame time' 13 '#F5F5F5' 'SemiBold'; $t.VerticalAlignment = 'Center'; [void]$bar.Children.Add($t)
    }
    [void]$wrap.Children.Add($bar)
    [void]$wrap.Children.Add($chart)
    $foot = if ($Items.Count -gt 1) { 'Frame time em ms (menor é melhor). Linha cheia: média móvel de 0,5 s; ao fundo: cada quadro.' }
            else { 'Frame time em ms (menor é melhor). Azul: cada quadro; branco: média móvel de 0,5 s.' }
    $ft = New-Text "$foot Arraste para ampliar um trecho; dois cliques voltam ao normal." 11.5 '#858585'; $ft.Margin = '2,8,0,0'
    [void]$wrap.Children.Add($ft)
    Set-BmChartRun $chart $Items 0
    $wrap
}
# Run 0 = todas coladas. Cada run ocupa o mesmo espaço em todos os resultados, para o trajeto do mapa ficar alinhado
function Set-BmChartRun($Chart, $Items, [int]$Run) {
    $max = ($Items | ForEach-Object { $_.Runs.Count } | Measure-Object -Maximum).Maximum
    $idx = if ($Run) { @($Run - 1) } else { @(0..($max - 1)) }
    [double[]]$slots = foreach ($i in $idx) { ($Items | ForEach-Object { if ($i -lt $_.Runs.Count) { $_.Runs[$i].Seconds } } | Measure-Object -Maximum).Maximum + 0.01 }
    [HaycanOptimizer.ChartSeries[]]$series = foreach ($it in $Items) {
        [HaycanOptimizer.BenchRun[]]$sel = foreach ($i in $idx) { if ($i -lt $it.Runs.Count) { $it.Runs[$i] } }
        if ($sel) { New-Object HaycanOptimizer.ChartSeries -ArgumentList $it.Name, $it.Color, $sel, $slots }
    }
    $Chart.SetData($series, $slots, $(if ($Run) { $Run } else { 1 }))
}

# ---- Tabela: primeira coluna com os nomes, demais alinhadas à direita. Células: texto ou @{ Text; Color; Bold; Sub; SubColor; Dot }
function New-BmTable($Head, $Rows) {
    $g = New-Object Windows.Controls.Grid; $g.Margin = '0,16,0,0'
    for ($c = 0; $c -lt $Head.Count; $c++) {
        $cd = New-Object Windows.Controls.ColumnDefinition
        $cd.Width = New-Object Windows.GridLength -ArgumentList $(if ($c) { 1 } else { 1.25 }), ([Windows.GridUnitType]::Star); $g.ColumnDefinitions.Add($cd)
    }
    $r = 0
    foreach ($row in (, $Head) + $Rows) {
        $rd = New-Object Windows.Controls.RowDefinition; $rd.Height = 'Auto'; $g.RowDefinitions.Add($rd)
        $line = New-Object Windows.Controls.Border; $line.BorderBrush = '#222222'; $line.BorderThickness = $(if ($r) { '0,1,0,0' } else { '0' })
        [Windows.Controls.Grid]::SetRow($line, $r); [Windows.Controls.Grid]::SetColumnSpan($line, $Head.Count); [void]$g.Children.Add($line)
        for ($c = 0; $c -lt $row.Count; $c++) {
            $v = $row[$c]; if ($v -isnot [hashtable]) { $v = @{ Text = [string]$v } }
            $sp = New-Object Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'; $sp.Margin = '0,7,6,7'
            $sp.HorizontalAlignment = $(if ($c) { 'Right' } else { 'Left' })
            if ($v.Dot) {
                $d = New-Object Windows.Controls.Border; $d.Width = 10; $d.Height = 10; $d.CornerRadius = 3; $d.Background = $v.Dot; $d.Margin = '0,0,7,0'; $d.VerticalAlignment = 'Center'
                [void]$sp.Children.Add($d)
            }
            $color = if ($v.Color) { $v.Color } elseif (-not $r) { '#858585' } elseif ($c) { '#F5F5F5' } else { '#AFAFAF' }
            $t = New-Text $v.Text $(if ($r) { 12.5 } else { 11.5 }) $color $(if ($v.Bold -or -not $r) { 'SemiBold' } else { 'Normal' })
            $t.TextWrapping = 'NoWrap'; $t.TextTrimming = 'CharacterEllipsis'; if ($v.Tip) { $t.ToolTip = $v.Tip }; if ($v.Dot) { $t.MaxWidth = 130 }
            [void]$sp.Children.Add($t)
            if ($v.Sub) { $s = New-Text $v.Sub 11.5 $v.SubColor 'SemiBold'; $s.Margin = '8,0,0,0'; $s.VerticalAlignment = 'Center'; [void]$sp.Children.Add($s) }
            [Windows.Controls.Grid]::SetRow($sp, $r); [Windows.Controls.Grid]::SetColumn($sp, $c); [void]$g.Children.Add($sp)
        }
        $r++
    }
    $g
}

# ---- Resultado aberto: nome, métricas, gráfico e cada run
function Open-BmDetail($Ui) {
    $m = $Ui.Meta
    $sp = New-Object Windows.Controls.StackPanel; $sp.Margin = '0,14,0,2'
    try { $runs = Read-BmRuns $m.Id } catch {
        [void]$sp.Children.Add((New-Text "Não foi possível abrir os quadros deste resultado: $($_.Exception.Message)" 12 '#F5B451'))
        $runs = $null
    }

    $tiles = New-Object Windows.Controls.Primitives.UniformGrid; $tiles.Columns = 4; $tiles.Margin = '0,0,-8,0'
    foreach ($d in $BmMetrics) {
        $b = New-Object Windows.Controls.Border; $b.Background = '#1A1A1A'; $b.CornerRadius = 10; $b.Padding = '14,10'; $b.Margin = '0,0,8,8'; $b.ToolTip = $d.Tip
        $s = New-Object Windows.Controls.StackPanel
        [void]$s.Children.Add((New-Text $d.Label 12 '#929292'))
        $v = New-Text (Format-Bm $d.Fmt $m.Total.($d.Key)) 20 '#F5F5F5' 'Bold'; $v.Margin = '0,3,0,0'; $v.TextWrapping = 'NoWrap'
        [void]$s.Children.Add($v); $b.Child = $s; [void]$tiles.Children.Add($b)
    }
    [void]$sp.Children.Add($tiles)
    foreach ($w in @($m.Warnings | Where-Object { $_ })) { $n = New-Text $w 12 '#F5B451'; $n.Margin = '0,4,0,0'; [void]$sp.Children.Add($n) }

    if ($runs) { [void]$sp.Children.Add((New-BmChart @(@{ Name = 'Frame time'; Color = $BmColors[0]; Runs = $runs }))) }

    $all = @($m.Runs)
    if ($all.Count -gt 1) {
        $cols = @($BmMetrics | Where-Object { $_.Key -ne 'MaxFrame' })
        $rows = @(for ($i = 0; $i -lt $all.Count; $i++) { , (@("Run $($i + 1)") + @($cols | ForEach-Object { Format-Bm $_.Fmt $all[$i].($_.Key) })) })
        $rows += , (@(@{ Text = 'Runs juntas'; Color = '#F5F5F5'; Bold = $true }) + @($cols | ForEach-Object { @{ Text = Format-Bm $_.Fmt $m.Total.($_.Key); Bold = $true } }))
        [void]$sp.Children.Add((New-BmTable (@('') + @($cols | ForEach-Object { @{ Text = $_.Label; Tip = $_.Tip } })) $rows))
    }

    $foot = New-Object Windows.Controls.DockPanel; $foot.Margin = '0,16,0,0'
    $del = New-Object Windows.Controls.Button; $del.Style = $win.FindResource('Btn'); $del.Content = 'Apagar'; $del.Padding = '14,7'; $del.FontSize = 12; $del.Tag = $m.Id
    [Windows.Controls.DockPanel]::SetDock($del, 'Right'); $del.Add_Click({ param($s) Remove-BmResult $s.Tag })
    [void]$foot.Children.Add($del)
    $lb = New-Text 'Nome' 12 '#929292'; $lb.VerticalAlignment = 'Center'; $lb.Margin = '0,0,10,0'; [void]$foot.Children.Add($lb)
    $box = New-BmTextBox $m.Name 280; $box.Tag = $m.Id; $box.HorizontalAlignment = 'Left'
    [Windows.Automation.AutomationProperties]::SetName($box, 'Nome do resultado')
    $box.Add_LostKeyboardFocus({ param($s) Rename-BmResult $s.Tag $s.Text })
    $box.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Return') { Rename-BmResult $s.Tag $s.Text } })
    [void]$foot.Children.Add($box)
    [void]$sp.Children.Add($foot)
    $Ui.Slot.Child = $sp; $Ui.Open = $true; $Ui.Arrow.Text = [string][char]0xE70E
}
function Close-BmDetail($Ui) { $Ui.Slot.Child = $null; $Ui.Open = $false; $Ui.Arrow.Text = [string][char]0xE70D }
function Switch-BmDetail([string]$Id) {
    $ui = $script:BmCards[$Id]; $open = $ui.Open
    foreach ($u in $script:BmCards.Values) { if ($u.Open) { Close-BmDetail $u } }   # um aberto por vez
    if (-not $open) { Open-BmDetail $ui }
}
function Rename-BmResult([string]$Id, [string]$Name) {
    $ui = $script:BmCards[$Id]; $Name = $Name.Trim()
    if (-not $ui -or -not $Name -or $Name -eq $ui.Meta.Name) { return }
    $ui.Meta.Name = $Name; $ui.Title.Text = $Name
    try { Save-BmMeta $ui.Meta } catch { Write-Log "Aviso: não consegui salvar o nome do benchmark: $($_.Exception.Message)" }
    Update-BmCompare
}
function Remove-BmResult([string]$Id) {
    $ui = $script:BmCards[$Id]
    if ((Show-Message "Apagar o resultado `"$($ui.Meta.Name)`"? Não dá para desfazer." 'Benchmark' 'YesNo' 'Warning') -ne 'Yes') { return }
    try { foreach ($x in 'json', 'dat') { $f = Join-Path $BmDir "$Id.$x"; if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } } }
    catch { [void](Show-Message "Não foi possível apagar: $($_.Exception.Message)" 'Benchmark' 'OK' 'Error'); return }
    $ui.Check.IsChecked = $false   # também sai da comparação
    $BmList.Children.Remove($ui.Card); $script:BmCards.Remove($Id)
    Update-BmListSub
}
function New-BmTextBox([string]$Text, [double]$Width) {
    $t = New-Object Windows.Controls.TextBox
    $t.Text = $Text; $t.Width = $Width; $t.Height = 34; $t.Padding = '8,0'; $t.VerticalContentAlignment = 'Center'; $t.MaxLength = 60
    $t.Background = '#111111'; $t.BorderBrush = '#2E2E2E'; $t.Foreground = '#F5F5F5'; $t.CaretBrush = '#F5F5F5'
    $t
}

# ---- Lista
function Add-BmCard($Meta) {
    $card = New-Object Windows.Controls.Border; $card.Style = $win.FindResource('Card'); $card.Margin = '0,0,0,8'
    $sp = New-Object Windows.Controls.StackPanel
    $g = New-Object Windows.Controls.Grid; $g.Background = 'Transparent'; $g.Cursor = 'Hand'; $g.Tag = $Meta.Id
    foreach ($w in '*', 'Auto', 'Auto', 'Auto', 'Auto') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = $w; $g.ColumnDefinitions.Add($cd) }
    $tx = New-Object Windows.Controls.StackPanel; $tx.VerticalAlignment = 'Center'
    $title = New-Text $Meta.Name 14 '#F5F5F5' 'SemiBold'; $title.TextWrapping = 'NoWrap'; $title.TextTrimming = 'CharacterEllipsis'
    $n = @($Meta.Runs).Count
    $parts = @(([datetime]$Meta.Date).ToString('dd/MM/yyyy HH:mm'); $(if ($n -eq 1) { '1 run' } else { "$n runs" }); $Meta.Gpu) | Where-Object { $_ }
    $sub = New-Text ($parts -join '  ·  ') 12 '#858585'; $sub.Margin = '0,3,0,0'; $sub.TextWrapping = 'NoWrap'; $sub.TextTrimming = 'CharacterEllipsis'
    [void]$tx.Children.Add($title); [void]$tx.Children.Add($sub); [void]$g.Children.Add($tx)
    $c = 1
    foreach ($d in $BmMetrics[0], $BmMetrics[1]) {
        $v = New-Object Windows.Controls.StackPanel; $v.Margin = '24,0,0,0'; $v.MinWidth = 62; $v.VerticalAlignment = 'Center'
        $a = New-Text (Format-Bm $d.Fmt $Meta.Total.($d.Key)) 16 '#F5F5F5' 'Bold'; $a.HorizontalAlignment = 'Right'
        $b = New-Text $d.Label 11 '#858585'; $b.HorizontalAlignment = 'Right'
        [void]$v.Children.Add($a); [void]$v.Children.Add($b); [Windows.Controls.Grid]::SetColumn($v, $c++); [void]$g.Children.Add($v)
    }
    $box = New-Object Windows.Controls.Border; $box.Style = $win.FindResource('SegBox'); $box.Margin = '24,0,0,0'; $box.VerticalAlignment = 'Center'
    $cb = New-Object Windows.Controls.CheckBox; $cb.Style = $win.FindResource('Chip'); $cb.Content = 'Comparar'; $cb.Tag = $BmColors[0]; $cb.DataContext = $Meta.Id
    $cb.Add_Checked({ param($s) Set-BmCompare $s $true }); $cb.Add_Unchecked({ param($s) Set-BmCompare $s $false })
    $box.Child = $cb; [Windows.Controls.Grid]::SetColumn($box, 3); [void]$g.Children.Add($box)
    $arrow = New-Object Windows.Controls.TextBlock; $arrow.Text = [string][char]0xE70D; $arrow.FontFamily = 'Segoe Fluent Icons, Segoe MDL2 Assets'; $arrow.FontSize = 11
    $arrow.Foreground = '#858585'; $arrow.VerticalAlignment = 'Center'; $arrow.Margin = '16,0,0,0'; [Windows.Controls.Grid]::SetColumn($arrow, 4); [void]$g.Children.Add($arrow)
    $g.Add_MouseLeftButtonUp({ param($s, $e) $e.Handled = $true; Switch-BmDetail $s.Tag })
    $slot = New-Object Windows.Controls.Border
    [void]$sp.Children.Add($g); [void]$sp.Children.Add($slot); $card.Child = $sp
    $BmList.Children.Insert(0, $card)
    $script:BmCards[$Meta.Id] = @{ Meta = $Meta; Card = $card; Slot = $slot; Check = $cb; Open = $false; Title = $title; Arrow = $arrow }
}
function Update-BmListSub {
    $n = $script:BmCards.Count
    $BmListSub.Text = if (-not $n) { 'Nenhum resultado ainda. Inicie um benchmark para começar.' } else { 'Clique em um resultado para ver o gráfico. Marque dois ou mais em Comparar.' }
}

# ---- Comparação (até 4). O primeiro marcado é a referência das diferenças
function Set-BmCompare($Check, [bool]$On) {
    $id = $Check.DataContext
    if ($On) {
        $free = @($BmColors | Where-Object { @($script:BmCmp | ForEach-Object { $_.Color }) -notcontains $_ })
        if (-not $free.Count) { $Check.IsChecked = $false; [void](Show-Message 'Dá para comparar até 4 resultados por vez. Desmarque um deles primeiro.' 'Benchmark'); return }
        $Check.Tag = $free[0]; [void]$script:BmCmp.Add(@{ Id = $id; Color = $free[0] })
    } else {
        $x = @($script:BmCmp | Where-Object { $_.Id -eq $id })
        if (-not $x.Count) { return }
        $script:BmCmp.Remove($x[0])
    }
    Update-BmCompare
}
function Update-BmCompare {
    $BmCompare.Child = $null
    if ($script:BmCmp.Count -lt 2) { $BmCompare.Visibility = 'Collapsed'; return }
    $sp = New-Object Windows.Controls.StackPanel
    try {
        $items = @(foreach ($c in $script:BmCmp) { $m = $script:BmCards[$c.Id].Meta; @{ Name = $m.Name; Color = $c.Color; Meta = $m; Runs = (Read-BmRuns $c.Id) } })
        $dp = New-Object Windows.Controls.DockPanel
        $clr = New-Object Windows.Controls.Button; $clr.Style = $win.FindResource('Btn'); $clr.Content = 'Limpar'; $clr.Padding = '12,6'; $clr.FontSize = 12
        $clr.Add_Click({ foreach ($c in @($script:BmCmp)) { $script:BmCards[$c.Id].Check.IsChecked = $false } })
        [Windows.Controls.DockPanel]::SetDock($clr, 'Right'); [void]$dp.Children.Add($clr)
        $tt = New-Object Windows.Controls.StackPanel
        [void]$tt.Children.Add((New-Text 'Comparação' 17 '#F5F5F5' 'SemiBold'))
        $s = New-Text "Diferenças em relação a `"$($items[0].Name)`"." 12 '#929292'; $s.Margin = '0,2,0,0'; [void]$tt.Children.Add($s)
        [void]$dp.Children.Add($tt); [void]$sp.Children.Add($dp)

        # Barras de FPS médio e 1% low, na mesma escala
        $top = ($items | ForEach-Object { $_.Meta.Total.AvgFps } | Measure-Object -Maximum).Maximum
        foreach ($d in $BmMetrics[0], $BmMetrics[1]) {
            $h = New-Text $d.Label 12 '#929292' 'SemiBold'; $h.Margin = '0,14,0,4'; [void]$sp.Children.Add($h)
            foreach ($it in $items) {
                $g = New-Object Windows.Controls.Grid; $g.Margin = '0,0,0,4'
                $v = [double]$it.Meta.Total.($d.Key)
                foreach ($w in @(170, 'Pixel'), @([Math]::Max(0.001, $v), 'Star'), @([Math]::Max(0, $top - $v), 'Star'), @(64, 'Pixel')) {
                    $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = New-Object Windows.GridLength -ArgumentList $w[0], ([Windows.GridUnitType]$w[1]); $g.ColumnDefinitions.Add($cd)
                }
                $nm = New-Text $it.Name 12 '#CECECE'; $nm.TextWrapping = 'NoWrap'; $nm.TextTrimming = 'CharacterEllipsis'; $nm.Margin = '0,0,12,0'; $nm.VerticalAlignment = 'Center'; [void]$g.Children.Add($nm)
                $b = New-Object Windows.Controls.Border; $b.Height = 16; $b.CornerRadius = '0,4,4,0'; $b.Background = $it.Color; [Windows.Controls.Grid]::SetColumn($b, 1); [void]$g.Children.Add($b)
                $vt = New-Text (Format-Bm $d.Fmt $v) 12.5 '#F5F5F5' 'SemiBold'; $vt.Margin = '8,0,-60,0'; $vt.TextWrapping = 'NoWrap'; $vt.VerticalAlignment = 'Center'
                [Windows.Controls.Grid]::SetColumn($vt, 2); [Windows.Controls.Grid]::SetColumnSpan($vt, 2); [void]$g.Children.Add($vt)
                [void]$sp.Children.Add($g)
            }
        }

        $rows = @(foreach ($d in $BmMetrics) {
            $ref = $items[0].Meta.Total.($d.Key)
            $cells = @(@{ Text = $d.Label; Tip = $d.Tip })
            foreach ($it in $items) {
                $v = $it.Meta.Total.($d.Key); $cell = @{ Text = Format-Bm $d.Fmt $v }
                if ($it -ne $items[0] -and $null -ne $v -and $ref) {
                    $p = 100 * ($v - $ref) / $ref
                    $cell.Sub = [string]::Format($BmPt, '{0:+0.0;-0.0;0.0}%', $p)
                    # Abaixo de 1% costuma ser variação normal entre testes
                    $cell.SubColor = if (-not $d.Good -or [Math]::Abs($p) -lt 1) { '#929292' } elseif ($p * $d.Good -gt 0) { '#4ADE80' } else { '#F87171' }
                }
                $cells += $cell
            }
            , $cells
        })
        $head = @('') + @($items | ForEach-Object { @{ Text = $_.Name; Dot = $_.Color; Color = '#CECECE'; Tip = $_.Name } })
        [void]$sp.Children.Add((New-BmTable $head $rows))
        $n = New-Text 'Verde: melhor que a referência. Vermelho: pior. Cinza: diferença menor que 1% ou métrica que depende do caso.' 11.5 '#858585'; $n.Margin = '0,8,0,0'; [void]$sp.Children.Add($n)
        [void]$sp.Children.Add((New-BmChart $items))
    } catch { [void]$sp.Children.Add((New-Text "Não foi possível comparar: $($_.Exception.Message)" 12 '#F5B451')) }
    $BmCompare.Child = $sp
    # Aparece acima da lista: rola até ela quando abre
    if ($BmCompare.Visibility -ne 'Visible') { $BmCompare.Visibility = 'Visible'; $BmCompare.UpdateLayout(); $BmCompare.BringIntoView() }
}

function Get-BmDriver($Gpu) { if (-not $Gpu) { '' } elseif ($Gpu.Vendor -eq 'NVIDIA') { ConvertTo-NvidiaVersion $Gpu.DriverVersion } else { [string]$Gpu.DriverVersion } }
# ---- Configuração do teste (fica salva no config.json)
function New-BmField([string]$Caption) {
    $sp = New-Object Windows.Controls.StackPanel; $sp.Margin = '0,0,24,0'
    $t = New-Text $Caption 12 '#929292'; $t.Margin = '0,0,0,6'; [void]$sp.Children.Add($t)
    [void]$BmFields.Children.Add($sp)
    $sp
}
function Add-BmStepper([string]$Caption, [string]$Key, [int]$Min, [int]$Max, [int]$Step, [string]$Tip) {
    $sp = New-BmField $Caption; $sp.ToolTip = $Tip
    $row = New-Object Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'
    $box = New-BmTextBox ([string]$script:BmCfg.$Key) 54; $box.HorizontalContentAlignment = 'Center'; $box.MaxLength = 3; $box.Margin = '4,0'
    $box.Tag = @{ Key = $Key; Min = $Min; Max = $Max }
    [Windows.Automation.AutomationProperties]::SetName($box, $Caption)
    $box.Add_LostKeyboardFocus({ param($s) Set-BmNumber $s $s.Text })
    foreach ($d in (-$Step), $Step) {
        $b = New-Object Windows.Controls.Button; $b.Style = $win.FindResource('Btn'); $b.Width = 34; $b.Height = 34; $b.Padding = '0'; $b.Content = $(if ($d -lt 0) { [string][char]0x2212 } else { '+' }); $b.FontSize = 15
        [Windows.Automation.AutomationProperties]::SetName($b, "$(if ($d -lt 0) { 'Diminuir' } else { 'Aumentar' }): $Caption")
        $b.Tag = @{ Box = $box; Step = $d }
        $b.Add_Click({ param($s) $x = $s.Tag; $n = 0; [void][int]::TryParse($x.Box.Text, [ref]$n); Set-BmNumber $x.Box ($n + $x.Step) })
        if ($d -gt 0) { [void]$row.Children.Add($box) }
        [void]$row.Children.Add($b)
    }
    [void]$sp.Children.Add($row)
}
function Set-BmNumber($Box, $Value) {
    $o = $Box.Tag; $n = 0
    if (-not [int]::TryParse([string]$Value, [ref]$n)) { $n = [int]$script:BmCfg.($o.Key) }   # texto inválido: volta ao valor anterior
    $n = [Math]::Max($o.Min, [Math]::Min($o.Max, $n))
    $Box.Text = [string]$n
    if ($script:BmCfg.($o.Key) -ne $n) { $script:BmCfg.($o.Key) = $n; Save-BmConfig }
    Update-BmHint
}
function Save-BmConfig {
    $script:Config | Add-Member -NotePropertyName Bench -NotePropertyValue $script:BmCfg -Force
    try { Save-Config } catch { Write-Log "Aviso: não consegui salvar as opções do benchmark: $($_.Exception.Message)" }
}
function Update-BmHint {
    $t = ($BmWarmups + $script:BmCfg.Runs) * [HaycanOptimizer.BenchRunner]::CycleSeconds($BmLoad, $BmSeconds)
    $BmHint.Text = "Cerca de $(Format-BmTime $t), com uma run de aquecimento antes. Deixe o CS2 aberto no menu principal e não use o mouse nem o teclado durante o teste. O jogo fica sem som até o fim. F8 cancela."
}
function Initialize-Bench {
    if ($script:BmReady) { return }
    Add-Type -Path (Join-Path $Root 'lib\Benchmark.cs') -ReferencedAssemblies 'System.Web.Extensions', 'PresentationCore', 'PresentationFramework', 'WindowsBase', 'System.Xaml'
    $script:BmReady = $true
    $script:BmCfg = [pscustomobject]@{ Runs = 5 }
    $saved = $script:Config.Bench
    if ($saved) { foreach ($p in $saved.PSObject.Properties) { if ($script:BmCfg.PSObject.Properties[$p.Name] -and $null -ne $p.Value) { $script:BmCfg.($p.Name) = $p.Value } } }

    $sp = New-BmField 'Nome do teste (opcional)'; $script:BmName = New-BmTextBox '' 210; $script:BmName.ToolTip = 'Ex.: HAGS desligado. Ajuda a achar depois, na comparação'; [void]$sp.Children.Add($script:BmName)
    Add-BmStepper 'Runs gravadas' 'Runs' 1 30 1 'Todas entram juntas na média'
    Update-BmHint

    if (Test-Path -LiteralPath $BmDir) {
        $metas = foreach ($f in Get-ChildItem -LiteralPath $BmDir -Filter '*.json' -File) {
            try { $m = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json; if ($m.Id -eq $f.BaseName -and $m.Total) { $m } }
            catch { Write-Log "Aviso: benchmark $($f.Name) ilegível: $($_.Exception.Message)" }
        }
        foreach ($m in @($metas | Sort-Object Date)) { Add-BmCard $m }
    }
    Update-BmListSub
}
$NavBench.Add_Checked({
    try { Initialize-Bench } catch { $BmStartBtn.IsEnabled = $false; $BmListSub.Text = "A aba não abriu: $($_.Exception.Message)"; Write-Log "ERRO no benchmark: $($_.Exception.Message)" }
})

# ---- Execução
# O próprio Haycan não pode atrapalhar a medição: os contadores de uso param durante o teste
function Set-BmQuiet([bool]$On) {
    if ($On) { [HaycanOptimizer.PcStats]::Stop(); $statTimer.Stop() }
    else { [HaycanOptimizer.PcStats]::Start(); $statTimer.Start() }
}
# Nome do anticheat de terceiros aberto, ou nada
function Get-BmAnticheat {
    $names = @{ faceitclient = 'FACEIT Anti-Cheat'; GCAC = 'Gamers Club Anti-Cheat' }
    foreach ($n in $names.Keys) { $p = [Diagnostics.Process]::GetProcessesByName($n); if ($p.Count) { $p | ForEach-Object { $_.Dispose() }; return $names[$n] } }
}
# ---- Console do CS2: a tecla e a opção ficam gravadas no perfil da Steam, então ninguém precisa informar
# Pasta do perfil: a conta aberta na Steam ou, com ela fechada, a usada por último no CS2
function Find-BmUserCfg {
    $k = Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue
    if (-not $k.SteamPath) { return $null }
    $u = Join-Path $k.SteamPath 'userdata'
    $id = (Get-ItemProperty 'HKCU:\Software\Valve\Steam\ActiveProcess' -ErrorAction SilentlyContinue).ActiveUser
    if ($id) { return (Join-Path $u "$([BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$id), 0))\730\local\cfg") }
    $f = @(Get-Item -Path (Join-Path $u '*\730\local\cfg\cs2_user_convars_0_slot0.vcfg') -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)[0]
    if ($f) { $f.DirectoryName }
}
# Lê e grava byte a byte (Latin-1): nada além da linha alterada muda no arquivo
$BmRaw = [Text.Encoding]::GetEncoding(28591)
function Read-BmBinds([string]$File) {
    $h = @{}
    if (Test-Path -LiteralPath $File) {
        $t = [regex]::Match([IO.File]::ReadAllText($File, $BmRaw), '"bindings"\s*\{([^{}]*)').Groups[1].Value
        foreach ($m in [regex]::Matches($t, '(?m)^\s*"([^"\r\n]+)"\s*"([^"\r\n]*)"')) { $h[$m.Groups[1].Value] = $m.Groups[2].Value }
    }
    $h
}
# Ok = console ativado e com uma tecla que dá para enviar. O arquivo do perfil só tem o que difere do padrão do jogo
function Get-BmConsole([string]$Dir, [string]$GameCfg) {
    $r = @{ Dir = $Dir; Found = $false; Enabled = $false; Vk = 0; Free = ''; Ok = $false }
    if (-not $Dir) { return $r }
    $cv = Join-Path $Dir 'cs2_user_convars_0_slot0.vcfg'; $ky = Join-Path $Dir 'cs2_user_keys_0_slot0.vcfg'
    $r.Found = (Test-Path -LiteralPath $cv) -and (Test-Path -LiteralPath $ky)
    if (-not $r.Found) { return $r }
    $r.Enabled = [IO.File]::ReadAllText($cv, $BmRaw) -match '(?m)^\s*"con_enable"\s*"(true|1)"'
    $b = @{ '`' = 'toggleconsole' }
    foreach ($f in (Join-Path $GameCfg 'user_keys_default.vcfg'), $ky) { $x = Read-BmBinds $f; foreach ($k in $x.Keys) { $b[$k] = $x[$k] } }
    foreach ($k in @('`') + @($b.Keys | Sort-Object)) { if ($b[$k] -eq 'toggleconsole' -and ($v = [HaycanOptimizer.GameInput]::VkFromCs2($k))) { $r.Vk = $v; break } }
    $r.Free = @('`', 'F11', 'F9', 'F7', 'F6', 'INS', 'HOME', 'END' | Where-Object { -not $b[$_] -or $b[$_] -eq '<unbound>' })[0]
    $r.Ok = $r.Enabled -and $r.Vk
    $r
}
function Set-BmConsole($Con) {
    $bak = Join-Path $BmDir 'cs2-antes'; New-Item -ItemType Directory -Force -Path $bak | Out-Null
    $edit = {
        param($name, $block, $key, $value)
        $f = Join-Path $Con.Dir $name; $t = [IO.File]::ReadAllText($f, $BmRaw)
        $line = "`"$key`"`t`t`"$value`""; $re = New-Object regex ('(?m)^([ \t]*)"' + [regex]::Escape($key) + '"[ \t]*"[^"\r\n]*"')
        $n = if ($re.IsMatch($t)) { $re.Replace($t, { param($m) $m.Groups[1].Value + $line }.GetNewClosure(), 1) }
             else { (New-Object regex ('"' + $block + '"\s*\{(\r?\n)')).Replace($t, { param($m) $m.Value + "`t`t" + $line + $m.Groups[1].Value }.GetNewClosure(), 1) }
        if ($n -eq $t) { throw "o arquivo $name tem um formato diferente do esperado" }
        $b = Join-Path $bak $name; if (-not (Test-Path -LiteralPath $b)) { Copy-Item -LiteralPath $f -Destination $b }   # guarda o original uma vez
        [IO.File]::WriteAllText($f, $n, $BmRaw)
    }
    if (-not $Con.Enabled) { & $edit 'cs2_user_convars_0_slot0.vcfg' 'convars' 'con_enable' 'true' }
    if (-not $Con.Vk) { if (-not $Con.Free) { throw 'nenhuma tecla livre para o console' }; & $edit 'cs2_user_keys_0_slot0.vcfg' 'bindings' $Con.Free 'toggleconsole' }
}
function Start-Bench {
    if ($script:BmRun) { return }
    if ($script:Job) { [void](Show-Message 'Espere a tarefa atual terminar.' 'Benchmark'); return }
    $pm = Join-Path $Root 'lib\PresentMon-2.6.0-x64.exe'
    $ac = Get-BmAnticheat
    if ($ac) { [void](Show-Message "$ac está aberto. Feche antes de iniciar: o benchmark envia teclas ao CS2, e um anticheat pode estranhar isso." 'Benchmark' 'OK' 'Warning'); return }
    $cfg = Find-Cs2CfgDir
    if (-not $cfg) {
        if ((Show-Message "O CS2 não está instalado neste PC.`n`nAbrir a instalação pela Steam?" 'Benchmark' 'YesNo' 'Question') -eq 'Yes') { Start-AsUser 'steam://install/730' }
        return
    }
    $open = [bool][HaycanOptimizer.BenchRunner]::FindGame('cs2')
    try {
        $con = Get-BmConsole (Find-BmUserCfg) $cfg
        # O CS2 regrava estes arquivos ao fechar: só dá para mudar com ele fechado
        if (-not $con.Ok -and -not $open -and $con.Found) { Set-BmConsole $con; $con = Get-BmConsole $con.Dir $cfg; Write-Log 'Console ativado nas opções do CS2 para o benchmark.' }
    } catch { Write-Log "ERRO ao preparar o console do CS2: $($_.Exception.Message)"; [void](Show-Message "Não consegui ativar o console do CS2: $($_.Exception.Message)" 'Benchmark' 'OK' 'Error'); return }
    if (-not $open) {
        if ((Show-Message "O CS2 está fechado.`n`nAbrir agora? Quando ele chegar ao menu principal, volte aqui e clique em Iniciar benchmark." 'Benchmark' 'YesNo' 'Question') -eq 'Yes') { Start-AsUser 'steam://rungameid/730' }
        return
    }
    if (-not $con.Ok) {
        [void](Show-Message "O console do CS2 está desativado, e o benchmark precisa dele.`n`nFeche o CS2 e clique em Iniciar benchmark de novo: o Haycan ativa o console e abre o jogo." 'Benchmark' 'OK' 'Warning'); return
    }
    $c = $script:BmCfg
    $msg = "O Haycan vai para o CS2 e faz tudo sozinho: uma run de aquecimento e $($c.Runs) gravada(s).`n`n" +
           "O CS2 precisa estar no menu principal, fora de partida. Não use o mouse nem o teclado até terminar. F8 cancela."
    if ((Show-Message "$msg`n`nIniciar?" 'Benchmark' 'YesNo' 'Question') -ne 'Yes') { return }

    $r = New-Object HaycanOptimizer.BenchRunner
    $r.PresentMon = $pm; $r.PresentMonUrl = $BmPmUrl; $r.PresentMonSha256 = $BmPmSha
    $r.MapDir = Join-Path ($cfg -replace '\\common\\[^\\]+\\game\\csgo\\cfg$', '') "workshop\content\730\$BmMap"
    $r.TempDir = Join-Path $BmDir 'tmp'; $r.Command = "map_workshop $BmMap de_dust2"
    $r.ConsoleVk = $con.Vk; $r.Warmups = $BmWarmups; $r.Runs = $c.Runs; $r.LoadSec = $BmLoad; $r.CaptureSec = $BmSeconds
    $script:BmTotal = ($BmWarmups + $c.Runs) * [HaycanOptimizer.BenchRunner]::CycleSeconds($BmLoad, $BmSeconds)
    Write-Log "Benchmark: $BmWarmups aquecimento e $($c.Runs) run(s) de $BmSeconds s."
    $BmSetup.Visibility = 'Collapsed'; $BmRunCard.Visibility = 'Visible'; $BmStopBtn.IsEnabled = $true
    Set-Busy $true; Set-BmQuiet $true
    $script:BmPhaseLog = ''; $script:BmTicks = 0
    $script:BmRun = $r; $r.Start()
    Update-BmRun; $bmTimer.Start()
}
function Update-BmRun {
    $r = $script:BmRun
    if ($r.Phase -ne $script:BmPhaseLog) { $script:BmPhaseLog = $r.Phase; $BmPhase.Text = $r.Phase }
    if ($r.Preparing) { $BmProgress.Value = 0; $BmLeft.Text = 'Só na primeira vez. O teste começa em seguida.' }
    else {
        $BmProgress.Value = [Math]::Min(99, 100 * $r.Elapsed / $script:BmTotal)
        $BmLeft.Text = "Faltam cerca de $(Format-BmTime ([Math]::Max(1, $script:BmTotal - $r.Elapsed)))"
    }
    # Anticheat aberto no meio do teste: para de enviar teclas
    if (-not $r.Done -and $script:BmTicks++ % 4 -eq 0 -and ($ac = Get-BmAnticheat)) { Write-Log "$ac aberto: benchmark cancelado."; $r.Cancel() }
    if ($r.Done) { $bmTimer.Stop(); Complete-Bench }
}
function Complete-Bench {
    $r = $script:BmRun; $script:BmRun = $null
    $BmRunCard.Visibility = 'Collapsed'; $BmSetup.Visibility = 'Visible'
    Set-Busy $false; Set-BmQuiet $false
    if ($win.WindowState -eq 'Minimized') { $win.WindowState = 'Normal' }
    $win.Topmost = $true; [void]$win.Activate(); $win.Topmost = $false
    $n = $r.Results.Count
    if ($r.Error) { Write-Log "ERRO no benchmark: $($r.Error)" } elseif ($r.Cancelled) { Write-Log 'Benchmark cancelado.' } else { Write-Log "Benchmark concluído: $n run(s)." }
    if ($r.Error -or $r.Cancelled) {
        $msg = if ($r.Error) { "O benchmark parou: $($r.Error)." } else { 'Benchmark cancelado.' }
        if ($r.MapFailed) {
            if ((Show-Message "$msg`n`nAbrir a página do mapa? Clique em Inscrever-se, espere a Steam baixar e inicie de novo." 'Benchmark' 'YesNo' 'Warning') -eq 'Yes') { Start-AsUser "https://steamcommunity.com/sharedfiles/filedetails/?id=$BmMap" }
            return
        }
        if (-not $n) { [void](Show-Message $msg 'Benchmark' 'OK' $(if ($r.Error) { 'Error' } else { 'Information' })); return }
        if ((Show-Message "$msg`n`n$n run(s) já tinham sido gravadas. Salvar o resultado só com elas?" 'Benchmark' 'YesNo' 'Question') -ne 'Yes') { return }
    }
    try {
        $now = Get-Date; $g = @($hw.Gpus | Sort-Object { $_.Vendor -eq 'Intel' })[0]
        $name = $script:BmName.Text.Trim(); if (-not $name) { $name = "CS2 $($now.ToString('dd/MM HH:mm'))" }
        $runs = $r.Results.ToArray()
        $meta = Add-BmResult $runs $name $now @{ Source = 'haycan'; Cpu = $hw.CpuName; Gpu = $g.Name; Driver = Get-BmDriver $g; Warmups = $r.Warmups; Warnings = @($r.Warnings) }
        Add-BmCard $meta; Update-BmListSub
        Switch-BmDetail $meta.Id
    } catch { Write-Log "ERRO ao salvar o benchmark: $($_.Exception.Message)"; [void](Show-Message "Não foi possível salvar o resultado: $($_.Exception.Message)" 'Benchmark' 'OK' 'Error'); return }
}
$bmTimer = New-Object Windows.Threading.DispatcherTimer
$bmTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$bmTimer.Add_Tick({ Update-BmRun })
$BmStartBtn.Add_Click({ [Windows.Input.Keyboard]::ClearFocus(); Start-Bench })
$BmStopBtn.Add_Click({ if ($script:BmRun) { $BmStopBtn.IsEnabled = $false; $script:BmRun.Cancel() } })

$Pages = @{ NavHome = $PageHome; NavDrivers = $PageDrivers; NavApps = $PageApps; NavPresets = $PagePresets; NavDebloat = $PageDebloat; NavPlugins = $PagePlugins; NavBackup = $PageBackup; NavClean = $PageClean; NavBench = $PageBench; NavEvents = $PageEvents; NavLog = $PageLog }
function Show-Page([string]$Nav) {
    foreach ($k in $Pages.Keys) { $Pages[$k].Visibility = $(if ($k -eq $Nav) { 'Visible' } else { 'Collapsed' }) }
    (Get-Variable -Name $Nav -ValueOnly).IsChecked = $true
}
foreach ($k in $Pages.Keys) {
    $rb = Get-Variable -Name $k -ValueOnly
    $rb.Add_Checked({ param($s, $e) Show-Page $s.Name })
}

# ---------------------------------------------------------------- busca geral (barra lateral)
# O índice sai das próprias telas: cartões, programas e botões novos entram na busca sozinhos
$FindPages = @(
    @{ Nav = 'NavHome';    Words = 'início hardware computador situação' }
    @{ Nav = 'NavDrivers'; Words = 'driver placa de vídeo chipset windows update' }
    @{ Nav = 'NavApps';    Words = 'aplicativos apps instalar winget' }
    @{ Nav = 'NavDebloat'; Words = 'otimizar privacidade desempenho ajustes do windows' }
    @{ Nav = 'NavClean';   Words = 'limpar espaço em disco temporários shaders' }
    @{ Nav = 'NavPresets'; Words = 'configurações perfis' }
    @{ Nav = 'NavBench';   Words = 'fps teste desempenho presentmon frame time cs2 1% low comparar'; Skip = $true }
    @{ Nav = 'NavEvents';  Words = 'erros falhas tela azul travamento visualizador de eventos'; Skip = $true }
    @{ Nav = 'NavPlugins'; Words = 'plugins vídeo extensões adobe premiere after effects' }
    @{ Nav = 'NavBackup';  Words = 'exportar restaurar cópia' }
    @{ Nav = 'NavLog';     Words = 'log histórico detalhes erros'; Skip = $true }
)
function ConvertTo-FindText([string]$Text) {
    # Sem acentos e em minúsculas: "video" acha "Vídeo"
    [regex]::Replace($Text.Normalize([Text.NormalizationForm]::FormD), '\p{Mn}', '').ToLowerInvariant()
}
function Add-FindEntry([string]$Title, [string]$Sub, [string]$Extra, $Element) {
    $p = $script:FindPage
    [void]$script:FindIndex.Add([pscustomobject]@{
        Title = $Title; Sub = $Sub; Page = $p.Name; Nav = $p.Nav; Element = $Element
        TitleKey = ConvertTo-FindText $Title; Key = ConvertTo-FindText "$Title $Sub $Extra $($script:FindSection) $($p.Name)"
    })
}
function Get-FindTexts($Element, $Texts, $Buttons, [bool]$InButton = $false) {
    foreach ($c in [Windows.LogicalTreeHelper]::GetChildren($Element)) {
        if ($c -is [Windows.Controls.TextBlock]) {
            $x = $c.Text.Trim()
            if ($x.Length -gt 2 -and [int]$x[0] -lt 0xE000) { if ($InButton) { [void]$Buttons.Add($x) } else { [void]$Texts.Add($x) } }
        } elseif ($c -is [Windows.Controls.Button]) {
            if ($c.Content -is [string]) { [void]$Buttons.Add($c.Content) } else { Get-FindTexts $c $Texts $Buttons $true }
        } elseif ($c -is [Windows.DependencyObject]) { Get-FindTexts $c $Texts $Buttons $InButton }
    }
}
function Add-FindElements($Element) {
    foreach ($c in [Windows.LogicalTreeHelper]::GetChildren($Element)) {
        if ($c -isnot [Windows.FrameworkElement]) { continue }
        if ($c -is [Windows.Controls.TextBlock]) {
            # Cabeçalho de seção ("PRIVACIDADE"): vale para os itens seguintes
            if ($c.Text -and $c.Text -ceq $c.Text.ToUpper() -and $c.Text.Length -gt 2) { $script:FindSection = $c.Text }
            continue
        }
        $isCard = $c -is [Windows.Controls.Border] -and [object]::ReferenceEquals($c.Style, $script:FindCard)
        $isTile = $c -is [Windows.Controls.CheckBox] -and [object]::ReferenceEquals($c.Style, $script:FindTile)
        $isBtn  = $c -is [Windows.Controls.Button]
        if (-not ($isCard -or $isTile -or $isBtn)) { Add-FindElements $c; continue }
        if (-not $isTile -and $c.Visibility -ne 'Visible') { continue }
        # Cartões de resumo ("0 opções selecionadas") não são um item: só os botões deles interessam
        if ($isCard -and ($c.IsAncestorOf($DbTotal) -or $c.IsAncestorOf($CleanTotal))) { Add-FindElements $c; continue }
        $tx = New-Object Collections.ArrayList; $bt = New-Object Collections.ArrayList
        if ($isBtn -and $c.Content -is [string]) { [void]$tx.Add($c.Content) } else { Get-FindTexts $c $tx $bt }
        if (-not $tx.Count) { continue }
        $rest = @($tx | Select-Object -Skip 1)
        # O selo ("Atualizado", "Analisando…") vem antes da descrição: a descrição é o texto mais longo
        $sub = if ($isBtn) { [string]$c.ToolTip } else { [string]($rest | Select-Object -First 3 | Sort-Object Length -Descending | Select-Object -First 1) }
        Add-FindEntry $tx[0] $sub "$($rest -join ' ') $($bt -join ' ') $(if ($isTile) { $c.ToolTip })" $c
    }
}
function Update-FindIndex {
    $script:FindIndex = New-Object Collections.ArrayList
    $script:FindCard = $win.FindResource('Card'); $script:FindTile = $win.FindResource('Tile')
    foreach ($p in $FindPages) {
        $script:FindPage = @{ Nav = $p.Nav; Name = [string](Get-Variable -Name $p.Nav -ValueOnly).Content }
        $script:FindSection = ''
        Add-FindEntry $script:FindPage.Name 'Abrir a aba' $p.Words $null
        if (-not $p.Skip) { Add-FindElements $Pages[$p.Nav] }
    }
}
function Find-Entries([string]$Query) {
    $q = (ConvertTo-FindText $Query).Trim()
    $words = @($q -split '\s+' | Where-Object { $_ })
    if (-not $words.Count) { return }
    $hits = foreach ($e in $script:FindIndex) {
        $all = $true; $inTitle = $true
        foreach ($w in $words) {
            if (-not $e.Key.Contains($w)) { $all = $false; break }
            if (-not $e.TitleKey.Contains($w)) { $inTitle = $false }
        }
        if (-not $all) { continue }
        # Ordem: título que começa com a busca, palavra do título, meio do título, descrição. Abas na frente em caso de empate
        $rank = if ($e.TitleKey.StartsWith($q)) { 0 } elseif ($inTitle -and " $($e.TitleKey)".Contains(" $($words[0])")) { 2 } elseif ($inTitle) { 4 } else { 6 }
        [pscustomobject]@{ Entry = $e; Rank = $rank + [int]($null -ne $e.Element) }
    }
    $i = 0
    @($hits | ForEach-Object { $_ | Add-Member Pos ($i++) -PassThru } | Sort-Object Rank, Pos | Select-Object -First 40 | ForEach-Object { $_.Entry })
}
function Hide-Find { $FindPanel.Visibility = 'Collapsed' }
function Update-Find {
    $text = $FindBox.Text.Trim()
    $FindHint.Visibility = $(if ($FindBox.Text) { 'Collapsed' } else { 'Visible' })
    if (-not $text) { Hide-Find; return }
    if (-not $script:FindIndex) { Update-FindIndex }
    $FindList.Items.Clear()
    $found = @(Find-Entries $text)
    foreach ($e in $found) {
        $sp = New-Object Windows.Controls.StackPanel
        $a = New-Text $e.Title 13 '#F5F5F5' 'SemiBold'
        $b = New-Text $(if ($e.Element -and $e.Sub) { "$($e.Page)  ·  $($e.Sub)" } elseif ($e.Element) { $e.Page } else { $e.Sub }) 11.5 '#929292'
        foreach ($x in $a, $b) { $x.TextWrapping = 'NoWrap'; $x.TextTrimming = 'CharacterEllipsis'; [void]$sp.Children.Add($x) }
        $b.Margin = '0,2,0,0'
        $it = New-Object Windows.Controls.ListBoxItem
        $it.Style = $win.FindResource('FindItem'); $it.Content = $sp; $it.Tag = $e
        $it.Add_PreviewMouseLeftButtonUp({ param($s, $ev) $ev.Handled = $true; Open-FindEntry $s.Tag })
        [void]$FindList.Items.Add($it)
    }
    $FindList.Visibility = $(if ($found.Count) { 'Visible' } else { 'Collapsed' })
    $FindNone.Visibility = $(if ($found.Count) { 'Collapsed' } else { 'Visible' })
    $FindNone.Text = "Nada encontrado para `"$text`"."
    if ($found.Count) { $FindList.SelectedIndex = 0; $FindList.ScrollIntoView($FindList.Items[0]) }
    $FindPanel.Visibility = 'Visible'
}
# Abre a aba, rola até o item e destaca por um instante. Não marca nem executa nada
function Open-FindEntry($Entry) {
    Hide-Find
    $FindBox.Text = ''
    [Windows.Input.Keyboard]::ClearFocus()
    if ($Entry.Nav -eq 'NavApps') { $SearchBox.Text = '' }   # o filtro da aba poderia esconder o programa
    Show-Page $Entry.Nav
    $el = $Entry.Element
    if (-not $el) { return }
    $win.UpdateLayout()
    $sv = $el
    while ($sv -and $sv -isnot [Windows.Controls.ScrollViewer]) { $sv = [Windows.Media.VisualTreeHelper]::GetParent($sv) }
    if ($sv) {
        $y = $el.TransformToAncestor($sv).Transform((New-Object Windows.Point 0, 0)).Y
        $sv.ScrollToVerticalOffset($sv.VerticalOffset + $y - [Math]::Max(20, ($sv.ViewportHeight - $el.ActualHeight) / 3))
    }
    $glow = New-Object Windows.Media.Effects.DropShadowEffect
    $glow.Color = '#4F8CFF'; $glow.ShadowDepth = 0; $glow.BlurRadius = 26; $glow.Opacity = 0
    if ($script:FindGlow) { $script:FindGlow.Effect = $null }   # só um item destacado por vez
    $script:FindGlow = $el
    $el.Effect = $glow
    $an = New-Object Windows.Media.Animation.DoubleAnimation 1, 0, (New-Object Windows.Duration ([TimeSpan]::FromSeconds(1.2)))
    $an.BeginTime = [TimeSpan]::FromSeconds(0.8)
    $an.Add_Completed({ $g = $script:FindGlow; if ($g -and $g.Effect -and $g.Effect.Opacity -lt 0.01) { $g.Effect = $null } })
    $glow.Opacity = 1
    $glow.BeginAnimation([Windows.Media.Effects.DropShadowEffect]::OpacityProperty, $an)
}
$FindBox.Add_GotKeyboardFocus({ $script:FindIndex = $null; $FindBar.BorderBrush = '#4F8CFF'; Update-Find })   # refaz o índice: a lista do Windows Update, por exemplo, muda
$FindBox.Add_LostKeyboardFocus({ $FindBar.BorderBrush = '#2A2A2A' })
$FindBox.Add_TextChanged({ Update-Find })
$FindBar.Add_MouseLeftButtonDown({ [void]$FindBox.Focus() })
$FindBox.Add_PreviewKeyDown({
    param($s, $e)
    $n = $FindList.Items.Count
    switch ([string]$e.Key) {
        'Down'   { if ($n) { $FindList.SelectedIndex = ($FindList.SelectedIndex + 1) % $n; $FindList.ScrollIntoView($FindList.SelectedItem) }; $e.Handled = $true }
        'Up'     { if ($n) { $FindList.SelectedIndex = ($FindList.SelectedIndex + $n - 1) % $n; $FindList.ScrollIntoView($FindList.SelectedItem) }; $e.Handled = $true }
        'Return' { if ($FindPanel.Visibility -eq 'Visible' -and $FindList.SelectedItem) { Open-FindEntry $FindList.SelectedItem.Tag }; $e.Handled = $true }
        'Escape' { $FindBox.Text = ''; Hide-Find; $e.Handled = $true }
    }
})
$win.Add_PreviewMouseDown({ if ($FindPanel.Visibility -eq 'Visible' -and -not $FindPanel.IsMouseOver -and -not $FindBar.IsMouseOver) { Hide-Find } })
$win.Add_PreviewKeyDown({
    param($s, $e)
    if ($e.Key -eq 'F' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control') { [void]$FindBox.Focus(); $FindBox.SelectAll(); $e.Handled = $true }
})

# Bordas arredondadas nativas do Windows 11 (com a sombra do sistema); no Windows 10 a janela continua reta
try {
    Add-Type -Name Dwm -Namespace HaycanOptimizer -MemberDefinition @'
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
'@
} catch {}
$win.Add_SourceInitialized({
    try {
        $hwnd = (New-Object Windows.Interop.WindowInteropHelper($win)).Handle
        $round = 2   # DWMWCP_ROUND
        [void][HaycanOptimizer.Dwm]::DwmSetWindowAttribute($hwnd, 33, [ref]$round, 4)   # DWMWA_WINDOW_CORNER_PREFERENCE
    } catch {}
})
$MinBtn.Add_Click({ $win.WindowState = 'Minimized' })
$MaxBtn.Add_Click({ $win.WindowState = $(if ($win.WindowState -eq 'Maximized') { 'Normal' } else { 'Maximized' }) })
$CloseBtn.Add_Click({ $win.Close() })
$win.Add_StateChanged({
    $RootBorder.Padding = $(if ($win.WindowState -eq 'Maximized') { '7' } else { '0' })
    $MaxBtn.Content = $(if ($win.WindowState -eq 'Maximized') { [string][char]0xE923 } else { [string][char]0xE922 })
})

$SearchBox.Add_TextChanged({
    $q = $SearchBox.Text.Trim()
    $SearchHint.Visibility = $(if ($q) { 'Collapsed' } else { 'Visible' })
    foreach ($t in $script:Tiles) { $t.Check.Visibility = $(if (-not $q -or $t.Name -like "*$q*") { 'Visible' } else { 'Collapsed' }) }
    foreach ($t in $script:Tiles) {
        $any = $false
        foreach ($c in $t.Wrap.Children) { if ($c.Visibility -eq 'Visible') { $any = $true } }
        $t.Header.Visibility = $(if ($any) { 'Visible' } else { 'Collapsed' })
        $t.Wrap.Visibility = $t.Header.Visibility
    }
})
$AllBtn.Add_Click({ foreach ($t in $script:Tiles) { if ($t.Check.Visibility -eq 'Visible') { $t.Check.IsChecked = $true } } })
$NoneBtn.Add_Click({ foreach ($t in $script:Tiles) { $t.Check.IsChecked = $false } })

# ---------------------------------------------------------------- tarefas em segundo plano
$script:Job = $null
$script:AfterWork = $null   # o que fazer quando a tarefa atual terminar sem erro

function Set-Busy([bool]$b) {
    foreach ($c in $UpdBtn, $InstallBtn, $ScanBtn, $AllBtn, $NoneBtn, $DriverPanel, $WUPanel, $AppPanel, $PresetPanel, $DbPanel, $DbNoneBtn, $DbApplyBtn, $DbRecBtn, $PluginPanel, $RestoreCb, $BkPanel, $BkPickBtn, $BkBatBtn, $ShBtn, $ShCancel, $CleanPanel, $CleanBtn, $CleanScanBtn) { $c.IsEnabled = -not $b }
}

function Start-Work([string]$Mode, $Tasks, [bool]$NoRestorePoint = $false, [string]$DoneText = 'Tudo instalado!') {
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('sync', $sync)
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    $opts = @{ Winget = $wingetPath; RestorePoint = ([bool]$RestoreCb.IsChecked -and -not $NoRestorePoint) }
    [void]$ps.AddScript($Worker.ToString()).AddArgument($Mode).AddArgument(@($Tasks)).AddArgument($opts).AddArgument($Common.ToString())
    $script:Job = @{ PS = $ps; RS = $rs; Mode = $Mode; Done = $DoneText; Handle = $ps.BeginInvoke() }
    $sync.Item = ''; $sync.Status = 'Preparando...'; $sync.Detail = ''; $sync.Progress = -1
    $script:StepName = $null
    Set-Busy $true
}

# Segunda linha da barra: explicação da etapa + porcentagem + tempo (o relógio andando mostra que não travou)
$script:StepName = $null
$script:StepStart = Get-Date
function Update-StatusDetail {
    $d = [string]$sync.Detail
    if ($script:Job) {
        $etapa = "$($sync.Item)|$($sync.Status)"
        if ($etapa -ne $script:StepName) { $script:StepName = $etapa; $script:StepStart = Get-Date }
        $seg = [int][Math]::Floor(((Get-Date) - $script:StepStart).TotalSeconds)
        $tempo = if ($seg -ge 60) { '{0}min {1:00}s' -f [Math]::Floor($seg / 60), ($seg % 60) } else { "${seg}s" }
        $partes = @($d; if ($sync.Progress -ge 0) { "$($sync.Progress)%" }; "nesta etapa há $tempo") | Where-Object { $_ }
        $d = $partes -join '  ·  '
        if ($seg -ge 180 -and $sync.Progress -lt 0) { $d += '  ·  está demorando, mas ainda não terminou' }
    }
    if ($StatusDetail.Text -ne $d) { $StatusDetail.Text = $d; $StatusDetail.ToolTip = $(if ($d) { $d } else { $null }) }
    $StatusDetail.Visibility = $(if ($d) { 'Visible' } else { 'Collapsed' })
}

# Título da Visão geral: soma a situação dos drivers com os pendentes que o Windows Update encontrou
function Update-Hero {
    $wu = @($sync.WUResults).Count
    $n = $script:HomePend + $wu
    $HeroTitle.Text = if (-not $n) { 'Seu PC está em dia.' } elseif ($n -eq 1) { '1 item para revisar.' } else { "$n itens para revisar." }
    $HeroSub.Text = if ($wu) { "Windows Update: $wu driver$(if ($wu -gt 1) { 's' }) pendente$(if ($wu -gt 1) { 's' }) na aba Drivers." }
                    elseif ($n) { 'Veja a situação logo abaixo.' }
                    else { 'Drivers conferidos agora. Escolha programas, presets e ajustes nas abas ao lado.' }
    $HeroIcon.Text = [string][char]$(if ($n) { 0xE7BA } else { 0xE930 })
    $HeroIcon.Foreground = $(if ($n) { '#F5B451' } else { '#4F8CFF' })
}

function Show-WUResults {
    $script:WUChecks.Clear()
    Update-Hero
    $res = @($sync.WUResults)
    if (-not $res.Count) { Set-WUPlaceholder 'Nenhum driver pendente no Windows Update. Tudo em dia!'; Update-Summary; return }
    $WUPanel.Children.Clear()
    foreach ($r in $res) {
        [void](Add-Row $WUPanel (New-Icon 'vendor-windows' 40 'W') $r.Title "Windows Update · $($r.SizeMB) MB" `
            (New-Task 'wu' $r.Title 3 @{ Id = $r.Id }) $true 'Pendente' 'new' $script:WUChecks)
    }
    Update-Summary
}

# Depois de instalar: desmarca o que deu certo e mostra como "Instalado"
function Set-InstalledChecks {
    $done = @($sync.Done)
    if (-not $done.Count) { return }
    foreach ($c in @($script:Checks) + @($script:WUChecks)) {
        if (-not $c.Tag) { continue }
        $ok = $false
        foreach ($d in $done) { if ([object]::ReferenceEquals($d, $c.Tag) -or ($d.Kind -eq $c.Tag.Kind -and $d.Name -eq $c.Tag.Name)) { $ok = $true; break } }
        if (-not $ok) { continue }
        $c.IsChecked = $false
        $ui = $script:CheckUi[$c]
        if (-not $ui) { continue }
        if ($ui.Sub) {
            $ui.Sub.Text = 'Instalado · atualizar'; $ui.Sub.Foreground = '#4F8CFF'
        } elseif ($ui.Head) {
            while ($ui.Head.Children.Count -gt 1) { $ui.Head.Children.RemoveAt(1) }   # troca o badge antigo
            [void]$ui.Head.Children.Add((New-Badge $(if ($c.Tag.Kind -like 'preset-*') { 'Aplicado' } else { 'Instalado' }) 'ok'))
        }
    }
    Update-Summary
}

function Complete-Work {
    $j = $script:Job
    $script:Job = $null
    try { [void]$j.PS.EndInvoke($j.Handle) } catch { Write-Log "ERRO interno: $($_.Exception.Message)" }
    foreach ($e in $j.PS.Streams.Error) { Write-Log "ERRO: $e" }
    $j.PS.Dispose(); $j.RS.Dispose()
    Set-Busy $false
    if ($j.Mode -eq 'scan') { Show-WUResults; return }
    if ($j.Mode -eq 'update') { Complete-Update; return }
    if ($j.Mode -like 'shaders*') { Complete-ShaderStage $j.Mode ([int]$sync.Fails); return }
    if ($j.Mode -eq 'clean-scan') { Update-CleanSizes; return }
    if ($j.Mode -eq 'clean') { Complete-Clean; return }

    if ($j.Mode -eq 'debloat') { Complete-Debloat }
    Set-InstalledChecks
    Update-BackupStatus
    # Próximo passo pendente (ex.: configurar o OBS depois de instalá-lo)
    $next = $script:AfterWork; $script:AfterWork = $null
    if ($next) {
        if ($sync.Fails) { [void](Show-Message ('Não foi possível instalar. Veja os detalhes no Registro.') ('Haycan') ('OK') ('Warning')) }
        else { try { & $next } catch { [void](Show-Message ("Erro:`n$($_.Exception.Message)") ('Haycan') ('OK') ('Error')) } }
        return
    }
    $msg = if ($sync.Fails) { "Concluído com $($sync.Fails) erro(s). Veja os detalhes no Registro." } else { $j.Done }
    if ($sync.Notices.Count) { $msg += "`n`n" + ($sync.Notices -join "`n`n") }
    if ($sync.NeedReboot) {
        $r = (Show-Message ("$msg`n`nÉ preciso reiniciar o computador para concluir as mudanças. Reiniciar agora?") ('Haycan') ('YesNo') ('Question'))
        if ($r -eq 'Yes') { Restart-Computer -Force }
    } else {
        [void](Show-Message ($msg) ('Haycan') ('OK') ('Information'))
    }
}

$ScanBtn.Add_Click({ Start-Work 'scan' @() })

$InstallBtn.Add_Click({
    $tasks = @(Get-SelectedTasks)
    if (-not $tasks.Count) { [void](Show-Message ('Selecione pelo menos um driver, programa ou preset.') ('Nada selecionado')); return }
    $lista = ($tasks | ForEach-Object { "  •  $($_.Name)" }) -join "`n"
    $r = (Show-Message ("Serão instalados/aplicados:`n`n$lista`n`nContinuar?") ('Confirmar') ('YesNo') ('Question'))
    if ($r -ne 'Yes') { return }
    Write-Log "Iniciando: $($tasks.Count) item(ns)..."
    Show-Page 'NavLog'
    Start-Work 'install' $tasks
})

$win.Add_Closing({
    param($s, $e)
    if ($script:BmRun) {
        if ((Show-Message 'Um benchmark está rodando. Cancelar e fechar?' 'Atenção' 'YesNo' 'Warning') -ne 'Yes') { $e.Cancel = $true; return }
        $script:BmRun.Cancel(); [void]$script:BmRun.Wait(10000)   # espera o PresentMon encerrar a gravação
    }
    if ($script:Job) {
        $r = (Show-Message ('Uma instalação está em andamento. Fechar mesmo assim?') ('Atenção') ('YesNo') ('Warning'))
        if ($r -ne 'Yes') { $e.Cancel = $true }
    }
})

# ---------------------------------------------------------------- atualização do próprio programa (releases do GitHub)
$script:Update = $null   # @{ Version; Page; Url; Sha256 } quando há versão mais nova
function Start-UpdateCheck {
    $ps = [powershell]::Create()
    [void]$ps.AddScript({
        param($Repo)
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $r = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ 'User-Agent' = 'Haycan' } -TimeoutSec 20
        $a = @($r.assets | Where-Object { $_.name -eq 'Haycan.exe' })[0]
        @{ Version = ([string]$r.tag_name).TrimStart('v', 'V'); Page = [string]$r.html_url; Url = [string]$a.browser_download_url
           Sha256 = $(if ([string]$a.digest -match '^sha256:([0-9a-fA-F]{64})$') { $Matches[1] } else { '' }) }
    }.ToString()).AddArgument($AppRepo)
    $script:UpdateJob = @{ PS = $ps; Handle = $ps.BeginInvoke() }
}
function Complete-UpdateCheck {
    $j = $script:UpdateJob; $script:UpdateJob = $null
    try {
        $r = @($j.PS.EndInvoke($j.Handle))[0]
        if (-not $r) { throw $(if ($j.PS.Streams.Error.Count) { "$($j.PS.Streams.Error[0])" } else { 'sem resposta' }) }
        if ([version]$r.Version -le [version]$AppVersion) { Write-Log "Haycan $AppVersion (mais recente no GitHub: $($r.Version))."; return }
        $script:Update = $r
        $UpdTitle.Text = "Nova versão do Haycan: $($r.Version)"
        $auto = $HaycanExe -and $r.Url -and $r.Sha256
        $UpdSub.Text = "Você está usando a $AppVersion. " + $(if ($auto) { 'O programa baixa a nova e abre de novo sozinho.' } else { 'Baixe a nova na página do GitHub.' })
        $UpdBtn.Content = if ($auto) { 'Atualizar agora' } else { 'Abrir página' }
        $UpdBar.Visibility = 'Visible'
        Write-Log "Nova versão do Haycan disponível: $($r.Version) (instalada: $AppVersion)."
    } catch { Write-Log "Haycan $AppVersion. Não consegui verificar se há versão nova: $($_.Exception.Message)" }
    finally { $j.PS.Dispose() }
}
$UpdBtn.Add_Click({
    $u = $script:Update
    if (-not ($HaycanExe -and $u.Url -and $u.Sha256)) { Start-Process $u.Page; return }
    $sync.UpdateError = 'a atualização não terminou'
    Start-Work 'update' @(New-Task 'update' 'Haycan' 1 @{ Url = $u.Url; Sha256 = $u.Sha256; Version = $u.Version; Dest = (Join-Path (Split-Path $Root) 'Haycan.exe') }) $true
})
function Complete-Update {
    if ($sync.UpdateError) {
        $r = Show-Message "Não foi possível atualizar: $($sync.UpdateError).`n`nNada foi alterado. Abrir a página de download?" 'Atualização do Haycan' 'YesNo' 'Warning'
        if ($r -eq 'Yes') { Start-Process $script:Update.Page }
        return
    }
    $novo = Join-Path (Split-Path $Root) 'Haycan.exe'
    # Troca também o .exe que a pessoa abre. Se não der (pen drive removido, por exemplo), o antigo continua abrindo a versão nova
    try { if ($novo -ne $HaycanExe) { Copy-Item -LiteralPath $novo -Destination $HaycanExe -Force } }
    catch { Write-Log "Aviso: não consegui trocar $HaycanExe ($($_.Exception.Message))." }
    try {
        Start-Process -FilePath $novo -ArgumentList "--aguardar $PID --exe `"$HaycanExe`""
        $win.Close()
    } catch { [void](Show-Message "A versão nova foi baixada, mas não abriu: $($_.Exception.Message)" 'Atualização do Haycan' 'OK' 'Error') }
}
Start-UpdateCheck

$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(120)
$timer.Add_Tick({
    $m = $null
    $any = $false
    while ($sync.Queue.TryDequeue([ref]$m)) { $LogBox.AppendText($m + "`r`n"); $any = $true }
    if ($any) { $LogBox.ScrollToEnd() }
    $StatusText.Text = $(if ($sync.Item) { "$($sync.Item)  ·  $($sync.Status)" } else { $sync.Status })
    Update-StatusDetail
    if ($sync.Progress -lt 0) { $Progress.Value = ($Progress.Value + 1.5) % 100 }   # animação enquanto não há porcentagem
    else { $Progress.Value = $sync.Progress }
    if ($script:Job -and $script:Job.Handle.IsCompleted) { Complete-Work }
    if ($script:UpdateJob -and $script:UpdateJob.Handle.IsCompleted) { Complete-UpdateCheck }
})
$timer.Start()

# ---------------------------------------------------------------- uso do PC ao vivo (Visão geral)
if (-not ('HaycanOptimizer.PcStats' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
namespace HaycanOptimizer {
public static class PcStats {
    [StructLayout(LayoutKind.Sequential)] struct Mem { public uint Len, Load; public ulong Total, Avail, PT, PA, VT, VA, VX; }
    [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref Mem m);
    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
    // Clock pelos contadores do Windows: não precisa de driver. Os nomes em inglês valem em qualquer idioma
    [StructLayout(LayoutKind.Explicit, Size = 16)] struct PdhValue { [FieldOffset(0)] public uint Status; [FieldOffset(8)] public double Value; }
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] static extern uint PdhOpenQueryW(string source, IntPtr user, out IntPtr query);
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] static extern uint PdhAddEnglishCounterW(IntPtr query, string path, IntPtr user, out IntPtr counter);
    [DllImport("pdh.dll")] static extern uint PdhCollectQueryData(IntPtr query);
    [DllImport("pdh.dll")] static extern uint PdhGetFormattedCounterValue(IntPtr counter, uint format, IntPtr type, out PdhValue value);
    [DllImport("pdh.dll")] static extern uint PdhCloseQuery(IntPtr query);
    static IntPtr query, perf, freq;
    static void OpenClock() {
        if (PdhOpenQueryW(null, IntPtr.Zero, out query) != 0) { query = IntPtr.Zero; return; }
        if (PdhAddEnglishCounterW(query, @"\Processor Information(_Total)\% Processor Performance", IntPtr.Zero, out perf) != 0 ||
            PdhAddEnglishCounterW(query, @"\Processor Information(_Total)\Processor Frequency", IntPtr.Zero, out freq) != 0) { PdhCloseQuery(query); query = IntPtr.Zero; return; }
        PdhCollectQueryData(query);
    }
    // MHz, ou 0 sem leitura. 0x8200 = double sem limitar a 100% (o turbo passa disso)
    static double ReadClock() {
        PdhValue p, f;
        if (query == IntPtr.Zero || PdhCollectQueryData(query) != 0) return 0;
        if (PdhGetFormattedCounterValue(perf, 0x8200, IntPtr.Zero, out p) != 0 || PdhGetFormattedCounterValue(freq, 0x8200, IntPtr.Zero, out f) != 0) return 0;
        return p.Value * f.Value / 100;
    }
    // Uso da GPU pelo mesmo contador do Gerenciador de Tarefas: sem driver e sem biblioteca de sensores
    [StructLayout(LayoutKind.Sequential)] struct PdhItem { public IntPtr Name; public PdhValue Value; }
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] static extern uint PdhGetFormattedCounterArrayW(IntPtr counter, uint format, ref uint size, out uint count, IntPtr items);
    static IntPtr gpuQuery, gpu;
    static void OpenGpu() {
        if (PdhOpenQueryW(null, IntPtr.Zero, out gpuQuery) != 0) { gpuQuery = IntPtr.Zero; return; }
        if (PdhAddEnglishCounterW(gpuQuery, @"\GPU Engine(*engtype_3D)\Utilization Percentage", IntPtr.Zero, out gpu) != 0) { PdhCloseQuery(gpuQuery); gpuQuery = IntPtr.Zero; return; }
        PdhCollectQueryData(gpuQuery);
    }
    // %, ou -1 sem leitura. Soma os programas em cada motor 3D e fica com o motor mais ocupado (com duas placas, a que está trabalhando)
    static double ReadGpu() {
        uint size = 0, count;
        if (gpuQuery == IntPtr.Zero || PdhCollectQueryData(gpuQuery) != 0) return -1;
        if (PdhGetFormattedCounterArrayW(gpu, 0x200, ref size, out count, IntPtr.Zero) != 0x800007D2 || size == 0) return -1;
        IntPtr buf = Marshal.AllocHGlobal((int)size);
        try {
            if (PdhGetFormattedCounterArrayW(gpu, 0x200, ref size, out count, buf) != 0) return -1;
            System.Collections.Generic.Dictionary<string, double> sum = new System.Collections.Generic.Dictionary<string, double>(); double max = 0;
            for (int i = 0; i < count; i++) {
                PdhItem it = (PdhItem)Marshal.PtrToStructure(new IntPtr(buf.ToInt64() + i * Marshal.SizeOf(typeof(PdhItem))), typeof(PdhItem));
                string n = Marshal.PtrToStringUni(it.Name); int k = n.IndexOf("luid_");   // pid_123_luid_..._eng_0_engtype_3D
                if (k < 0 || it.Value.Status > 1) continue;
                double v; sum.TryGetValue(n.Substring(k), out v); v += it.Value.Value; sum[n.Substring(k)] = v; if (v > max) max = v;
            }
            return Math.Min(100, max);
        } finally { Marshal.FreeHGlobal(buf); }
    }
    static long idle0, busy0; static Timer timer; static int running;
    // cpu %, memória %, memória usada, memória total, disco %, disco livre, clock da cpu em MHz, gpu % (-1 = sem leitura)
    public static volatile double[] Last;
    public static void Start() { long k, u; GetSystemTimes(out idle0, out k, out u); busy0 = k + u; try { OpenClock(); } catch { query = IntPtr.Zero; } try { OpenGpu(); } catch { gpuQuery = IntPtr.Zero; } timer = new Timer(Tick, null, 700, 1500); }
    public static void Stop() { if (timer != null) timer.Dispose(); }
    static void Tick(object o) {
        if (Interlocked.Exchange(ref running, 1) == 1) return;
        try {
            double[] r = new double[8]; long i, k, u;
            GetSystemTimes(out i, out k, out u); long all = k + u - busy0;
            if (all > 0) r[0] = Math.Max(0, Math.Min(100, 100.0 * (all - (i - idle0)) / all));
            idle0 = i; busy0 = k + u;
            Mem m = new Mem(); m.Len = (uint)Marshal.SizeOf(typeof(Mem)); GlobalMemoryStatusEx(ref m);
            r[1] = m.Load; r[2] = m.Total - m.Avail; r[3] = m.Total;
            DriveInfo d = new DriveInfo(Path.GetPathRoot(Environment.SystemDirectory));
            r[4] = 100.0 * (d.TotalSize - d.TotalFreeSpace) / d.TotalSize; r[5] = d.TotalFreeSpace;
            r[6] = ReadClock(); r[7] = ReadGpu();
            Last = r;
        } catch {} finally { running = 0; }
    }
}
}
'@
}
$script:StatHist = @{ Cpu = New-Object Collections.ArrayList; Gpu = New-Object Collections.ArrayList; Ram = New-Object Collections.ArrayList }
function Update-Spark($Line, $Hist, [double]$Value) {
    [void]$Hist.Add($Value); if ($Hist.Count -gt 20) { $Hist.RemoveAt(0) }
    $pts = New-Object Windows.Media.PointCollection
    for ($i = 0; $i -lt $Hist.Count; $i++) { $pts.Add((New-Object Windows.Point((($i + 20 - $Hist.Count) * 48 / 19), (22 - 20 * $Hist[$i] / 100)))) }
    $Line.Points = $pts
}
function Format-Clock($MHz) { if ($MHz -ge 1000) { '{0:N2} GHz' -f ($MHz / 1000) } elseif ($MHz -gt 0) { '{0:N0} MHz' -f $MHz } else { '' } }
$script:StatLast = $null
function Update-Stats {
    $s = [HaycanOptimizer.PcStats]::Last
    if ($null -eq $s -or [object]::ReferenceEquals($s, $script:StatLast)) { return }
    $script:StatLast = $s
    $CpuUse.Text = '{0:N0}%' -f $s[0]; Update-Spark $CpuLine $script:StatHist.Cpu $s[0]
    $CpuClock.Text = Format-Clock $s[6]
    $RamUse.Text = '{0:N0}%' -f $s[1]; Update-Spark $RamLine $script:StatHist.Ram $s[1]
    $RamSub.Text = "$(Format-Bytes $s[2]) de $(Format-Bytes $s[3])"
    $DiskUse.Text = '{0:N0}%' -f $s[4]; $DiskSub.Text = "$(Format-Bytes $s[5]) livres"; $DiskBar.Value = $s[4]
    if ($s[7] -ge 0) { $GpuUse.Text = '{0:N0}%' -f $s[7]; Update-Spark $GpuLine $script:StatHist.Gpu $s[7] }
}
[HaycanOptimizer.PcStats]::Start()
$statTimer = New-Object Windows.Threading.DispatcherTimer
$statTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$statTimer.Add_Tick({ if ($win.WindowState -ne 'Minimized') { Update-Stats } })
$statTimer.Start()

# Título da Visão geral conforme a situação dos drivers
Update-Hero

Update-Summary
Write-Log "Processador: $($hw.CpuName)"
Write-Log "Placa-mãe: $($hw.BoardMfr) $($hw.Board)"
foreach ($g in $hw.Gpus) { Write-Log "Placa de vídeo: $($g.Name) (driver $($g.DriverVersion))" }
if (-not $wingetPath) { Write-Log 'Aviso: winget não encontrado.' }
Write-Log 'Selecione o que deseja e clique em "Instalar".'

if ($TestePagina) { Show-Page $TestePagina }
if ($TesteFecharEm -gt 0) {
    $t2 = New-Object Windows.Threading.DispatcherTimer
    $t2.Interval = [TimeSpan]::FromSeconds($TesteFecharEm)
    $t2.Add_Tick({
        if ($TesteCaptura) {
            $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap([int]$win.ActualWidth, [int]$win.ActualHeight, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
            $rtb.Render($win)
            $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
            $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
            $fs = [IO.File]::Create($TesteCaptura); $enc.Save($fs); $fs.Close()
        }
        $win.Close()
    })
    $t2.Start()
}

Set-Splash 100
$win.Add_ContentRendered({ $splash.Close(); $win.Activate() })
# Limpeza de shaders em andamento (o PC reiniciou no meio): continua de onde parou
if ($TesteFecharEm -le 0) { $win.Add_ContentRendered({ Resume-ShaderClean }) }
[void]$win.ShowDialog()
$timer.Stop(); $statTimer.Stop(); [HaycanOptimizer.PcStats]::Stop()
