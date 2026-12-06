# Oynatıcı sunucu testi: powershell -NoProfile -File tests\viewer.test.ps1
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\panel.ps1') -NoUI
$fail = 0
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "ok   $name" } else { Write-Host "FAIL $name" -ForegroundColor Red; $script:fail++ } }
function Get-Http([string]$url, [string]$range) {
    $w = [Net.WebRequest]::Create($url); if ($range) { $w.AddRange('bytes', [long]($range -split '-')[0], [long]($range -split '-')[1]) }
    try { $r = $w.GetResponse() } catch [Net.WebException] { if ($_.Exception.Response) { return @{ Code = [int]$_.Exception.Response.StatusCode } }; throw }
    $ms = New-Object IO.MemoryStream; $r.GetResponseStream().CopyTo($ms); $r.Close()
    @{ Code = [int]$r.StatusCode; Bytes = $ms.ToArray(); Text = [Text.Encoding]::UTF8.GetString($ms.ToArray()); Range = $r.Headers['Content-Range'] }
}

$t = Join-Path $env:TEMP "clviewer-test-$PID"
New-Item -ItemType Directory "$t\proj\out", "$t\proj\node_modules\x", "$t\other" | Out-Null
$vid = [byte[]](0..255) * 40   # 10 KB
[IO.File]::WriteAllBytes("$t\proj\out\klip ş.mp4", $vid)
[IO.File]::WriteAllBytes("$t\proj\node_modules\x\skip.png", $vid)
[IO.File]::WriteAllBytes("$t\proj\tiny.png", [byte[]](1..10))
[IO.File]::WriteAllBytes("$t\other\gizli.pdf", $vid)
(Get-Item "$t\proj\out\klip ş.mp4").LastWriteTime = (Get-Date).AddMinutes(-5)
[IO.File]::WriteAllBytes("$t\proj\rapor.pdf", $vid)

