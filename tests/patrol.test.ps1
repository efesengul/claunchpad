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
# boşta duran oturum: dosya yeni ama son gerçek mesaj eski
function Rec([string]$type, [int]$min, [string]$x) { "{`"type`":`"$type`",$x`"timestamp`":`"$((Get-Date).ToUniversalTime().AddMinutes(-$min).ToString('yyyy-MM-ddTHH:mm:ss.fffZ'))`"}" }
function Busy([string[]]$l) { [IO.File]::WriteAllLines("$cj\a.jsonl", $l); Test-ProjectBusy "$t\proj" "$t\ev" }
$end = '"stop_reason":"end_turn",'
Check 'meşgul değil: boşta oturum sıkıştırma ve ek yazdı' (-not (Busy @((Rec assistant 90 $end), (Rec user 1 '"isCompactSummary":true,'), (Rec attachment 1), (Rec system 1), '{"type":"cost-state"}')))
Check 'meşgul: son mesaj yeni' (Busy @((Rec assistant 90 $end), (Rec user 3)))
Check 'meşgul: uzun süren araç' (Busy @((Rec assistant 45 '"stop_reason":"tool_use",'), '{"type":"cost-state"}'))
# hesap sırası: limit dolunca ötekine geçer, yenilenince döner
& { $script:spent = @{}; $accNoted = @{}; $calls = [Collections.ArrayList]@(); $it = [pscustomobject]@{ Name = 'x'; Dir = "$t\proj"; Acc = 1 }
    function Get-PatrolAccs { 1, 0 }; function Copy-ClaudeHistory { }; function Test-Mobile { $false }; function Add-Issue { }
    function Invoke-PatrolClaude($d, $p, $acc) { [void]$calls.Add($acc); if ($acc -eq 1 -and $script:full) { "You've hit your 5-hour limit · resets $((Get-Date).AddHours(2).ToString('h:mmtt', [Globalization.CultureInfo]::InvariantCulture).ToLower())" } }
    $script:full = $true; $null = Invoke-PatrolStep $it 'w' 'p' 'l' 1 'opus'; $null = Invoke-PatrolStep $it 'w' 'p' 'l' 1 'opus'
    Check 'limit: öteki hesaba geçer, dolu hesap yeniden denenmez' (($calls -join ',') -eq '1,0,0')
    $script:full = $false; $script:spent[1] = (Get-Date).AddMinutes(-1); $null = Invoke-PatrolStep $it 'w' 'p' 'l' 1 'opus'
    Check 'limit: yenilenince ilk hesaba döner' ($calls[3] -eq 1)
    $script:spent = @{} }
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
# süre aşımı: biten iş kaybolmaz (Add-Issue sahte: gerçek SORUNLAR.md'ye yazılmasın)
$addIssue = ${function:Add-Issue}; function Add-Issue($name, $text) { $script:notes += $text }
function Invoke-PatrolStep($it, $work, $prompt, $log, $minutes, $model) { $script:calls += Split-Path $log -Leaf; if ($calls.Count -eq 1) { $plan | Out-File "$t\work\DEVRIYE-PLAN.md" -Encoding utf8 }; $errs[$calls.Count - 1] }
function Invoke-Flow([string]$plan, $errs, [string]$prio = 'm') { $script:calls = @(); $script:notes = @(); Invoke-PatrolWork $null "$t\work" 'p' "$t\claude" $prio 'x' }
$to = 'timeout (90 min)'; $three = "- [ ] a`n- [ ] b {0}`n- [ ] c"
$e = Invoke-Flow $three @($null, $null, $to, $null)
Check 'süre: ikinci iş zaman aşımı, üçüncü iş yapılır, sonuç hata değil' (-not $e -and $calls.Count -eq 4 -and ($cutTasks -join ',') -eq 'b {0}' -and $notes.Count -eq 1 -and $notes[0] -like "*$to*b {0}")
Check 'süre: briefing iş sayısı' ($taskInfo -eq '2/3')
$e = Invoke-Flow '- [ ] a' @($null, $to)
Check 'süre: tek iş zaman aşımı, sonuç hata' ($e -eq $to -and $calls.Count -eq 2)
$e = Invoke-Flow $three @($null, $to, 'hata')
Check 'süre: sonraki başka hata yine durdurur' ($e -eq 'hata' -and $calls.Count -eq 3)
$e = Invoke-Flow $three @($to)
Check 'süre: plan adımı zaman aşımı hatadır, eski yarım iş taşınmaz' ($e -eq $to -and $calls.Count -eq 1 -and -not $cutTasks)
$e = Invoke-Flow $three @($to) 'l'
Check 'süre: tek adımlı düşük öncelik hatadır' ($e -eq $to -and $calls.Count -eq 1)
Check 'süre: yarım iş kontrol istemine girer' (($L.pCutCheck -f ('b {0}', 'c' -join ' | ')) -like '*b {0} | c*')
${function:Add-Issue} = $addIssue

# briefing özeti: tablo, sıra (işlenmeyen üstte), "sabah şuna bak" satırı; Get-PrevPatrols durumu okumayı sürdürür
$rows = @(
    [pscustomobject]@{ Name = 'Tamam'; Status = ($L.pDone -f 'C:\x\onceki'); Tasks = '3/4'; Time = ($L.pMin -f 57); Who = 'opus · .claude'; Look = (Get-LookLine "# Rapor`r`n`r`n**Sabah önce şuna bak:** ``a.md``, **ilk** tablo.`r`n`r`n**Sabah şuna bak:** b.md") }
    [pscustomobject]@{ Name = 'Atlanan'; Status = $L.pBehind; Tasks = ''; Time = $(if ($false) { 1 }); Who = ''; Look = '' }
    [pscustomobject]@{ Name = 'Hatali'; Status = ($L.pFail -f "timeout (45 min) · $($L.pNotApplied -f 'C:\x\calisma')"); Tasks = '0/3'; Time = ($L.pMin -f 45); Who = 'haiku · .claude'; Look = 'c.md' })
$top = Format-BriefTop $rows; $tl = @($top -split "`r`n" | Where-Object { $_ }); $st = $L.pSumStates -split '\|'
$cell = { param($i) (($tl[$i].Trim('|') -split '\|') | ForEach-Object { $_.Trim() }) -join ';' }
Check 'özet: başlık ve sıra (hata, atlandı, işlendi)' ((& $cell 0) -eq ($L.pSumCols -replace '\|', ';') -and $tl[1] -match '^[|-]+$' -and
    (& $cell 2) -eq "Hatali;$($st[0]);0/3;$($L.pMin -f 45);haiku · .claude" -and (& $cell 3) -eq "Atlanan;$($st[2]);–;–;–" -and (& $cell 4) -eq "Tamam;$($st[3]);3/4;$($L.pMin -f 57);opus · .claude")
Check 'özet: sütunlar hizalı' (@($tl[0..4] | ForEach-Object Length | Select-Object -Unique).Count -eq 1)
Check 'özet: proje başına tek satır' ($tl.Count -eq 8 -and $tl[5] -like '- `*`*Hatali:`*`* *timeout (45 min)* · c.md' -and $tl[6] -eq "- **Atlanan:** $($L.pBehind)" -and $tl[7] -eq '- **Tamam:** `a.md`, **ilk** tablo.')
Check 'özet: bekleyen durumlar' ((Get-BriefState ($L.pHeld -f 'x')) -eq 1 -and (Get-BriefState ($L.pConflict -f 'a', 'x')) -eq 1 -and (Get-BriefState $L.pBusy) -eq 2 -and (Get-BriefState $L.pEmpty) -eq 2)
Check 'bak satırı: başlık altındaki satır, bağlantı düz metin' ((Get-LookLine "x`n### Sabah önce buna bak`n`n[a/b.md](a/b.md): son bölüm.`n`n### Sonraki") -eq 'a/b.md: son bölüm.')
Check 'bak satırı: İngilizce' ((Get-LookLine "Look here first: index.html`r`nx") -eq 'index.html')
Check 'bak satırı: yoksa ya da boşsa boş' (-not (Get-LookLine "# Rapor`nbitti") -and -not (Get-LookLine "### Sabah şuna bak`n`n### Ne değişti") -and -not (Get-LookLine "**Sabah şuna bak:**`n`n## Ne değişti") -and -not (Get-LookLine ''))
$oldRoot = $patrolRoot; $patrolRoot = "$t\brief"; New-Item -ItemType Directory "$patrolRoot\2026-01-01_0100" | Out-Null
[IO.File]::WriteAllText("$patrolRoot\2026-01-01_0100\SABAH-BRIEFING.md", "# b`r`n$top`r`n---`r`n## Hatali`r`n**$($rows[2].Status)**  ·  x`r`n`r`nrapor`r`n")
Check 'özet: Get-PrevPatrols durumu okur' ((Get-PrevPatrols 'Hatali' 'Hatali' '') -eq "2026-01-01_0100: $($rows[2].Status)")
$patrolRoot = $oldRoot

# telefondan izlenen oturum: durum kancası ve bitiş kararı (gerçek Claude yok, yerine bekleyen bir süreç)
Remove-Item function:Get-Pref; function Get-Pref { }
$env:CLAUNCHPAD_STEP = "$t\durum"
function Step($h) { $h | ConvertTo-Json -Compress -Depth 4 | powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot '..\panel.ps1') -StepHook; ([string](Get-Content "$t\durum" -Raw -Encoding UTF8) -split "`n")[0] }
Check 'durum: mesaj gelince sürüyor' ((Step @{ hook_event_name = 'UserPromptSubmit' }) -eq 'busy')
Check 'durum: arka plan işi varken bitmedi' ((Step @{ hook_event_name = 'Stop'; background_tasks = @(@{ id = 'a' }) }) -eq 'bg')
Check 'durum: bitti' ((Step @{ hook_event_name = 'Stop'; background_tasks = @(); last_assistant_message = 'son' }) -eq 'done')
Remove-Item env:CLAUNCHPAD_STEP
$slp = Start-Process ping.exe -ArgumentList '-n 60 127.0.0.1' -WindowStyle Hidden -PassThru; $null = $slp.Handle
function Wait-Fake([string]$s) { [IO.File]::WriteAllText("$t\durum", $s); [string](Wait-PatrolSession $slp "$t\durum" "$t\adim.txt" 1 1 1 1) }
Check 'oturum: başlamadıysa gizli kipe düşer' ((Wait-Fake '') -eq 'nostart')
Check 'oturum: bitince cevap kayda yazılır' (-not (Wait-Fake "done`nson söz") -and (Get-Content "$t\adim.txt" -Encoding UTF8) -eq 'son söz')
Check 'oturum: limit hatası hesap değiştirir' ((Wait-Fake "fail`nrate_limit  resets 1:40pm") -match $limitRx)
$slp.Kill(); $slp.WaitForExit()
Check 'oturum: kapanırsa hata' ((Wait-Fake "busy`n") -like 'exit*')
Check 'oturum adları' ((('claude-1.txt', 'claude-1-2.txt', 'claude-2.txt' | ForEach-Object { Get-StepLabel "C:\x\$_" }) -join ',') -eq "$($L.pMobPlan),$($L.pMobTask) 2,$($L.pMobCheck)")

