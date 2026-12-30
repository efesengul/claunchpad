# Birim testleri (kısayol okuma, ayarlar, fikir defteri, $L tablosu): powershell -NoProfile -File tests\units.test.ps1
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\panel.ps1') -NoUI
$t = Join-Path $PSScriptRoot '_tmp_units'; if (Test-Path $t) { Remove-Item -Recurse -Force $t }
$fail = 0
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "ok   $name" } else { Write-Host "FAIL $name" -ForegroundColor Red; $script:fail++ } }
# gerçek masaüstü, ikon klasörü, kayıt defteri ve not klasörüne dokunma: hepsi geçici yola çevrilir
$tempBefore = $env:TEMP; $env:TEMP = (New-Item -ItemType Directory -Force "$t\temp").FullName
$desk = (New-Item -ItemType Directory -Force "$t\desk").FullName; $iconDir = (New-Item -ItemType Directory -Force "$t\icons").FullName
$regKey = "HKCU:\Software\Claunchpad-test-$([guid]::NewGuid().ToString('N'))"
$enc = New-Object Text.UTF8Encoding $false
try {
    # ---- $L: iki dilde de aynı anahtarlar, boş metin yok
    # Keys adlı bir metin var: PSBase.Keys. panel.ps1 tabloyu `@{ tr=..; en=.. }[$lang]` ile tek dile indirir: iki dili birden AST'den alınır
    $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '..\panel.ps1'), [ref]$null, [ref]$null)
    $ht = $ast.Find({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$L' }, $true).Right.Find({ param($n) $n -is [Management.Automation.Language.HashtableAst] }, $false)
    $LL = & ([scriptblock]::Create($ht.Extent.Text)); $tr = @($LL.tr.PSBase.Keys); $en = @($LL.en.PSBase.Keys)
    Check "L: iki dil okundu ($($tr.Count) anahtar)" ($tr.Count -gt 50)
    Check 'L: tr ve en anahtarları aynı' (-not (Compare-Object $tr $en))
    Check 'L: boş metin yok' (-not @($tr | Where-Object { [string]::IsNullOrWhiteSpace([string]$LL.tr[$_]) -or [string]::IsNullOrWhiteSpace([string]$LL.en[$_]) }))

    # ---- Get-Pref / Set-Pref (geçici anahtar)
    Check 'Pref: olmayan değer null' ($null -eq (Get-Pref 'Yok'))
    Set-Pref 'A' 'değer ç'; Set-Pref 'A' 'ikinci'; Set-Pref 'B:proje' "x`ny"
    Check 'Pref: yazılan okunur, üzerine yazılır' ((Get-Pref 'A') -eq 'ikinci' -and (Get-Pref 'B:proje') -eq "x`ny")
    Remove-Pref 'A'
    Check 'Pref: silinen null, diğeri duruyor' ($null -eq (Get-Pref 'A') -and (Get-Pref 'B:proje'))

    # ---- Claude simgesi: doğrudan exe, npm kurulumu, kaldırılmış exe
    $npm = "$t\npm\node_modules\@anthropic-ai\claude-code\bin"; New-Item -ItemType Directory $npm, "$t\bin" | Out-Null
    'x' | Out-File "$npm\claude.exe"; 'x' | Out-File "$t\npm\claude.cmd"; 'x' | Out-File "$t\bin\claude.exe"
    Check 'simge: npm kurulumunda paketin exe''si' ((Get-ClaudeIco "$t\npm\claude.cmd", "$t\npm\claude") -eq "$npm\claude.exe")
    Check 'simge: doğrudan exe' ((Get-ClaudeIco "$t\bin\claude.exe") -eq "$t\bin\claude.exe")
    Check 'simge: dosya yoksa boş' (-not (Get-ClaudeIco "$t\yok\claude.exe"))

    # ---- logo: web sitesi simgesi bulunur, indirilen başka projelerin logosu alınmaz
    New-Item -ItemType Directory "$t\logo\a\site", "$t\logo\b\kurulum\x" | Out-Null; 'x' | Out-File "$t\logo\a\site\apple-touch-icon.png"; 'x' | Out-File "$t\logo\b\kurulum\x\logo.png"
    Check 'logo: site simgesi' ((Find-Logo "$t\logo\a" 'a') -eq "$t\logo\a\site\apple-touch-icon.png")
    Check 'logo: kurulum klasörü atlanır' (-not (Find-Logo "$t\logo\b" 'b'))

    # ---- kısayollar: Claude - <ad>.lnk, masaüstü + bir alt klasör
    New-Item -ItemType Directory "$t\p\Ağaç", "$t\p\b", "$desk\Claude WPS" | Out-Null
    Set-Shortcut "$t\p\Ağaç" 'Ağaç ı' 0
    Set-Shortcut "$t\p\b" 'b' 0
    Check 'Lnk: ad ve klasör okundu (Türkçe karakter)' ((Get-Items | Where-Object Name -eq 'Ağaç ı').Dir -eq "$t\p\Ağaç")
    Move-Item -LiteralPath "$desk\Claude - b.lnk" "$desk\Claude WPS\Claude - b.lnk"
    Set-Content "$desk\baska.lnk" 'x'; Set-Content "$desk\Claude WPS\Claude - derin.txt" 'x'
    $its = @(Get-Items)
    Check 'Lnk: alt klasördeki bulundu, Claude - ile başlamayan yok sayıldı' ($its.Count -eq 2 -and ($its | Where-Object Name -eq 'b').Lnk -eq "$desk\Claude WPS\Claude - b.lnk")
    Check 'Lnk: hesap/sekme varsayılan 0, klasör var' ($its[0].Acc -eq 0 -and $its[0].Tab -eq 0 -and $its[0].Exists)
    Remove-Item -Recurse -Force "$t\p\b"
    Check 'Lnk: klasörü silinen Exists=false' (-not ((Get-Items | Where-Object Name -eq 'b').Exists))
    $e = 0; try { Set-Shortcut "$t\yok" 'z' 0 } catch { $e++ }
    Check 'Lnk: olmayan klasör reddedildi' ($e -eq 1)

    Set-Content "$t\p\oyun.html" 'x'; Set-Pref 'Test:oyun' 'oyun.html'
    Check 'Test: sabit sayfa bulunur' ((Get-TestPage 'oyun' "$t\p") -eq "$t\p\oyun.html")
    Set-Pref 'Test:oyun' 'yok.html'; Check 'Test: sayfa yoksa eski yola düşer' (-not (Get-TestPage 'oyun' "$t\p")); Remove-Pref 'Test:oyun'

    # ---- mobilden erişim
    Check 'Mobile: varsayılan kapalı' ((Get-ClaudeCmd 'b' 0 0 '') -notmatch 'remote-control')
    Set-Pref Mobile 1; Update-LnkArgs
    Check 'Mobile: açıkken proje adıyla eklenir' ((Get-ClaudeCmd 'Ağaç ı' 0 0 '--continue').Contains("claude --continue --remote-control 'Ağaç ı' --append-system-prompt-file"))
    $lk = (Get-Items | Where-Object Name -eq 'Ağaç ı')
    Check 'Mobile: kısayol yenilendi, klasör aynı' ((Get-Link $lk.Lnk).Arguments.Contains("--remote-control 'Ağaç ı'") -and $lk.Dir -eq "$t\p\Ağaç")
    Set-Pref 'Args:b' '--rc baska'; Check 'Mobile: ek argümanda varsa ikinci kez eklenmez' ((Get-ClaudeCmd 'b' 0 0 '') -notmatch '--remote-control'); Remove-Pref 'Args:b'
    Set-Pref Mobile m; Check 'Mobile: yalnız ana hesap' ((Get-ClaudeCmd 'b' 0 0 '') -match '--remote-control' -and (Get-ClaudeCmd 'b' 1 0 '') -notmatch '--remote-control' -and -not (Test-Mobile 1))
    Set-Pref Mobile 0; Update-LnkArgs
    Check 'Mobile: kapatınca kısayoldan kalkar' (-not (Get-Link $lk.Lnk).Arguments.Contains('remote-control'))

    # ---- fikir defteri (geçici not klasörü)
    $ideaDir = "$t\defter"; New-Item -ItemType Directory "$ideaDir\notlar", "$ideaDir\medya\n-1", "$ideaDir\atlanan" | Out-Null
    Check 'Ideas: klasör boşken hata yok, sonuç boş' (@(Get-Ideas).Count -eq 0 -and ((Get-IdeaData | ConvertFrom-Json).ideas.Count -eq 0))
    [IO.File]::WriteAllText("$ideaDir\notlar\n-1.md", "---`ndurum: yeni`nbaslik: Bir`netiketler: [a, b]`n---`ngövde", $enc)
    [IO.File]::WriteAllText("$ideaDir\medya\n-1\1.jpg", 'x', $enc); [IO.File]::WriteAllText("$ideaDir\medya\n-1\v.mp4", 'x', $enc)
    $o = (Get-IdeaData | ConvertFrom-Json).ideas
    Check 'IdeaData: etiketler ayrıldı, yalnız görsel medya, platform kimlikten' ($o.tags.Count -eq 2 -and @($o.media).Count -eq 1 -and @($o.media)[0] -eq '1.jpg' -and $o.pl -eq 'n')
    $i = Get-Ideas
    Set-IdeaStatus $i 'vazgecildi'
    Check 'IdeaStatus: durum yazılır, gövde kalır' ((Get-Ideas).Status -eq 'vazgecildi' -and [IO.File]::ReadAllText($i.Path).Contains('baslik: Bir'))
    Set-IdeaStatus $i 'yeni'
    Check 'IdeaStatus: geri alınabilir' ((Get-Ideas).Status -eq 'yeni')
    Check 'IdeaStatus: BOM eklenmedi' ([IO.File]::ReadAllBytes($i.Path)[0] -eq 45)
    $bad = 0; try { Set-IdeaStatus $i 'olmayan' } catch { $bad++ }; Check 'IdeaStatus: geçersiz durum reddedildi' ($bad -eq 1)
} finally {
    $env:TEMP = $tempBefore
    if ($regKey -like '*Claunchpad-test-*' -and (Test-Path -LiteralPath $regKey)) { Remove-Item -LiteralPath $regKey -Recurse -Force }
    Remove-Item -Recurse -Force $t -ErrorAction SilentlyContinue
}
if ($fail) { exit 1 }