Add-Type -TypeDefinition $viewerCs
$tl = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback), 0; $tl.Start(); $port = $tl.LocalEndpoint.Port; $tl.Stop()
[ClViewer]::Token = 'testtoken0123456789'; [ClViewer]::Page = '<html>ok</html>'
[ClViewer]::SetRoots([string[]]@("Demo`t$t\proj`t6")); [ClViewer]::Send('', 'Demo'); [ClViewer]::Start($port)
$b = "http://localhost:$port/testtoken0123456789/"
$enc = { param($p) $b + 'f/' + (($p -split '\\' | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/') }

$l = (Get-Http "${b}list").Text | ConvertFrom-Json
Check 'liste: 2 dosya (node_modules ve <1KB atlanır)' ($l.items.Count -eq 2)
Check 'liste: en yeni üstte' ($l.items[0].n -eq 'rapor.pdf' -and $l.items[1].k -eq 'vid')
Check 'liste: proje etiketi ve süzgeç' ($l.items[0].g -eq 'Demo' -and $l.proj -eq 'Demo' -and $l.seq -eq 1)
$r = Get-Http (& $enc "$t\proj\out\klip ş.mp4")
Check 'dosya: Türkçe/boşluklu ad, tamamı' ($r.Code -eq 200 -and $r.Bytes.Length -eq $vid.Length)
$r = Get-Http (& $enc "$t\proj\out\klip ş.mp4") '100-199'
Check 'dosya: Range 206 ve doğru baytlar' ($r.Code -eq 206 -and $r.Bytes.Length -eq 100 -and $r.Bytes[0] -eq 100 -and $r.Range -eq "bytes 100-199/$($vid.Length)")
Check 'güvenlik: kök dışı dosya 404' ((Get-Http (& $enc "$t\other\gizli.pdf")).Code -eq 404)
Check 'güvenlik: ../ ile kaçış 404' ((Get-Http ($b + 'f/' + ("$t\proj\..\other\gizli.pdf" -replace '\\', '/'))).Code -eq 404)
Check 'güvenlik: yanlış anahtar 404' ((Get-Http "http://localhost:$port/yanlis0123456789xx/list").Code -eq 404)
$null = Get-Http "${b}show?p=$([uri]::EscapeDataString("$t\other\gizli.pdf"))&proj="
$l = (Get-Http "${b}list").Text | ConvertFrom-Json
Check 'gönderilen dosya listede ve sunuluyor' ($l.show -eq "$t\other\gizli.pdf" -and $l.seq -eq 2 -and ($l.items | Where-Object g -eq '*') -and (Get-Http (& $enc "$t\other\gizli.pdf")).Code -eq 200)
(Get-Item "$t\proj\out\klip ş.mp4").LastWriteTime = (Get-Date).AddYears(-3)
$null = Get-Http "${b}show?p=$([uri]::EscapeDataString("$t\proj\out\klip ş.mp4"))&proj="
Start-Sleep -Seconds 5   # liste önbelleği 4 sn
$l = (Get-Http "${b}list").Text | ConvertFrom-Json
Check 'gönderilen eski dosya en üstte, son gönderilen önce' ($l.items[0].n -eq 'klip ş.mp4' -and $l.items[1].n -eq 'gizli.pdf' -and $l.items.Count -eq 3)

# Stop kancası: cevapta adı geçen var olan medya dosyaları (tırnaklı/boşluklu, göreli, markdown bağlantısı), yalnızca son tur
$tp = "$t\transcript.jsonl"
$lines = @(
    @{ type = 'user'; message = @{ role = 'user'; content = 'eski istek' } }
    @{ type = 'assistant'; message = @{ content = @(@{ type = 'text'; text = "Eski: $t\proj\rapor.pdf" }) } }
    @{ type = 'user'; message = @{ role = 'user'; content = 'video yap' } }
    @{ type = 'assistant'; message = @{ content = @(@{ type = 'tool_use'; name = 'Bash' }) } }
    @{ type = 'user'; message = @{ content = @(@{ type = 'tool_result'; content = "$t\proj\rapor.pdf" }) } }
    @{ type = 'assistant'; message = @{ content = @(@{ type = 'text'; text = "Hazır: ``$t\proj\out\klip ş.mp4`` ve [rapor](rapor.pdf). Olmayan: $t\yok.png, kod: app.js" }) } }
) | ForEach-Object { ConvertTo-Json $_ -Depth 6 -Compress }
[IO.File]::WriteAllText($tp, ($lines -join "`n") + "`n", (New-Object Text.UTF8Encoding $false))
$m = @(Get-MediaMentions (Get-LastReply $tp) "$t\proj")
Check 'kanca: son turdaki iki dosya, sırayla' ($m.Count -eq 2 -and $m[0] -eq "$t\proj\out\klip ş.mp4" -and $m[1] -eq "$t\proj\rapor.pdf")
Check 'kanca: düz metindeki yol' (@(Get-MediaMentions "kaydettim: $t\proj\rapor.pdf." $t).Count -eq 1)
Check 'kanca: medya yoksa boş' (@(Get-MediaMentions 'index.html ve logo.png (yok)' $t).Count -eq 0)
# gerçek dökümlerde kaçanlar (06.12 taraması): alt klasördeyken proje köküne göre yol, yalnız dosya adı, Git Bash yolu
Check 'kanca: cwd alt klasörken kök göreli yol' (@(Get-MediaMentions 'Hazır: `proj/out/klip ş.mp4`' "$t\proj\out") -contains "$t\proj\out\klip ş.mp4")
Check 'kanca: Git Bash /c/ yolu' (@(Get-MediaMentions ('bitti: ' + ("$t\proj\rapor.pdf" -replace '^([A-Za-z]):', '/$1' -replace '\\', '/')) $t) -contains "$t\proj\rapor.pdf")
New-Item -ItemType Directory "$t\proj\.git", "$t\proj\out\kapaklar" | Out-Null
[IO.File]::WriteAllBytes("$t\proj\out\kapaklar\kapak-b.png", $vid)
Check 'kanca: yalnız dosya adı, yeni dosya bulunur' (@(Get-MediaMentions '`kapak-b.png` hazır' "$t\proj") -contains "$t\proj\out\kapaklar\kapak-b.png")
(Get-Item "$t\proj\out\kapaklar\kapak-b.png").LastWriteTime = (Get-Date).AddDays(-2)
Check 'kanca: yalnız dosya adı, eski dosya açılmaz' (@(Get-MediaMentions '`kapak-b.png` duruyor' "$t\proj").Count -eq 0)
Check 'oynatıcı: sekme/pencere simgesi (favicon) sayfada' ((Get-ViewerIcon) -match '^data:image/(png;base64|svg\+xml),' -and $viewerHtml -match 'rel="icon" href="__ICON__"')
Check 'kanca: ev klasörüne çıkılmaz' (@(Get-MediaMentions '`x/y.png`' $HOME).Count -eq 0)
Remove-Item -LiteralPath $t -Recurse -Force
if ($fail) { Write-Host "$fail test başarısız" -ForegroundColor Red; exit 1 } else { Write-Host 'hepsi geçti' }
