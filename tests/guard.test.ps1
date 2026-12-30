# Devriye kancası testi (patrol.test.ps1 ile aynı anda çalışabilir): powershell -NoProfile -File tests\guard.test.ps1
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\panel.ps1') -NoUI
$t = Join-Path $PSScriptRoot '_tmp_guard'
function Clear-Tmp { if (Test-Path $t) { cmd /c rmdir /s /q "$t" } }   # rmdir junction'ın içine girmez; Remove-Item -Recurse girebilir
$fail = 0
# devriye içinde çalışınca kanca devriyenin kendi sınırlarını miras alır: temizle, sonda geri koy
$guardEnv = @{}; foreach ($n in 'CLAUNCHPAD_GUARD_ROOT', 'CLAUNCHPAD_GUARD_DENY', 'CLAUNCHPAD_STEP') { $guardEnv[$n] = [Environment]::GetEnvironmentVariable($n); [Environment]::SetEnvironmentVariable($n, $null) }
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "ok   $name" } else { Write-Host "FAIL $name" -ForegroundColor Red; $script:fail++ } }

Clear-Tmp
New-Item -ItemType Directory "$t\work\keep", "$t\proj" | Out-Null

# devriye kancası: exit 2 = engellendi
$panel = Join-Path $PSScriptRoot '..\panel.ps1'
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
$env:TEMP = $tempBefore
foreach ($n in $guardEnv.Keys) { [Environment]::SetEnvironmentVariable($n, $guardEnv[$n]) }
Check 'silme özelliği tamamen kaldırıldı' (-not (Select-String -LiteralPath $panel -Pattern 'DEVRIYE-SIL|Test-Deletable|_silinenler' -Quiet))

Clear-Tmp
if ($fail) { Write-Host "$fail test düştü" -ForegroundColor Red; exit 1 } else { Write-Host 'hepsi geçti' }
