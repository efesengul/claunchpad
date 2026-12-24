# Ayarlar ekranı testi: powershell -NoProfile -File tests\ayarlar.test.ps1 [-Png klasör]
# panel.ps1'in tema ve ayarlar bölümlerini yükler; pencere gösterilmez, ayarlar bellekte. -Png: ekranı resme çizer (tr/en, iki genişlik)
param([string]$Png = '')
. (Join-Path $PSScriptRoot '..\panel.ps1') -NoUI
$prefs = @{}; $fail = 0
function Get-Pref([string]$n) { $prefs[$n] }
function Set-Pref([string]$n, $v) { $prefs[$n] = $v }
function Remove-Pref([string]$n) { $prefs.Remove($n) }
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "ok   $name" } else { Write-Host "FAIL $name" -ForegroundColor Red; $script:fail++ } }
$src = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\panel.ps1'), [Text.Encoding]::UTF8)
function Cut-Src([string]$a, [string]$b) { $i = $src.IndexOf($a); $j = $src.IndexOf($b, $i + 1); if ($i -lt 0 -or $j -lt 0) { throw "bölüm yok: $a" }; [scriptblock]::Create($src.Substring($i, $j - $i)) }
$types = Cut-Src "if (-not ('ClButton' -as [type]))" '# ---------- durum'; $setPart = Cut-Src '# ---------- ayarlar ----------' '# ---------- karşılama ekranı'
$langPart = [scriptblock]::Create([Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null).Find({ param($a) $a -is [Management.Automation.Language.AssignmentStatementAst] -and $a.Left.Extent.Text -eq '$L' }, $true).Extent.Text)
$click = [Windows.Forms.Control].GetMethod('OnClick', [Reflection.BindingFlags]'NonPublic,Instance')

foreach ($lang in 'tr', 'en') { foreach ($size in '', 'l') {
    . $langPart
    $prefs.Clear(); if ($size) { $prefs['FontSize'] = $size }
    . $types
    $trayOn = $false; $hotkeyOn = $true; $sortMode = 'manual'; $projRoot = 'C:\Ornek\Projeler'
    $side = $list = New-Object Windows.Forms.Panel; $f.ClientSize = $(if ($size) { '760,500' } else { '960,640' }); $W = $f.ClientSize.Width; $H = $f.ClientSize.Height
    . $setPart
    $ad = "$lang$(if ($size) { ', büyük yazı, dar pencere' })"
    $lbl = @($pSet.Controls | Where-Object { $_ -is [Windows.Forms.Label] -and $_.Text -eq $L.pParLbl })[0]
    $row = @($pSet.Controls | Where-Object { $_ -is [ClButton] -and $lbl -and [Math]::Abs($_.Top - $lbl.Top) -lt 12 })
    Check "${ad}: satır var, varsayılan sırayla" ($row.Count -eq 5 -and $row[0].Text -eq '1' -and $row[0].Bg.ToArgb() -eq $accent.ToArgb() -and (Get-PatrolMax) -eq 1)
    if ($row.Count -eq 5) {
        $click.Invoke($row[2], @([EventArgs]::Empty)); Check "${ad}: 3 seçilince ayar 3" ((Get-PatrolMax) -eq 3)
        $click.Invoke($row[0], @([EventArgs]::Empty)); Check "${ad}: sırayla seçilince eskisi gibi" ((Get-PatrolMax) -eq 1)
        Check "${ad}: ekran okuyucu düğmenin hangi ayara ait olduğunu söyler" ($row[1].AccessibleName -eq "$($L.pParLbl): 2")
        $lbl = @($pSet.Controls | Where-Object { $_ -is [Windows.Forms.Label] -and $_.Text -eq $L.pUntilLbl })[0]
        $row = @($pSet.Controls | Where-Object { $_ -is [ClButton] -and [Math]::Abs($_.Top - $lbl.Top) -lt 12 })
        $click.Invoke($row[2], @([EventArgs]::Empty)); $u = Get-PatrolUntil (Get-Pref PatrolUntil); $click.Invoke($row[0], @([EventArgs]::Empty))
        Check "${ad}: bitiş saati seçilir, kapatılır" ($u -and $u.ToString('HH:mm') -eq $row[2].Text -and -not (Get-PatrolUntil (Get-Pref PatrolUntil)))
    }
    # taşma: etiket düğme sütununa girmez, düğme metni sığar
    $over = @($pSet.Controls | Where-Object { ($_ -is [Windows.Forms.Label] -and $_ -isnot [Windows.Forms.LinkLabel] -and $_.Left -eq $sx -and $_.Height -gt 1 -and $_.Text -and $_.Top -gt 60 -and $_.Left + $_.PreferredWidth -gt $cx) -or
        ($_ -is [ClButton] -and [ClUI]::Width($_.Text, $_.Font) + 8 -gt $_.Width) } | ForEach-Object Text)
    Check "${ad}: metin taşmıyor $($over -join ' | ')" (-not $over)
    if ($Png) {
        $null = New-Item -ItemType Directory -Force $Png; $pSet.Visible = $true; $pSet.AutoScroll = $false; $pSet.Height = $sy + 60
        $null = $pSet.Handle; foreach ($c in $pSet.Controls) { $null = $c.Handle }
        $bm = New-Object Drawing.Bitmap $pSet.Width, $pSet.Height; $pSet.DrawToBitmap($bm, (New-Object Drawing.Rectangle 0, 0, $pSet.Width, $pSet.Height)); $bm.Save("$Png\ayarlar-$lang$size.png"); $bm.Dispose()
    }
    $f.Dispose()
} }
if ($fail) { Write-Host "$fail test düştü" -ForegroundColor Red; exit 1 } else { Write-Host 'hepsi geçti' }
