# Başka bilgisayardaki projeleri alma testi: powershell -NoProfile -File tests\sync.test.ps1
# sahte gh ve yerel depolar; masaüstü ve projeler klasörü geçici. Ağa, GitHub'a ve gerçek kısayollara dokunmaz
. (Join-Path $PSScriptRoot '..\panel.ps1') -NoUI
$t = Join-Path ([IO.Path]::GetTempPath()) "claunchpad-sync-$PID"; $null = New-Item -ItemType Directory -Force "$t\bin", "$t\masa", "$t\projeler", "$t\uzak", "$t\ikon"; $t = (Get-Item -LiteralPath $t).FullName
$desk = "$t\masa"; $projRoot = "$t\projeler"; $iconDir = "$t\ikon"; $prefs = @{}
function Get-Pref([string]$n) { $prefs[$n] }
function Set-Pref([string]$n, $v) { $prefs[$n] = $v }
$fail = 0
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "ok   $name" } else { Write-Host "FAIL $name" -ForegroundColor Red; $script:fail++ } }

$k = 'github.com/ornek/proje'
Check 'adres: https, .git, büyük harf, ssh aynı depo' (-not (@('https://github.com/Ornek/Proje.git', 'https://x@github.com/ornek/proje', 'git@github.com:ornek/proje.git', 'ssh://git@github.com/ornek/proje/') | Where-Object { (Get-RepoKey $_) -ne $k }))
Check 'adres: boş ve yerel yol boş' (-not (Get-RepoKey '') -and -not (Get-RepoKey 'C:\x\y'))

foreach ($n in 'yeni', 'eski') { git init -q "$t\uzak\$n"; git -C "$t\uzak\$n" -c user.name=Test -c user.email=test@example.invalid commit -q --allow-empty -m ilk }
$null = New-Item -ItemType Directory -Force "$t\projeler\eski"; git clone -q "$t\uzak\eski" "$t\projeler\eski" 2>&1 | Out-Null; git -C "$t\projeler\eski" remote set-url origin 'git@github.com:ornek/eski.git'
Set-Shortcut "$t\projeler\eski" '' 0
[IO.File]::WriteAllText("$t\repos.json", '[{"nameWithOwner":"ornek/eski","url":"https://github.com/ornek/eski","pushedAt":"2026-12-01T10:00:00Z","isArchived":false},{"nameWithOwner":"ornek/yeni","url":"https://github.com/ornek/yeni","pushedAt":"2026-12-20T10:00:00Z","isArchived":false},{"nameWithOwner":"ornek/dolu","url":"https://github.com/ornek/dolu","pushedAt":"2026-12-22T10:00:00Z","isArchived":false},{"nameWithOwner":"ornek/arsiv","url":"https://github.com/ornek/arsiv","pushedAt":"2026-12-21T10:00:00Z","isArchived":true}]')
[IO.File]::WriteAllText("$t\bin\gh.cmd", "@if `"%2`"==`"list`" (type `"%~dp0..\repos.json`" & exit /b 0)`r`n@git clone -q `"%~dp0..\uzak\%~n3`" %4`r`n")
$pathKeep = $env:PATH; $env:PATH = "$t\bin;$env:PATH"

$m = @(Get-MissingRepos)
Check 'liste: eksikler, en yeni önce; panelde olan ve arşivlenen yok' (($m.nameWithOwner -join ',') -eq 'ornek/dolu,ornek/yeni')
Check 'liste: yalnız okur' (-not (Test-Path "$t\projeler\yeni") -and @(Get-Lnks).Count -eq 1)
Import-Repo ($m | Where-Object nameWithOwner -eq 'ornek/yeni')
Check 'alma: klon + panel kısayolu' ((Test-Path "$t\projeler\yeni\.git") -and (@(Get-Items).Name -contains 'yeni'))
$null = New-Item -ItemType Directory -Force "$t\projeler\dolu"; 'benim' | Out-File "$t\projeler\dolu\not.txt"
$err = $(try { Import-Repo ($m | Where-Object nameWithOwner -eq 'ornek/dolu'); '' } catch { "$_" })
Check 'alma: aynı adlı başka klasöre dokunmaz' ($err -and @(Get-ChildItem "$t\projeler\dolu" -Force).Count -eq 1)
# panelde aynı adla başka yerdeki proje (klasörü o an takılı olmayan diskte olabilir)
git init -q "$t\uzak\ayni"; $null = New-Item -ItemType Directory -Force "$t\baska\ayni"; Set-Shortcut "$t\baska\ayni" '' 1
$err = $(try { Import-Repo ([pscustomobject]@{ nameWithOwner = 'ornek/ayni'; url = 'https://github.com/ornek/ayni' }); '' } catch { "$_" })
Check 'alma: paneldeki aynı adlı kısayolun yerine geçmez' ($err -and @(Get-Items | Where-Object Name -eq 'ayni').Dir -eq "$t\baska\ayni" -and -not (Test-Path "$t\projeler\ayni"))
git -C "$t\projeler\yeni" remote set-url origin 'https://github.com/ornek/yeni'
Check 'tekrar: alınan proje artık eksik değil' (-not (@(Get-MissingRepos).nameWithOwner -contains 'ornek/yeni'))
[IO.File]::WriteAllText("$t\bin\gh.cmd", "@echo not logged in 1>&2`r`n@exit /b 4`r`n")
$err = $(try { $null = Get-MissingRepos; '' } catch { "$_" }); Check 'gh oturumu yoksa açıklayan hata' ($err -match 'gh auth login')
$env:PATH = "$env:SystemRoot\System32"; $err = $(try { $null = Get-MissingRepos; '' } catch { "$_" }); $env:PATH = $pathKeep
Check 'gh kurulu değilse açıklayan hata' ($err -match 'cli.github.com')
if ($fail) { Write-Host "$fail test düştü" -ForegroundColor Red; exit 1 } else { Write-Host 'hepsi geçti' }
