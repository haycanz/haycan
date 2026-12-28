<#
    Gera o Haycan.exe (arquivo único) com o script, bibliotecas, fontes, ícones, presets, plugins e scripts embutidos.
    Uso: powershell -ExecutionPolicy Bypass -File build.ps1
    A versão vem da linha $AppVersion do HaycanOptimizer.ps1.
#>
param(
    [string]$Origem = $PSScriptRoot,
    [string]$Saida = (Join-Path $PSScriptRoot 'Haycan.exe'),
    [string]$Pasta = 'Haycan'   # nome da pasta em Arquivos de Programas (mude só para testes)
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

$Origem = (Resolve-Path -LiteralPath $Origem).ProviderPath.TrimEnd('\')
$ps1 = Join-Path $Origem 'HaycanOptimizer.ps1'
$erros = $null
[void][Management.Automation.Language.Parser]::ParseFile($ps1, [ref]$null, [ref]$erros)
if ($erros.Count) { throw "HaycanOptimizer.ps1 tem erro de sintaxe na linha $($erros[0].Extent.StartLineNumber): $($erros[0].Message)" }
$m = [regex]::Match([IO.File]::ReadAllText($ps1), "(?m)^\`$AppVersion\s*=\s*'(\d+\.\d+\.\d+)'")
if (-not $m.Success) { throw 'Não achei $AppVersion (formato 1.2.3) no HaycanOptimizer.ps1.' }
$versao = $m.Groups[1].Value

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('haycan-build-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    $zip = Join-Path $tmp 'payload.zip'
    $za = [IO.Compression.ZipFile]::Open($zip, 'Create')
    try {
        $arquivos = @(Get-Item -LiteralPath $ps1) + @(foreach ($d in 'fonts', 'icons', 'lib', 'plugins', 'presets', 'scripts') {
            Get-ChildItem -LiteralPath (Join-Path $Origem $d) -Recurse -File
        })
        foreach ($f in $arquivos) {
            $rel = $f.FullName.Substring($Origem.Length + 1).Replace('\', '/')
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($za, $f.FullName, $rel, 'Optimal')
        }
    } finally { $za.Dispose() }

    $info = Join-Path $tmp 'BuildInfo.cs'
    [IO.File]::WriteAllText($info, @"
using System.Reflection;
[assembly: AssemblyTitle("Haycan")]
[assembly: AssemblyProduct("Haycan")]
[assembly: AssemblyVersion("$versao.0")]
[assembly: AssemblyFileVersion("$versao.0")]
static class BuildInfo { public const string Version = "$versao"; public const string Folder = "$Pasta"; }
"@, (New-Object Text.UTF8Encoding $true))

    $exe = Join-Path $tmp 'Haycan.exe'
    $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    & $csc /nologo /target:winexe /optimize+ /codepage:65001 "/out:$exe" `
        "/win32icon:$(Join-Path $Origem 'icons\haycan.ico')" "/win32manifest:$(Join-Path $PSScriptRoot 'launcher\app.manifest')" `
        "/resource:$zip,payload.zip" /r:System.IO.Compression.dll /r:System.Windows.Forms.dll `
        (Join-Path $PSScriptRoot 'launcher\Haycan.cs') $info
    if ($LASTEXITCODE) { throw "O compilador falhou (código $LASTEXITCODE)." }
    Copy-Item -LiteralPath $exe -Destination $Saida -Force
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }

'{0} criado: versão {1}, {2:N0} KB, {3} arquivos embutidos' -f $Saida, $versao, ((Get-Item -LiteralPath $Saida).Length / 1KB), $arquivos.Count
