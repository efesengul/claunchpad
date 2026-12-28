# Devriye geri yazma testi: powershell -NoProfile -File tests\patrol.test.ps1
# 30.11'deki veri kaybı senaryosu: projede junction var, çalışma kopyasında yok; geri yazma junction hedefini boşaltmamalı
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\panel.ps1') -NoUI
$t = Join-Path $PSScriptRoot '_tmp_patrol'
function Clear-Tmp { if (Test-Path $t) { cmd /c rmdir /s /q "$t" } }   # rmdir junction'ın içine girmez; Remove-Item -Recurse girebilir
$fail = 0
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "ok   $name" } else { Write-Host "FAIL $name" -ForegroundColor Red; $script:fail++ } }

Clear-Tmp
New-Item -ItemType Directory "$t\target\sub", "$t\work\keep", "$t\work\real", "$t\proj\keep", "$t\proj\gone\deep", "$t\proj\node_modules\x" | Out-Null
'precious' | Out-File "$t\target\sub\a.txt"
'new' | Out-File "$t\work\keep\new.txt"; 'claude' | Out-File "$t\work\real\c.txt"; 'rapor' | Out-File "$t\work\DEVRIYE-RAPOR.md"
'old' | Out-File "$t\proj\stale.txt"; 'nm' | Out-File "$t\proj\node_modules\x\i.js"
cmd /c mklink /J "$t\proj\tools" "$t\target" | Out-Null            # kopyada olmayan junction
cmd /c mklink /J "$t\proj\gone\deep\j" "$t\target" | Out-Null      # silinecek klasörün içindeki junction
cmd /c mklink /J "$t\proj\real" "$t\target" | Out-Null             # kopyada aynı adla gerçek klasör var

$rc = Sync-Tree "$t\work" "$t\proj" @()
Check "robocopy başarılı ($rc)" ($rc -lt 8)
Check 'junction hedefi duruyor' (Test-Path "$t\target\sub\a.txt")
Check 'junction hedefine yazılmadı' (-not (Test-Path "$t\target\c.txt"))
Check 'junction korunuyor' (Test-Path "$t\proj\tools\sub\a.txt")
Check 'yeni dosya işlendi' (Test-Path "$t\proj\keep\new.txt")
Check 'projede hiçbir dosya silinmedi' (Test-Path "$t\proj\stale.txt")
Check 'node_modules korunuyor' (Test-Path "$t\proj\node_modules\x\i.js")
Check 'devriye raporu projeye işlenmedi' (-not (Test-Path "$t\proj\DEVRIYE-RAPOR.md"))

Check 'VERDICT OK' (Test-Verdict "rapor`nVERDICT: OK")
Check 'VERDICT REJECT' (-not (Test-Verdict "VERDICT: OK ya da REJECT`nVERDICT: REJECT - bozuk"))
Check 'VERDICT alıntısı' (-not (Test-Verdict "şunu ekle: VERDICT: OK  ya da  VERDICT: REJECT"))

# çakışma: yalnızca iki tarafta da değişen dosya; plan satırları ve sıra
foreach ($d in 'w', 'b', 'd') { New-Item -ItemType Directory "$t\c\$d\s" | Out-Null; foreach ($n in 'iki', 'gece', 'kullanici') { '0' | Out-File "$t\c\$d\s\$n.txt" } }
'gece' | Out-File "$t\c\w\s\iki.txt"; 'gece' | Out-File "$t\c\w\s\gece.txt"; 'yeni' | Out-File "$t\c\w\yeni.txt"; 'k' | Out-File "$t\c\d\s\iki.txt"; 'k' | Out-File "$t\c\d\s\kullanici.txt"
Check 'çakışma: yalnız iki tarafta değişen' ((@(Get-Conflicts "$t\c\w" "$t\c\b" "$t\c\d" @()) -join ',') -eq 's\iki.txt')
'yeni 2' | Out-File "$t\c\d\yeni.txt"
Check 'çakışma: iki tarafta ayrı yeni dosya' (@(Get-Conflicts "$t\c\w" "$t\c\b" "$t\c\d" @()) -contains 'yeni.txt')
Check 'plan işleri' ((@(Get-PlanTasks "x`r`n- [ ] bir {0}`r`n- [x] biten`r`n- [ ] iki`r`n- [ ] üç" 2) -join '|') -eq 'bir {0}|iki')
New-Item -ItemType Directory "$t\son\2026-01-01_0100\A", "$t\son\2026-01-02_0100\A", "$t\son\2026-01-03_0100\B" | Out-Null; 'r' | Out-File "$t\son\2026-01-01_0100\A\DEVRIYE-RAPOR.md"
Check 'son devriye: raporsuz gece sayılmaz' ((Get-LastPatrol 'A' "$t\son") -eq '2026-01-01_0100' -and (Get-LastPatrol 'B' "$t\son") -eq '')

