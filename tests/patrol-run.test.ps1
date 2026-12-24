# Devriye çalıştırma testi: powershell -NoProfile -File tests\patrol-run.test.ps1
# git işaretçileri, limit ayrıştırma, oturumu sürdürme, çakışma, paralel seçici. Sahte claude kullanır; ayarlar bellekte, kayıt defterine ve gerçek projelere dokunmaz
# hızlı koşu: -Part birim ve -Part uctan aynı anda iki pencerede çalıştırılabilir; -Part yoksa hepsi
param([ValidateSet('', 'birim', 'uctan')][string]$Part = '')
$envKeep = @{}; foreach ($n in 'CLAUNCHPAD_GUARD_ROOT', 'CLAUNCHPAD_GUARD_DENY', 'CLAUDE_CONFIG_DIR', 'PATH', 'TEMP', 'TMP', 'TMPDIR', 'GIT_CONFIG_GLOBAL') { $envKeep[$n] = [Environment]::GetEnvironmentVariable($n) }
. (Join-Path $PSScriptRoot '..\panel.ps1') -NoUI
$t = Join-Path ([IO.Path]::GetTempPath()) "claunchpad-run-$PID"; $null = New-Item -ItemType Directory -Force $t; $t = (Get-Item -LiteralPath $t).FullName
$prefs = @{}
function Get-Pref([string]$n) { $prefs[$n] }
function Set-Pref([string]$n, $v) { $prefs[$n] = $v }
function Remove-Pref([string]$n) { $prefs.Remove($n) }
$fail = 0; $accReal = ${function:Get-AccDir}
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "ok   $name" } else { Write-Host "FAIL $name" -ForegroundColor Red; $script:fail++ } }
function New-Repo([string]$d) {
    $null = New-Item -ItemType Directory -Force $d; git -C $d init -q
    git -C $d -c user.name=Test -c user.email=test@example.invalid commit -q --allow-empty -m ilk }
function Add-Commit([string]$d) { $o = $ErrorActionPreference; $ErrorActionPreference = 'SilentlyContinue'; git -C $d -c user.name=Test -c user.email=test@example.invalid commit -q --allow-empty -m kopyadan 2>&1 | Out-Null; $rc = $LASTEXITCODE; $ErrorActionPreference = $o; $rc }

