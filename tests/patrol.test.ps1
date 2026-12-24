# Devriye geri yazma testi: powershell -NoProfile -File tests\patrol.test.ps1
# 30.11'deki veri kaybı senaryosu: projede junction var, çalışma kopyasında yok; geri yazma junction hedefini boşaltmamalı
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\panel.ps1') -NoUI
$t = Join-Path $PSScriptRoot '_tmp'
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

# devriye kancası: exit 2 = engellendi
$panel = Join-Path $PSScriptRoot '..\panel.ps1'
# testler devriyenin içinde de koşabilir: miras kalan kanca sınırları sonucu değiştirmesin
$guardKeep = $env:CLAUNCHPAD_GUARD_ROOT, $env:CLAUNCHPAD_GUARD_DENY; $env:CLAUNCHPAD_GUARD_ROOT = $env:CLAUNCHPAD_GUARD_DENY = $null
# kanca TEMP'e yazmaya izin verir (devriyede TEMP devriye klasörüne yönlendirilir): test klasörü TEMP altındaysa sonuç yanılmasın
$tempBefore = $env:TEMP; $env:TEMP = (New-Item -ItemType Directory -Force "$t\temp").FullName
function Test-Guard($tool, $inp) {
    $ErrorActionPreference = 'Continue'   # PS 5.1: Stop iken kancanın stderr mesajı testi düşürür
    @{ tool_name = $tool; tool_input = $inp; cwd = "$t\work" } | ConvertTo-Json -Compress | powershell -NoProfile -ExecutionPolicy Bypass -File $panel -Guard 2>$null
    $LASTEXITCODE }
Check 'kanca: rm engellenir' ((Test-Guard 'Bash' @{ command = 'cd x && rm -rf brand' }) -eq 2)
Check 'kanca: Remove-Item engellenir' ((Test-Guard 'PowerShell' @{ command = 'Remove-Item -Recurse C:\x' }) -eq 2)
Check 'kanca: robocopy /MIR engellenir' ((Test-Guard 'Bash' @{ command = 'robocopy a b /MIR' }) -eq 2)
Check 'kanca: rmtree engellenir' ((Test-Guard 'Bash' @{ command = 'python -c "import shutil; shutil.rmtree(''x'')"' }) -eq 2)
Check 'kanca: normal komut geçer' ((Test-Guard 'Bash' @{ command = 'npm run build && git status' }) -eq 0)
Check 'kanca: kopyaya yazma geçer' ((Test-Guard 'Write' @{ file_path = "$t\work\keep\a.md" }) -eq 0)
Check 'kanca: göreli yol geçer' ((Test-Guard 'Edit' @{ file_path = 'keep\new.txt' }) -eq 0)
Check 'kanca: projeye yazma engellenir' ((Test-Guard 'Write' @{ file_path = "$t\proj\a.md" }) -eq 2)
Check 'kanca: ../ ile kaçış engellenir' ((Test-Guard 'Edit' @{ file_path = "$t\work\..\proj\x.txt" }) -eq 2)
# claude projeye cd etse de sınır başlangıç klasörüdür (cwd kayınca yazma açılmamalı)
$env:CLAUNCHPAD_GUARD_ROOT = "$t\proj-degil"
Check 'kanca: cd sonrası cwd''ye yazma engellenir' ((Test-Guard 'Write' @{ file_path = "$t\work\a.md" }) -eq 2)
Remove-Item env:CLAUNCHPAD_GUARD_ROOT
Check 'kanca: git push engellenir' ((Test-Guard 'Bash' @{ command = 'git add . && git push origin main' }) -eq 2)
Check 'kanca: git -C / -c ile push engellenir, benzeri geçer' ((Test-Guard 'Bash' @{ command = 'git -C "a b" -c x.y=z push' }) -eq 2 -and (Test-Guard 'Bash' @{ command = 'git -C x log --grep push' }) -eq 0)
Check 'kanca: bağlayıcı (MCP) çağrısı engellenir' ((Test-Guard 'mcp__posta__gonder' @{ to = 'x' }) -eq 2)
Check 'kanca: npm publish engellenir' ((Test-Guard 'Bash' @{ command = 'npm publish --access public' }) -eq 2)
Check 'kanca: deploy engellenir' ((Test-Guard 'Bash' @{ command = 'npx wrangler deploy' }) -eq 2)
Check 'kanca: vercel engellenir, vercel dev geçer' ((Test-Guard 'Bash' @{ command = 'npx vercel --prod' }) -eq 2 -and (Test-Guard 'Bash' @{ command = 'npx vercel dev' }) -eq 0)
Check 'kanca: vercel.json okumak geçer' ((Test-Guard 'Bash' @{ command = 'cat vercel.json && npx vercel' }) -eq 2 -and (Test-Guard 'Bash' @{ command = 'cat vercel.json' }) -eq 0)
Check 'kanca: git commit geçer' ((Test-Guard 'Bash' @{ command = 'git commit -m "fix"' }) -eq 0)
Check 'kanca: mklink engellenir' ((Test-Guard 'Bash' @{ command = "cmd /c mklink /J x $t\proj" }) -eq 2)
Check 'kanca: New-Item Junction engellenir' ((Test-Guard 'PowerShell' @{ command = 'New-Item -ItemType Junction -Path x -Target y' }) -eq 2)
Check 'kanca: ln -s engellenir' ((Test-Guard 'Bash' @{ command = 'ln -sf ../a b' }) -eq 2)
$env:CLAUNCHPAD_GUARD_DENY = "$t\proj"
Check 'kanca: orijinal projeye komutla yazma engellenir' ((Test-Guard 'Bash' @{ command = "echo x > `"$t\proj\a.txt`"" }) -eq 2)
Check 'kanca: Git Bash yazımıyla da engellenir' ((Test-Guard 'Bash' @{ command = 'cp a.txt ' + ("$t\proj" -replace '^([A-Za-z]):', '/$1' -replace '\\', '/').ToLower() + '/' }) -eq 2)
Check 'kanca: benzer adlı klasör engellenmez' ((Test-Guard 'Bash' @{ command = "ls $t\proj-2" }) -eq 0)
Check 'kanca: kopyada komut geçer' ((Test-Guard 'Bash' @{ command = "npm test --prefix $t\work" }) -eq 0)
# 06.12 gerçek claude denemesinde bulundu: yasak klasör TEMP altındaysa Write geçiyordu
$oldTemp = $env:TEMP; $env:TEMP = $t
Check 'kanca: TEMP altındaki orijinal projeye Write engellenir' ((Test-Guard 'Write' @{ file_path = "$t\proj\b.txt" }) -eq 2)
$env:TEMP = $oldTemp
Remove-Item env:CLAUNCHPAD_GUARD_DENY
$ErrorActionPreference = 'Continue'; 'bozuk json{' | powershell -NoProfile -ExecutionPolicy Bypass -File $panel -Guard 2>$null; $rcBad = $LASTEXITCODE; $ErrorActionPreference = 'Stop'
Check 'kanca: bozuk girdide engeller (fail-closed)' ($rcBad -eq 2)
$env:TEMP = $tempBefore; $env:CLAUNCHPAD_GUARD_ROOT, $env:CLAUNCHPAD_GUARD_DENY = $guardKeep
Check 'silme özelliği tamamen kaldırıldı' (-not (Select-String -LiteralPath $panel -Pattern 'DEVRIYE-SIL|Test-Deletable|_silinenler' -Quiet))

Clear-Tmp
if ($fail) { Write-Host "$fail test düştü" -ForegroundColor Red; exit 1 } else { Write-Host 'hepsi geçti' }