# açık oturum: yalnızca yeni konuşma kaydı meşgul sayılır
$cj = "$t\ev\.claude-2\projects\$(Encode-ClaudePath "$t\proj")"; New-Item -ItemType Directory $cj | Out-Null; 'x' | Out-File "$cj\a.jsonl"
Check 'meşgul: yeni konuşma' (Test-ProjectBusy "$t\proj" "$t\ev")
(Get-Item "$cj\a.jsonl").LastWriteTime = (Get-Date).AddHours(-1)
Check 'meşgul değil: eski konuşma' (-not (Test-ProjectBusy "$t\proj" "$t\ev"))
# uzak sürüm: güncel, geride, uzaksız
$ErrorActionPreference = 'Continue'   # git bilgi satırlarını stderr'e yazar
$g = "$t\git"; New-Item -ItemType Directory $g | Out-Null
git init -q --bare -b main "$g\uzak.git" 2>$null; git clone -q "$g\uzak.git" "$g\a" 2>$null
function Add-Commit($d, $m) { git -C $d -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m $m 2>$null }
git -C "$g\a" checkout -q -B main 2>$null; Add-Commit "$g\a" 1; git -C "$g\a" push -q origin main 2>$null
git clone -q "$g\uzak.git" "$g\b" 2>$null
Check 'uzak: güncel klasör' (-not (Test-ProjectBehind "$g\b"))
Add-Commit "$g\b" yerel; Check 'uzak: yerel ilerideyse sorun yok' (-not (Test-ProjectBehind "$g\b"))
Add-Commit "$g\a" 2; git -C "$g\a" push -q origin main 2>$null
Check 'uzak: geride kalan klasör' (Test-ProjectBehind "$g\b")
Check 'uzak: depo değilse engel yok' (-not (Test-ProjectBehind "$t\work"))
$ErrorActionPreference = 'Stop'

# adım akışı: plan, iki iş; ilk hata durdurur (gerçek Claude ve kayıt defteri yok)
function Get-Pref { 'x' }; function Set-Pref { }
$script:calls = @(); $script:failAt = 0
function Invoke-PatrolStep($it, $work, $prompt, $log, $minutes, $model) { $script:calls += Split-Path $log -Leaf; if ($calls.Count -eq 1) { "- [ ] a`n- [ ] b" | Out-File "$t\work\DEVRIYE-PLAN.md" -Encoding utf8 }; if ($calls.Count -eq $failAt) { 'hata' } }
$e = Invoke-PatrolWork $null "$t\work" 'p' "$t\claude" 'm' 'x'
Check 'akış: plan + iki iş' (-not $e -and ($calls -join ',') -eq 'claude-1.txt,claude-1-1.txt,claude-1-2.txt')
$script:calls = @(); $script:failAt = 2; $e = Invoke-PatrolWork $null "$t\work" 'p' "$t\claude" 'm' 'x'
Check 'akış: hatada durur' ($e -eq 'hata' -and $calls.Count -eq 2)

Check 'yer ölçümü' ((Get-TreeBytes "$t\work") -gt 0)

# eski kayıt temizliği: yeni koşu + en yeni 1 eski kalır; başka proje, briefing ve junction hedefi kalır
$pr = "$t\patrol"
foreach ($d in '2026-01-01_0100', '2026-01-02_0100', '2026-01-03_0100', '2026-01-04_0100') { New-Item -ItemType Directory "$pr\$d\A\onceki", "$pr\$d\B" | Out-Null; 'b' | Out-File "$pr\$d\SABAH-BRIEFING.md" }
cmd /c mklink /J "$pr\2026-01-01_0100\A\onceki\j" "$t\target" | Out-Null
'işlendi' | Out-File "$pr\2026-01-01_0100\A\DEVRIYE-RAPOR.md"; New-Item -ItemType Directory "$pr\2026-01-02_0100\A\calisma" | Out-Null; 'bekliyor' | Out-File "$pr\2026-01-02_0100\A\calisma\DEVRIYE-RAPOR.md"
Remove-OldPatrols 'A' "$pr\2026-01-04_0100" $pr
Check 'temizlik: en yeni eski kayıt kalır' (Test-Path "$pr\2026-01-03_0100\A")
Check 'temizlik: daha eskiler silinir' (-not (Test-Path "$pr\2026-01-02_0100\A") -and -not (Test-Path "$pr\2026-01-01_0100\A"))
Check 'temizlik: yeni koşu kalır' (Test-Path "$pr\2026-01-04_0100\A")
Check 'temizlik: başka proje kalır' (Test-Path "$pr\2026-01-01_0100\B")
Check 'temizlik: briefing kalır' (Test-Path "$pr\2026-01-01_0100\SABAH-BRIEFING.md")
Check 'temizlik: işlenen raporu kalır' ((Get-Content "$pr\2026-01-01_0100\A-DEVRIYE-RAPOR.md") -eq 'işlendi')
Check 'temizlik: işlenmeyen raporu kalır' ((Get-Content "$pr\2026-01-02_0100\A-DEVRIYE-RAPOR.md") -eq 'bekliyor')
Check 'temizlik: junction hedefi duruyor' (Test-Path "$t\target\sub\a.txt")

Clear-Tmp
if ($fail) { Write-Host "$fail test düştü" -ForegroundColor Red; exit 1 } else { Write-Host 'hepsi geçti' }
