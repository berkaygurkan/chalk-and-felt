# Şeffaf pencere denemesi: 3 küçük pencere sırayla (her biri 6 sn) ekranın sol üstünde açılır.
# Her pencerede yeşil bir kutu ve sürücü adı var. Kutunun ÇEVRESİ masaüstünü gösteriyorsa o sürücüde şeffaflık çalışıyor; siyahsa çalışmıyor.
$G = "C:\Users\pc\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
$P = "$PSScriptRoot\seffaf_deneme"
foreach ($d in @("vulkan","d3d12","opengl3")) {
  $a = @("--path", "`"$P`"", "--rendering-driver", $d, "--position", "120,120")
  if ($d -eq "opengl3") { $a = @("--rendering-method", "gl_compatibility") + $a }
  Write-Host "Deneniyor: $d"
  Start-Process -FilePath $G -ArgumentList ($a + @("--", "--sure=6")) -Wait
}