if ($Part -ne 'uctan') {
# ---------- git işaretçileri: kopyadaki commit asıl depoya yazılmamalı ----------
$p = "$t\proj"; New-Repo "$p\ana"
foreach ($w in 'dal', 'derin\ic\dal2') { git -C "$p\ana" worktree add -q "$p\$w" -b (Split-Path $w -Leaf) 2>&1 | Out-Null }
$null = New-Item -ItemType Directory -Force "$p\alt"; [IO.File]::WriteAllText("$p\alt\.git", "gitdir: ../ana/.git/modules/alt`n")
$ref = { (git -C "$p\ana" for-each-ref '--format=%(refname) %(objectname)') -join '|' }; $once = & $ref
$c = "$t\kopya"; Copy-Tree $p $c
$null = Repair-GitLinks $c @(@{ From = $p; To = $c })
Check 'worktree: kopyada commit atılabiliyor' ((Add-Commit "$c\dal") -eq 0 -and (Add-Commit "$c\derin\ic\dal2") -eq 0)
Check 'worktree: asıl deponun dalları değişmedi' ((& $ref) -eq $once)
Check 'worktree: commit kopyanın deposuna gitti' ((git -C "$c\ana" rev-parse dal) -ne (git -C "$p\ana" rev-parse dal))
Check 'worktree: göreli submodule işaretçisi aynı' ((Get-Content -Raw "$c\alt\.git") -eq "gitdir: ../ana/.git/modules/alt`n")
$c2 = "$t\kok"; Copy-Tree "$p\dal" $c2
$out = @(Repair-GitLinks $c2 @(@{ From = "$p\dal"; To = $c2 }))
Check 'kök worktree: dışarıyı gösteren işaretçi bildirildi' (@($out | Where-Object Cut).Count -eq 1)
Check 'kök worktree: git kopyada çalışmıyor, asıl depo aynı' ((Add-Commit $c2) -ne 0 -and (& $ref) -eq $once)
$dalPtr = [IO.File]::ReadAllText("$p\dal\.git"); 'yeni' | Out-File "$c\dal\yeni.txt"
$null = Sync-Tree $c $p @()
Check 'geri yazma: işaretçi asıl depoyu göstermeye devam ediyor, yeni dosya geldi' ([IO.File]::ReadAllText("$p\dal\.git") -eq $dalPtr -and (Test-Path "$p\dal\yeni.txt") -and (git -C "$p\dal" rev-parse --abbrev-ref HEAD) -eq 'dal')

$cf = "$t\ayar"; New-Repo $cf; git -C $cf config core.worktree ($cf -replace '\\', '/'); $cfg = "$cf\.git\config"; $eski = [datetime]'2026-01-01T10:00:00Z'; (Get-Item $cfg).LastWriteTimeUtc = $eski; $old = [IO.File]::ReadAllText($cfg)
Copy-Tree $cf "$t\ayar-k"; $gl = @(Repair-GitLinks "$t\ayar-k" @(@{ From = $cf; To = "$t\ayar-k" })); $mid = [IO.File]::ReadAllText("$t\ayar-k\.git\config"); Restore-GitLinks "$t\ayar-k" $gl
Check 'geri yazma: dönen git ayarının saati de eski, kullanıcının sonraki değişikliğini ezmez' ($mid -ne $old -and [IO.File]::ReadAllText("$t\ayar-k\.git\config") -eq $old -and [Math]::Abs(((Get-Item "$t\ayar-k\.git\config").LastWriteTimeUtc - $eski.ToUniversalTime()).TotalSeconds) -lt 3)

# ---------- hesap e-postası ----------
function Get-AccDir([int]$a) { "$t\acc$a" }
foreach ($a in 1, 2) { $null = New-Item -ItemType Directory -Force "$t\acc$a" }
[IO.File]::WriteAllText("$t\acc1\.claude.json", '{"projects":{"C:/A/x":{"n":1},"c:/a/x":{"n":2}},"oauthAccount":{"emailAddress":"ornek@example.invalid"}}')
[IO.File]::WriteAllText("$t\acc2\.claude.json", '{bozuk')
Check 'e-posta: yalnız harf büyüklüğü farklı anahtarlar' ((Get-AccEmail 1) -eq 'ornek@example.invalid')
Check 'e-posta: bozuk dosyada boş' (-not (Get-AccEmail 2))
[IO.File]::WriteAllText("$t\acc2\.claude.json", '{"oauthAccount":{"emailAddress":"b@example.invalid"}}')
Check 'e-posta: boş sonuç önbelleğe girmedi' ((Get-AccEmail 2) -eq 'b@example.invalid')

# ---------- claude kurulu değilse ----------
$pk = $env:PATH; $env:PATH = "$env:SystemRoot\System32"; $script:asked = ''
$no = Test-ClaudeReady { param($m) $script:asked = $m; $false }; $yes = Test-ClaudeReady { $true }; $env:PATH = $pk
Check 'claude yoksa: kurulum adresiyle sorar, yanıta uyar' (-not $no -and $yes -and $asked -match 'https://claude.com/claude-code')
# ---------- özet ve bitiş saati ----------
$bad = foreach ($v in $null, '', 'x', 0) { $prefs['PatrolParallel'] = $v; Get-PatrolMax }; $prefs['PatrolParallel'] = 9
Check 'paralel ayar: en çok 5, bozuk ya da boşsa 1' ((Get-PatrolMax) -eq 5 -and ($bad -join '') -eq '1111')
$prefs['PatrolParallel'] = 3; $pt = Get-PatrolPlanText @([pscustomobject]@{ Acc = 0 }, [pscustomobject]@{ Acc = 0 })
Check 'özet: sayılar var, e-posta yok' ($pt -match '\b2\b' -and $pt -match '\b3\b' -and $pt -notmatch '@'); $prefs.Clear()
$ak = [datetime]'2026-12-24T23:00'
Check 'bitiş saati: gece yarısını aşar, bozuk değer yok sayılır' ((Get-PatrolUntil '07:30' $ak) -eq [datetime]'2026-12-25T07:30' -and (Get-PatrolUntil '23.30' $ak) -eq [datetime]'2026-12-24T23:30' -and $null -eq (Get-PatrolUntil '25:00' $ak) -and $null -eq (Get-PatrolUntil '' $ak))
# ---------- limit metni ----------
$ara = [datetime]'2026-12-24T09:00:00'
Check 'sıfırlanma: aralıkta "Jan 2" gelecek yıl' ((Get-ResetTime @('resets Jan 2, 9am') $ara) -eq [datetime]'2027-01-02T09:00:00')
Check 'sıfırlanma: bugün ve ertesi gün' ((Get-ResetTime @('resets 3pm (Europe/Istanbul)') $ara) -eq [datetime]'2026-12-24T15:00:00' -and (Get-ResetTime @('resets 6:10am') $ara) -eq [datetime]'2026-12-25T06:10:00')
Check 'sıfırlanma: az önce geçmiş tarih gelecek yıla atılmaz' ((Get-ResetTime @('resets Dec 24, 8am') $ara) -eq [datetime]'2026-12-24T08:00:00')
Check 'sıfırlanma: saat yoksa boş' ($null -eq (Get-ResetTime @('weekly limit') $ara))
foreach ($m in "You've hit your 5-hour limit · resets 8:50am (Europe/Istanbul)", "You're out of extra usage · resets 11:30am", 'Claude usage limit reached.') { Check "hata türü: limit ($m)" ((Get-FailKind $m) -eq 'limit') }
foreach ($m in 'API Error: Server is temporarily limiting requests (not your usage limit) · Rate limited', 'API Error: 529 overloaded_error', 'API Error: Connection error.') { Check "hata türü: geçici ($m)" ((Get-FailKind $m) -eq 'soft') }
Check 'hata türü: limit, yanında 429 olsa da' ((Get-FailKind 'exit 1: Claude usage limit reached 429') -eq 'limit')
Check 'hata türü: "rate limit reached" geçici' ((Get-FailKind 'API Error: 429 rate limit reached') -eq 'soft')
Check 'hata türü: ötekiler' (-not (Get-FailKind '') -and -not (Get-FailKind 'timeout (45 min)') -and -not (Get-FailKind 'exit 1: SyntaxError'))

}
# ---------- sahte claude ----------
$fake = "$t\bin"; $null = New-Item -ItemType Directory -Force $fake, "$t\sahte"
[IO.File]::WriteAllText("$fake\claude.cmd", "@powershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0sahte.ps1`" %*`r`n@exit /b %ERRORLEVEL%`r`n")
[IO.File]::WriteAllText("$fake\sahte.ps1", @'
$in = [Console]::In.ReadToEnd(); $d = $env:SAHTE_DIR; $k = Split-Path (Split-Path (Get-Location)) -Leaf
$n = @(Get-ChildItem $d -Filter "$k-*.txt").Count + 1; [IO.File]::WriteAllText("$d\$k-$n.txt", "$args`n$in")
$plan = "$d\$k.plan"; $s = [string]$(if (Test-Path $plan) { @(Get-Content $plan)[$n - 1] })
if ($s) { @{ is_error = $true; subtype = 'success'; result = $s } | ConvertTo-Json -Compress; exit 1 }
if ($env:SAHTE_SN) { Start-Sleep -Seconds $env:SAHTE_SN }
$c = (Get-Location).Path
if (Test-Path "$d\$k.onay") { if ($in -notmatch 'VERDICT: OK') { Set-Content "$c\DEVRIYE-RAPOR.md" "# rapor`n**VERDICT: OK**"; Set-Content "$c\kontrolsuz.txt" 'x' } }
elseif ($in -match 'VERDICT: OK') { Add-Content "$c\DEVRIYE-RAPOR.md" "`nVERDICT: OK" } else { Set-Content "$c\DEVRIYE-RAPOR.md" '# rapor <b>x</b>'; Set-Content "$c\eklenen-$k.txt" 'yeni'
    if (Test-Path "$c\dal\.git") { git -C "$c\dal" commit -q --allow-empty -m devriyeden; git -C $c commit -q --allow-empty -m koke } }
@{ is_error = $false; result = 'Added rate limit middleware' } | ConvertTo-Json -Compress
'@)
$env:SAHTE_DIR = "$t\sahte"; $env:PATH = "$fake;$env:PATH"; $claudeExe = "$fake\claude.cmd"
$patrolRoot = "$t\Devriye"; $run = "$patrolRoot\2026-01-01_0100"; $null = New-Item -ItemType Directory -Force $run; $guardSet = "$run\guard.json"; [IO.File]::WriteAllText($guardSet, '{}')
$softWait = 0
if ($Part -ne 'uctan') {
function New-Step([string]$n, [string[]]$plan) { $w = "$run\$n\calisma"; $null = New-Item -ItemType Directory -Force $w; if ($plan) { [IO.File]::WriteAllLines("$t\sahte\$n.plan", $plan) }
    $script:spent = @{}; $script:accNoted = @{}; $script:allSpent = $false; $script:onlyAcc = 1
    Invoke-PatrolStep ([pscustomobject]@{ Name = $n; Dir = "$t\yok"; Acc = 1 }) $w 'GOREV' "$run\$n\claude-1.txt" 5 'haiku' }
function Get-Call([string]$n, [int]$i) { [string](Get-Content -LiteralPath "$t\sahte\$n-$i.txt" -Raw -ErrorAction SilentlyContinue) }
$prefs['Args:arg'] = '--chrome --mcp-config "C:\a b.json" x.json --verbose --continue'
Check 'adım: başarı; metindeki "rate limit" hata sayılmadı' (-not (New-Step 'arg'))
$a1 = Get-Call 'arg' 1
Check 'bağlayıcılar kapalı, proje ayarı geri açamıyor' ($a1 -match '--strict-mcp-config' -and $a1 -match '--no-chrome' -and $a1 -notmatch '--mcp-config|a b\.json|x\.json|--chrome|--continue' -and $a1 -match '--verbose')
Check 'ek argümanlar: tırnaklı metin ve öteki seçenekler aynen kalır' ((Get-PatrolArgs '--append-system-prompt "use --chrome -c now" -r abc --model opus --mcp-config=x.json --allowedTools "Bash(git *)"') -eq '--append-system-prompt "use --chrome -c now" --model opus --allowedTools "Bash(git *)"' -and (Get-PatrolArgs '') -eq '')
Check 'geçici hata: hesap harcanmış sayılmaz, aynı oturum sürer' (-not (New-Step 'gecici' @('Server is temporarily limiting requests (not your usage limit) · Rate limited')) -and -not $spent.Count)
$s1 = [regex]::Match((Get-Call 'gecici' 1), '--session-id (\S+)').Groups[1].Value
Check 'sürdürme: ikinci çağrı aynı kimlikle --resume' ($s1 -and (Get-Call 'gecici' 2) -match "--resume $s1" -and (Get-Call 'gecici' 2) -match 'GOREV')
$r = New-Step 'limit' @("You've hit your 5-hour limit · resets $((Get-Date).AddMinutes(-3).ToString('h:mmtt', [Globalization.CultureInfo]::InvariantCulture).ToLower())")
$s1 = [regex]::Match((Get-Call 'limit' 1), '--session-id (\S+)').Groups[1].Value
Check 'limit: sıfırlanınca aynı oturum --resume ile sürer' (-not $r -and $s1 -and (Get-Call 'limit' 2) -match "--resume $s1")
$null = New-Step 'kayip' @('API Error: 529 overloaded', 'No conversation found with session ID')
Check 'kayıp oturum: yeni oturumla baştan' ((Get-Call 'kayip' 3) -match '--session-id' -and (Get-Call 'kayip' 3) -notmatch '--resume')
Check 'gerçek hata tekrar denenmez' ((New-Step 'kirik' @('SyntaxError: x')) -match 'SyntaxError' -and -not (Get-Call 'kirik' 2))

# süre dolunca: aynı oturumda kapanış (gerçek bekleme olmasın diye çağrı sahte)
$realCall = ${function:Invoke-PatrolClaude}; $script:calls = @()
function Invoke-PatrolClaude([string]$dir, [string]$prompt, [int]$acc, [string]$name, [string]$log, [int]$minutes, [string]$model, [string]$sid, [bool]$resume) { $script:calls += [pscustomobject]@{ P = $prompt; Sid = $sid; Re = $resume }; if ($script:calls.Count -eq 1) { 'timeout (5 min)' } elseif ($script:calls.Count -eq 2) { $script:second } }
$sIt = [pscustomobject]@{ Name = 'sure'; Dir = "$t\yok"; Acc = 1 }; $script:spent = @{}
$r = Invoke-PatrolStep $sIt "$run\sure" 'GOREV' "$run\sure-1.txt" 5 'haiku' 'KAPANIS'
Check 'süre doldu: aynı oturumdan kapanış istenir' (-not $r -and $calls.Count -eq 2 -and $calls[1].P -eq 'KAPANIS' -and $calls[1].Re -and $calls[1].Sid -eq $calls[0].Sid)
$script:calls = @(); $script:second = 'API Error: 529 overloaded_error'; $r = Invoke-PatrolStep $sIt "$run\sure" 'GOREV' "$run\sure-3.txt" 5 'haiku' 'KAPANIS'
Check 'kapanışta geçici hata: iş çöpe gitmez, kapanış yeniden istenir' (-not $r -and $calls.Count -eq 3 -and $calls[2].P -match 'KAPANIS' -and $calls[2].P -notmatch 'GOREV' -and $calls[2].Re); $script:second = $null
$script:calls = @(); $r = Invoke-PatrolStep $sIt "$run\sure" 'KONTROL' "$run\sure-2.txt" 5 'haiku'
Check 'süre doldu: kontrol adımında kapanış yok, sonuç işlenmez' ($r -like 'timeout*' -and $calls.Count -eq 1)
${function:Invoke-PatrolClaude} = $realCall
# ---------- kullanıcı çakışması ----------
$cb = "$t\cak"; $null = New-Item -ItemType Directory -Force "$cb\asil", "$cb\asil\.git\refs\heads"; 'a' | Out-File "$cb\asil\ortak.txt"; 'b' | Out-File "$cb\asil\baska.txt"; '1' | Out-File "$cb\asil\.git\refs\heads\main"
Copy-Tree "$cb\asil" "$cb\yedek"; Copy-Tree "$cb\asil" "$cb\kopya"
'devriye değişikliği' | Out-File "$cb\kopya\ortak.txt"; 'kullanıcı değişikliği' | Out-File "$cb\asil\baska.txt"
Check 'çakışma: ayrı dosyalar sorun değil' (-not (Get-PatrolClash "$cb\asil" "$cb\yedek" "$cb\kopya"))
'kullanıcı da değiştirdi' | Out-File "$cb\asil\ortak.txt"
Check 'çakışma: aynı dosya yakalandı' ((Get-PatrolClash "$cb\asil" "$cb\yedek" "$cb\kopya") -contains 'ortak.txt')
Copy-Tree "$cb\yedek" "$cb\asil2"; 'yeni commit' | Out-File "$cb\asil2\.git\refs\heads\main"
Check 'çakışma: kullanıcı commit attıysa git geçmişi karıştırılmaz' ([bool](Get-PatrolClash "$cb\asil2" "$cb\yedek" "$cb\kopya"))

foreach ($g in 'modules\alt\refs\heads\main', 'worktrees\dal\HEAD', 'refs\stash') { $n = "$cb\asil-$($g -replace '\W', '')"; Copy-Tree "$cb\yedek" $n; $null = New-Item -ItemType Directory -Force (Split-Path "$n\.git\$g"); 'yeni' | Out-File "$n\.git\$g"
    Check "çakışma: git'te $g" ([bool](Get-PatrolClash $n "$cb\yedek" "$cb\kopya")) }

# ---------- yarım kalan yazma, yedeğin git bağlantısı ----------
$realSync = ${function:Sync-Tree}; $script:onlyAcc = 1; $script:spent = @{}; $script:accNoted = @{}
$kp = "$t\p1\kismi"; New-Repo $kp; 'ilk' | Out-File "$kp\a.txt"; git -C $kp worktree add -q "$kp\dal" -b dal 2>&1 | Out-Null; $kPtr = [IO.File]::ReadAllText("$kp\dal\.git")
$kIt = [pscustomobject]@{ Name = 'kismi'; Dir = $kp; Acc = 1; Tab = 0 }; $kBak = "$run\kismi\onceki\dal\.git"
function Sync-Tree([string]$from, [string]$to, [string[]]$exclude) { $script:bakPtr = [IO.File]::ReadAllText($kBak); 8 }
$r = Invoke-PatrolProject $kIt $run
Check 'yarım yazma: "proje değişmedi" denmez, yedeğin yeri yazılır' ($r.Kind -eq 'partial' -and $r.Status -match [regex]::Escape("$run\kismi\onceki") -and (Test-Path "$run\kismi\calisma"))
Check 'yedek: devriye sürerken git bağlantısı asıl depoyu göstermez' ($bakPtr -match 'kismi/onceki' -and $bakPtr -notmatch 'p1/kismi')
Check 'yedek: sonunda bağlantı eski haline döner' ([IO.File]::ReadAllText($kBak) -eq $kPtr)
$i2 = [pscustomobject]@{ Name = 'kismi2'; Dir = "$t\p1\kismi2"; Acc = 1; Tab = 0 }; $null = New-Item -ItemType Directory -Force $i2.Dir; 'ilk' | Out-File "$($i2.Dir)\a.txt"
function Sync-Tree([string]$from, [string]$to, [string[]]$exclude) { throw 'disk koptu' }
$wj = [pscustomobject]@{ Id = 1; Name = 'x'; Acc = 1; State = 'run'; Phase = ''; Limited = $false; Status = ''; Who = ''; Report = ''; Issues = ''; StateFile = "$t\wj.json" }
$null = Save-Json $wj.StateFile @{ Phase = 'p'; Writing = $true; Wrote = $true; Done = $false }; $null = Complete-PatrolJob $wj $run
$w1 = $wj.State; $null = Save-Json $wj.StateFile @{ Phase = 'p'; Writing = $true; Done = $false }; $null = Complete-PatrolJob $wj $run
Check 'iş temizlikte ölürse "işlendi", yazarken ölürse "yarım"' ($w1 -eq 'done' -and $wj.State -eq 'partial')
Check 'yarım yazma: istisna da aynı' ((Invoke-PatrolProject $i2 $run).Kind -eq 'partial')
${function:Sync-Tree} = $realSync
$null = Write-PatrolHtml @([pscustomobject]@{ Id = 1; Name = 'x'; State = 'partial'; Phase = ''; Status = 's'; Who = ''; Report = ''; Issues = '' }) "$t\kismi.html" $false
Check 'briefing: yarım yazmanın kendi adı var' ([Net.WebUtility]::HtmlDecode([IO.File]::ReadAllText("$t\kismi.html")).Contains("<td class='partial'>$(($L.pStates -split '\|')[7])</td>") -and ($L.pStates -split '\|').Count -eq 8)

# ---------- aynı adlı iki proje ----------
& { $script:onlyAcc = 1; $list = foreach ($k in 'bir', 'iki') { $d = "$t\p2\$k\web"; $null = New-Item -ItemType Directory -Force $d; $k | Out-File "$d\yalniz-$k.txt"; [pscustomobject]@{ Name = 'web'; Dir = $d; Acc = 1; Tab = 0; Exists = $true } }
    $list += [pscustomobject]@{ Name = 'Claunchpad'; Dir = "$t\p2\bir\web2"; Acc = 1; Tab = 0; Exists = $true }
    function Get-Items { $list }
    $its = @(Get-PatrolItems); $dirs = @($its | ForEach-Object { Get-PatrolSafe $_ })
    Check 'aynı ad: her projenin devriye klasörü ayrı, her gece aynı' ($its.Count -eq 4 -and @($dirs | Sort-Object -Unique).Count -eq 4 -and (@(Get-PatrolItems | ForEach-Object { Get-PatrolSafe $_ }) -join '|') -eq ($dirs -join '|'))
    foreach ($i in $its | Where-Object Name -eq 'web') { $null = Invoke-PatrolProject $i $run }
    Check 'aynı ad: dosyalar birbirine karışmaz' (-not (Test-Path "$t\p2\iki\web\yalniz-bir.txt") -and -not (Test-Path "$t\p2\bir\web\yalniz-iki.txt") -and @(Get-ChildItem "$t\p2\iki\web").Count -eq 2) }

# ---------- onayı yalnız kontrol adımı verebilir ----------
$ok = [pscustomobject]@{ Name = 'onay'; Dir = "$t\p1\onay"; Acc = 1; Tab = 0 }; $null = New-Item -ItemType Directory -Force $ok.Dir; 'ilk' | Out-File "$($ok.Dir)\a.txt"; [IO.File]::WriteAllText("$t\sahte\onay.onay", '')
$r = Invoke-PatrolProject $ok $run
Check 'onay: işi yapan adımın yazdığı VERDICT sayılmaz, kontrol karar yazmadıysa bekler' ($r.Kind -eq 'held' -and -not (Test-Path "$($ok.Dir)\kontrolsuz.txt") -and (Get-Call 'onay' 2))

# ---------- ana süreç kapanırsa, zamanlayıcı düşerse ----------
$me = Get-Process -Id $PID; $script:jobParent = [pscustomobject]@{ Id = $PID; Start = "$($me.StartTime.Ticks)" }
Check 'ana süreç açıkken iş durmaz' (-not (Test-PatrolHalt))
$script:jobParent = [pscustomobject]@{ Id = $PID; Start = '1' }   # aynı numarayı sonradan alan başka süreç
Check 'ana süreç kapandıysa iş durur' ([bool](Test-PatrolHalt))
$i3 = [pscustomobject]@{ Name = 'yetim'; Dir = "$t\p1\yetim"; Acc = 1; Tab = 0 }; $null = New-Item -ItemType Directory -Force $i3.Dir; 'ilk' | Out-File "$($i3.Dir)\a.txt"
$r = Invoke-PatrolProject $i3 $run
Check 'ana süreç kapandıysa projeye yazılmaz' ($r.Kind -in 'error', 'held' -and @(Get-ChildItem $i3.Dir).Count -eq 1); $script:jobParent = $null

$zr = "$t\zam"; $null = New-Item -ItemType Directory -Force $zr; [IO.File]::WriteAllText("$zr\SABAH-BRIEFING.md", '')
function Start-Process { throw 'başlatılamadı' }
$h = Start-ParallelPatrol @($i3) $zr 2 2 $null
Check 'zamanlayıcı: başlatılamayan iş hata sayılır, devriye sürer' ([IO.File]::ReadAllText("$zr\SABAH-BRIEFING.md") -match 'başlatılamadı')
$script:kid = $null; $stopWait = 1; $realHtml = ${function:Write-PatrolHtml}
function Start-Process { $script:kid = Microsoft.PowerShell.Management\Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList '-NoProfile -Command Start-Sleep 60'; $script:kid }
[IO.File]::WriteAllText("$zr\SABAH-BRIEFING.md", ''); $script:lastHtml = $null
function Write-PatrolHtml($jobs, $path, $live) { if ($live) { throw 'zamanlayıcı düştü' }; $script:lastHtml = @($jobs | ForEach-Object State) -join ',' }
$thrown = $(try { $null = Start-ParallelPatrol @($i3) $zr 2 2 $null } catch { $_.Exception.Message })
Check 'zamanlayıcı düşerse çalışan iş arkada kalmaz' ($thrown -match 'zamanlayıcı düştü' -and $kid -and $kid.WaitForExit(5000) -and (Get-Pref PatrolStop))
Check 'zamanlayıcı düşerse briefing "çalışıyor"da kalmaz' ($lastHtml -eq 'error' -and [IO.File]::ReadAllText("$zr\SABAH-BRIEFING.md") -match 'yetim')
if ($kid -and -not $kid.HasExited) { $kid.Kill() }
Microsoft.PowerShell.Management\Remove-Item function:Start-Process; ${function:Write-PatrolHtml} = $realHtml; $prefs.Clear()

# ---------- disk sırası ----------
$gb = Get-TreeBytes "$t\p1"; $sum = (Get-ChildItem "$t\p1" -Recurse -File -Force | Measure-Object Length -Sum).Sum
$tr = & { function robocopy { '', '------', '', '   Toplam  Kopyalanan  Atlanan', '  Dizin :  3  3  0  0  0  0', '  Dosya :  7  7  0  0  0  0', '   Bayt :  46085  46085  0  0  0  0', '  Süre :  0:00:00  0:00:00  0:00:00  0:00:00' }; Get-TreeBytes 'C:\x' }
Check 'boyut: gerçek klasör doğru, robocopy başka dilde yazsa da okunur' ($gb -eq $sum -and $sum -gt 0 -and $tr -eq 46085)
$keep = New-Object Threading.Mutex $false, $diskMutex   # tutamak açık kalsın ki yarıda ölen sürecin bıraktığı durum görülsün
$kidRun = { param($c) (Start-Process powershell.exe -WindowStyle Hidden -Wait -PassThru -ArgumentList "-NoProfile -Command `"`$m = New-Object Threading.Mutex `$false, '$diskMutex'; $c`"").ExitCode }
$null = & $kidRun '$null = $m.WaitOne(); [Environment]::Exit(0)'
$mx = Enter-PatrolDisk; $busy = & $kidRun 'if ($m.WaitOne(0)) { exit 5 } else { exit 6 }'; Exit-PatrolDisk $mx
Check 'disk sırası: ölen süreçten devralınır, tutulurken başkası giremez, sonra bırakılır' ($mx -and $busy -eq 6 -and (& $kidRun 'if ($m.WaitOne(0)) { $m.ReleaseMutex(); exit 5 } else { exit 6 }') -eq 5); $keep.Dispose()

# ---------- paralel seçici ----------
function J([string]$id, [int]$acc, [string]$st = 'wait', [string]$dir = "C:\p\$id", [bool]$last = $false) { [pscustomobject]@{ Id = $id; Acc = $acc; Dir = $dir; State = $st; Last = $last } }
$ids = { param($x) @($x | ForEach-Object Id) -join ',' }
Check 'seçici: toplam ve hesap sınırı, sıra korunur' ((& $ids (Select-PatrolJobs @((J a 0), (J b 0), (J c 0), (J d 1), (J e 1)) 3 2 @())) -eq 'a,b,d')
Check 'seçici: çalışanlar sayılır' ((& $ids (Select-PatrolJobs @((J a 0 run), (J b 0 run), (J c 0), (J d 1)) 3 2 @())) -eq 'd')
Check 'seçici: limiti dolan hesaba iş verilmez' ((& $ids (Select-PatrolJobs @((J a 0), (J b 1)) 3 2 @(0))) -eq 'b')
Check 'seçici: iç içe klasörler birlikte çalışmaz, benzer ad çalışır' ((& $ids (Select-PatrolJobs @((J a 0 wait 'C:\p\x'), (J b 1 wait 'c:\p\X\alt'), (J c 1 wait 'C:\p\x2')) 5 5 @())) -eq 'a,c')
$e1 = J a 0 wait 'C:\p\a'; $e1 | Add-Member Extras @('C:\ortak', 'C:\p\b\alt'); $e2 = J c 1 wait 'C:\p\c'; $e2 | Add-Member Extras @('c:\Ortak')
Check 'seçici: ek klasörü ortak ya da öteki projede olanlar birlikte çalışmaz' ((& $ids (Select-PatrolJobs @($e1, (J b 1 wait 'C:\p\b'), $e2, (J d 1 wait 'C:\p\d')) 5 5 @())) -eq 'a,d')
Check 'seçici: son iş ötekiler bitmeden başlamaz' (-not (Select-PatrolJobs @((J a 0 run), (J z 0 wait 'C:\z' $true)) 5 5 @()) -and (& $ids (Select-PatrolJobs @((J a 0 done), (J z 0 wait 'C:\z' $true)) 5 5 @())) -eq 'z')

}
# ---------- uçtan uca: 3 sahte proje, ayrı süreçler ----------
if ($Part -ne 'birim') {
    ${function:Get-AccDir} = $accReal; $env:SAHTE_SN = '3'; $onlyAcc = $null
    $items = foreach ($n in 'Çiçek', 'iki', 'üç') { $null = New-Item -ItemType Directory -Force "$t\p\$n"; "ilk" | Out-File "$t\p\$n\a.txt"; [pscustomobject]@{ Name = $n; Dir = "$t\p\$n"; Acc = 0; Tab = 0 } }
    # 'üç': kimliksiz gerçek depo + içinde worktree
    $env:GIT_CONFIG_GLOBAL = "$t\bos.gitconfig"; [IO.File]::WriteAllText($env:GIT_CONFIG_GLOBAL, ''); New-Repo "$t\p\üç"; git -C "$t\p\üç" worktree add -q "$t\p\üç\dal" -b dal 2>&1 | Out-Null; $ptr = [IO.File]::ReadAllText("$t\p\üç\dal\.git")
    [IO.File]::WriteAllLines("$t\sahte\iki.plan", @('SyntaxError: sahte'))
    $sw = [Diagnostics.Stopwatch]::StartNew(); $html = Start-ParallelPatrol $items $run 3 3 $null
    $h = [Net.WebUtility]::HtmlDecode(($raw = [IO.File]::ReadAllText($html))); $md = [IO.File]::ReadAllText("$run\SABAH-BRIEFING.md")
    Write-Host "     süre $([int]$sw.Elapsed.TotalSeconds) sn"
    Check 'paralel: onaylanan projelere yazıldı (Türkçe ad dahil)' ((Test-Path "$t\p\Çiçek\eklenen-Çiçek.txt") -and (Test-Path "$t\p\üç\eklenen-üç.txt"))
    Check 'paralel: hatalı proje değişmedi' (@(Get-ChildItem "$t\p\iki").Count -eq 1)
    Check 'paralel: devriye raporu projeye girmedi' (-not (Test-Path "$t\p\üç\DEVRIYE-RAPOR.md"))
    Check 'git: worktree commit''i kontrolden sonra projeye geldi, bağlantı bozulmadı' ((git -C "$t\p\üç\dal" log -1 --format=%s) -eq 'devriyeden' -and [IO.File]::ReadAllText("$t\p\üç\dal\.git") -eq $ptr)
    Check 'git: kimlik yoksa son commit''in yazarı, ayar değişmedi' ((git -C "$t\p\üç" log -1 '--format=%s %an %ae') -eq 'koke Test test@example.invalid' -and -not (git -C "$t\p\üç" config user.email))
    Check 'briefing: üç proje, HTML kaçırılmış' ($h -match 'Çiçek' -and $h -match 'SyntaxError' -and $raw -match '&lt;b&gt;x' -and $raw -notmatch '<b>x</b>')
    Check 'briefing: sonraki devriye için .md de yazıldı' ($md -match '(?m)^## Çiçek\r?\n\*\*')
}
foreach ($n in $envKeep.Keys) { [Environment]::SetEnvironmentVariable($n, $envKeep[$n]) }; $env:SAHTE_DIR = $env:SAHTE_SN = $null
if ($fail) { Write-Host "$fail test düştü" -ForegroundColor Red; exit 1 } else { Write-Host 'hepsi geçti' }
