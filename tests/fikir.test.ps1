# Fikir defteri testi: powershell -NoProfile -File tests\fikir.test.ps1  (Python tarafı: python fikir-defteri\test_araclar.py)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\panel.ps1') -NoUI
$t = Join-Path $PSScriptRoot '_tmp'; if (Test-Path $t) { Remove-Item -Recurse -Force $t }
$fail = 0
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "ok   $name" } else { Write-Host "FAIL $name" -ForegroundColor Red; $script:fail++ } }

$ideaDir = "$t\defter"; New-Item -ItemType Directory "$ideaDir\notlar", "$t\proje" | Out-Null
$enc = New-Object Text.UTF8Encoding $false
[IO.File]::WriteAllText("$ideaDir\notlar\x-1.md", "---`r`nbaslik: Kalabalık: AI müşteri simülasyonu?`r`nozet: Lansmanı yapay müşterilerle dene — izle`r`nplatform: instagram`r`ntur: repo`r`nuygun_projeler: [A, B]`r`ndurum: yeni`r`nhedef_proje:`r`n---`r`n`r`n## Ne bu`r`nmetin`r`n## Kaynaklar`r`n- Tarz klasörü: tarzlar/sade/`r`n- Kurulum: kurulum/repo/`r`n", $enc)
New-Item -ItemType Directory "$ideaDir\tarzlar\sade\ref" | Out-Null; [IO.File]::WriteAllText("$ideaDir\tarzlar\sade\STIL.md", 'stil', $enc); [IO.File]::WriteAllText("$ideaDir\tarzlar\sade\ref\k.jpg", 'x', $enc)
[IO.File]::WriteAllText("$ideaDir\notlar\x-2.md", "başlıksız not", $enc)
[IO.File]::WriteAllText("$ideaDir\notlar\x-3.md", "---`nbaslik: ""Tırnaklı: başlık""`nyazar: '@hesap'`n---`n", $enc)

$ids = @(Get-Ideas | Sort-Object Path)
Check 'üç not okundu' ($ids.Count -eq 3)
Check 'YAML tırnağı atıldı' ($ids[2].Title -eq 'Tırnaklı: başlık')
Check 'başlık ve alanlar' ($ids[0].Title -eq 'Kalabalık: AI müşteri simülasyonu?' -and $ids[0].Summary -eq 'Lansmanı yapay müşterilerle dene — izle' -and $ids[0].Platform -eq 'instagram' -and $ids[0].Fit -eq 'A, B' -and $ids[0].Status -eq 'yeni')
Check 'frontmatter yoksa dosya adı, durum yeni' ($ids[1].Title -eq 'x-2' -and $ids[1].Status -eq 'yeni')

$out = Send-Idea $ids[0] ([pscustomobject]@{ Name = 'Proje $1'; Dir = "$t\proje" })
Check 'projeye kopyalandı, adı temizlendi' ($out -eq "$t\proje\from bookmarked ideas\Kalabalık AI müşteri simülasyonu.md" -and (Test-Path -LiteralPath $out))
$n = Get-Ideas | Where-Object Path -like '*x-1.md'
Check 'defterde durum ve hedef güncellendi' ($n.Status -eq 'gonderildi' -and $n.Target -eq 'Proje $1')
Check 'not gövdesi korundu' ([IO.File]::ReadAllText($out).Contains("## Ne bu`r`nmetin"))
$pt = [IO.File]::ReadAllText($out)
Check 'tarz klasörü notun yanına kopyalandı' ((Test-Path -LiteralPath "$t\proje\from bookmarked ideas\tarz - sade\ref\k.jpg") -and $pt.Contains('- Tarz klasörü: tarz - sade/ (STIL.md, ref/)'))
Check 'kurulum tam yola çevrildi' ($pt.Contains("- Kurulum: $ideaDir\kurulum\repo/ (deneme komutları:"))
Check 'defterdeki not göreli linkte kaldı' ([IO.File]::ReadAllText("$ideaDir\notlar\x-1.md").Contains('- Tarz klasörü: tarzlar/sade/'))
Send-Idea $ids[0] ([pscustomobject]@{ Name = 'Proje $1'; Dir = "$t\proje" }) | Out-Null
Check 'yeniden gönderince tarz iç içe kopyalanmadı' (-not (Test-Path -LiteralPath "$t\proje\from bookmarked ideas\tarz - sade\sade"))

Set-IdeaStatus $n 'yapildi'
Check 'durum değişti, gövde kaldı' ((Get-Ideas | Where-Object Path -like '*x-1.md').Status -eq 'yapildi' -and [IO.File]::ReadAllText($n.Path).Contains('hedef_proje: Proje $1'))
$e = 0; foreach ($a in @(@($n, 'sil'), @(($ids | Where-Object Title -eq 'x-2'), 'yapildi'))) { try { Set-IdeaStatus $a[0] $a[1] } catch { $e++ } }
Check 'geçersiz durum ve durum satırı olmayan not reddedildi' ($e -eq 2)

# yer imi sırası: Instagram a(sira 0) b c kaydedildi; tahmini tarih = altındakilerin en yeni yayın tarihi; X kimliğinden yayın tarihi
New-Item -ItemType Directory "$ideaDir\yeni" | Out-Null
$xid = (1700000000000 - 1288834974657) * 4194304
$recs = @{ 'instagram-a' = '{"sira": 0, "posted": 100}'; 'instagram-b' = '{"sira": 1, "posted": 300}'; 'instagram-c' = '{"sira": 2, "posted": 200}'; 'instagram-d' = '{"sira": 3}'; "x-$xid" = '{"sira": 0}' }
foreach ($k in $recs.Keys) { [IO.File]::WriteAllText("$ideaDir\yeni\$k.json", $recs[$k], $enc) }
$sv = Get-IdeaSaves
Check 'tahmini kaydetme tarihi: altındakilerin en yenisi' ($sv['instagram-a'].After -eq 300000 -and $sv['instagram-b'].After -eq 300000 -and $sv['instagram-c'].After -eq 200000 -and $null -eq $sv['instagram-d'].After)
Check 'X kimliğinden yayın tarihi' ($sv["x-$xid"].Posted -eq 1700000000000)
Check 'sıra: tarih, sonra sira' ($sv["x-$xid"].Rank -gt $sv['instagram-a'].Rank -and $sv['instagram-a'].Rank -gt $sv['instagram-b'].Rank -and $sv['instagram-b'].Rank -gt $sv['instagram-c'].Rank)
[IO.File]::WriteAllText("$ideaDir\notlar\instagram-d.md", "---`nbaslik: D`netiketler: [tek]`nuygun_projeler: [A]`n---`n## Ne bu`nd", $enc)
$j = Get-IdeaData; $o = $j | ConvertFrom-Json; $d = $o.ideas | Where-Object id -eq 'instagram-d'
Check 'sayfa verisi: tek elemanlı listeler dizi, boş tarih null' ($o.ideas.Count -eq 4 -and $d.tags -is [array] -and $d.fit[0] -eq 'A' -and $d.body -eq "## Ne bu`nd" -and $j -notmatch '\{\}' -and $o.wait -eq 4)

Remove-Item -Recurse -Force $t
if ($fail) { exit 1 }
