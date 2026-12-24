$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$godot = (Resolve-Path '.tools/engine/Godot_v4.5.1-stable_win64_console.exe').Path
$archive = '.tools/Godot_v4.5.1-stable_export_templates.tpz'
$expected = '8a65c73541184fbcf1a7afedb37c9c15ed0f3babdaafe36ff47ccc515548ac84bc7563ba5b94c253e6085b121ac608b7e03d35dfc0b2c8c690a646a8755b57e5'
if ((Get-FileHash $archive -Algorithm SHA512).Hash -ne $expected) { throw 'Incorrect template archive checksum' }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$folder = New-Item -ItemType Directory -Force '.tools/engine/editor_data/export_templates/4.5.1.stable'
New-Item -ItemType File -Force '.tools/engine/_sc_' | Out-Null
New-Item -ItemType Directory -Force build | Out-Null
$zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $archive))
try {
    foreach ($file in 'windows_release_x86_64.exe','windows_debug_x86_64.exe','version.txt') {
        $entry = $zip.GetEntry("templates/$file")
        if ($entry) { [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $folder.FullName $file), $true) }
    }
} finally { $zip.Dispose() }
& $godot --headless --path sim --import
if ($LASTEXITCODE) { throw 'Import failed' }
& $godot --headless --path sim --export-release "Windows Desktop" ../build/Birch.exe
if ($LASTEXITCODE) { throw 'Export failed' }
Get-Item build/Birch.exe
