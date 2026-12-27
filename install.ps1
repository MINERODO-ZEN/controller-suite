# Links the addon into GMod and copies the module. -Remove undoes both.
param(
    [string]$GMod = $env:GMOD,
    [switch]$Remove
)
$ErrorActionPreference = 'Stop'

if (-not $GMod) {
    $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    $libraries = if ($steam) { Join-Path $steam 'steamapps\libraryfolders.vdf' }
    if ($libraries -and (Test-Path $libraries)) {
        $GMod = Select-String -Path $libraries -Pattern '"path"\s+"(.+)"' |
            ForEach-Object { Join-Path $_.Matches[0].Groups[1].Value.Replace('\\', '\') 'steamapps\common\GarrysMod' } |
            Where-Object { Test-Path (Join-Path $_ 'gmod_win64.exe') } | Select-Object -First 1
    }
    if (-not $GMod) { throw 'Garry''s Mod not found. Pass its folder with -GMod.' }
}

$link = Join-Path $GMod 'garrysmod\addons\consuite'
$bin = Join-Path $GMod 'garrysmod\lua\bin'
$dll = Join-Path $bin 'gmcl_consuite_win64.dll'

if (-not (Test-Path (Join-Path $GMod 'gmod_win64.exe'))) { throw "gmod_win64.exe not found in $GMod" }
if (Get-Process gmod, gmod_win64 -ErrorAction SilentlyContinue) { throw 'Close Garry''s Mod first.' }

$existing = Get-Item $link -ErrorAction SilentlyContinue
if ($existing) {
    if ($existing.LinkType -ne 'Junction') { throw "$link exists and is not a link made by this script." }
    $existing.Delete()
}

if ($Remove) {
    if (Test-Path $dll) { Remove-Item $dll }
    Write-Output 'Removed.'
    return
}

New-Item -ItemType Directory -Force $bin | Out-Null
New-Item -ItemType Junction -Path $link -Target (Join-Path $PSScriptRoot 'addon') | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'module\build\gmcl_consuite_win64.dll') $dll
Write-Output "Installed to $GMod"
