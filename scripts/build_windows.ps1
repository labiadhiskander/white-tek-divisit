# Construction de WHITE-TEK DiVisit pour Windows 11 x64.
# Prérequis : Flutter 3.50 (stable), Visual Studio 2022 « Développement Desktop en C++ »,
# Inno Setup 6 (facultatif, pour l'installeur). À lancer dans PowerShell depuis la racine du dépôt :
#   powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location "$Root\app"

flutter --version
flutter config --enable-windows-desktop
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter build windows --release

$Bundle = "$Root\app\build\windows\x64\runner\Release"
if (-not (Test-Path "$Bundle\divisit.exe")) { throw "Build introuvable : $Bundle" }

New-Item -ItemType Directory -Force "$Root\dist" | Out-Null
$Zip = "$Root\dist\WHITE-TEK-DiVisit-1.0.0-windows-x64-portable.zip"
if (Test-Path $Zip) { Remove-Item $Zip }
Compress-Archive -Path "$Bundle\*" -DestinationPath $Zip
Write-Host "Version portable : $Zip"

$Iscc = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($Iscc) {
  & $Iscc "/DBundleDir=$Bundle" "/DOutDir=$Root\dist" "$Root\installer\windows\divisit.iss"
  Write-Host "Installeur créé dans $Root\dist"
} else {
  Write-Warning "Inno Setup 6 non trouvé : seule la version portable a été produite. https://jrsoftware.org/isdl.php"
}
