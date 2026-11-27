# Oyunu GİZLİ masaüstünde açıp ekran görüntüsü alır (kullanıcının ekranına pencere çıkmaz, odak çalmaz).
# Kullanım: powershell -File tools\ekran.ps1 -Sahne aim -Cikti C:\...\aim.png
param([string]$Sahne = "menu", [string]$Cikti = "$PSScriptRoot\..\shot_menu.png", [string]$Boyut = "960x540", [string]$Oyun = "pool", [string]$Ek = "")
. "C:\Users\pc\oyun\ofis\tools\gizli_masaustu.ps1"
$godot = "C:\Users\pc\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$proje = (Resolve-Path "$PSScriptRoot\..").Path
$cikti = $Cikti -replace '\\', '/'
$log = "$env:TEMP\bilardo_shot.log"
$procId = Start-GizliMasaustu $godot "--path `"$proje`" --resolution $Boyut -- --shot=$cikti --scene=$Sahne --game=$Oyun $Ek" $proje $log
$t = 0
while ($t -lt 60) {
  Start-Sleep -Milliseconds 500; $t += 0.5
  if (-not (Get-Process -Id $procId -ErrorAction SilentlyContinue)) { break }
}
if (Get-Process -Id $procId -ErrorAction SilentlyContinue) { taskkill /PID $procId /T /F | Out-Null }
if (Test-Path $Cikti) { "OK $Cikti" } else { "YOK"; Get-Content $log -Tail 20 }