# klasör güveni: yalnızca aslına güvenilen projenin kopyası işaretlenir, dosyanın kalanı bozulmaz
$cfg = "$t\ayar.json"; $e0 = "{`n  `"a`": 1,`n  `"projects`": {`n    `"C:/p/evet`": {`n      `"x`": [],`n      `"hasTrustDialogAccepted`": true`n    },`n    `"C:/p/hayir`": {`n      `"hasTrustDialogAccepted`": false`n    }`n  },`n  `"z`": `"ü`"`n}"
[IO.File]::WriteAllText($cfg, $e0)
Check 'güven: güvenilmeyen projeye dokunulmaz' (-not (Set-CopyTrust 'C:\p\hayir' 'C:\k\h' $cfg @($cfg)) -and [IO.File]::ReadAllText($cfg) -ceq $e0)
Check 'güven: bilinmeyen projeye dokunulmaz' (-not (Set-CopyTrust 'C:\p\eve' 'C:\k\h' $cfg @($cfg)) -and [IO.File]::ReadAllText($cfg) -ceq $e0)
$r1 = Set-CopyTrust 'C:\p\evet' 'C:\k\e' $cfg @($cfg); $j = [IO.File]::ReadAllText($cfg) | ConvertFrom-Json
Check 'güven: kopya işaretlenir, kalanı aynı' ($r1 -and $j.projects.'C:/k/e'.hasTrustDialogAccepted -and -not $j.projects.'C:/p/hayir'.hasTrustDialogAccepted -and $j.z -eq 'ü' -and @($j.projects.PSObject.Properties).Count -eq 3)
[IO.File]::WriteAllText($cfg, $e0); $r2 = Set-CopyTrust 'C:\p\evet' 'C:\p\hayir' $cfg @($cfg); $j = [IO.File]::ReadAllText($cfg) | ConvertFrom-Json
Check 'güven: önceki "false" kaydı düzelir' ($r2 -and $j.projects.'C:/p/hayir'.hasTrustDialogAccepted -and @($j.projects.PSObject.Properties).Count -eq 2)
Check 'güven: kilit ve geçici dosya kalmaz' (-not (Test-Path "$cfg.lock") -and -not (Test-Path "$cfg.claunchpad.tmp"))

# meşgul proje: önce yüksek önceliklilerin ardına, ikinci kez en sona
& { function Get-Prio($n) { $n.Substring(0, 1) }
    $q = 'f1', 'h1', 'm1', 'l1' | ForEach-Object { [pscustomobject]@{ Name = $_ } }
    Check 'meşgul proje düşük önceliklilerden önce' (((Add-Late $q 0 $q[0] $false).Name -join ' ') -eq 'f1 h1 f1 m1 l1')
    Check 'yine meşgulse en sona' (((Add-Late $q 0 $q[0] $true).Name -join ' ') -eq 'f1 h1 m1 l1 f1') }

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
