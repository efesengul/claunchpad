# Claunchpad: Claude Code proje paneli. Masaüstündeki "Claude - <ad>.lnk" kısayolları tek kaynak; ayrı ayar dosyası yok.
# panel.ps1        -> pencereyi açar
# . panel.ps1 -NoUI -> sadece fonksiyonları yükler (betik içinden kullanım için)
# panel.ps1 -Install -> masaüstüne panel kısayolunu koyar (install.cmd bunu çağırır)
# panel.ps1 -Settings -> ayarlar ekranıyla açılır (dil değişince yeniden başlatma için)
param([switch]$NoUI, [switch]$Install, [switch]$Settings)

Add-Type -AssemblyName System.Windows.Forms, System.Drawing, Microsoft.VisualBasic
if (-not ('N' -as [type])) {
    Add-Type @'
using System; using System.Runtime.InteropServices;
public static class N {
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern uint PrivateExtractIcons(string f, int i, int cx, int cy, IntPtr[] h, uint[] id, uint n, uint fl);
  [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);}
'@
}

$desk     = [Environment]::GetFolderPath('Desktop')
$iconDir  = Join-Path $PSScriptRoot 'icons'

# ---------- ayarlar + dil ----------
# ayarlar kayıt defterinde (Lang, OpenMode, ProjRoot, IntroSeen)
$regKey = 'HKCU:\Software\Claunchpad'
function Get-Pref([string]$n) { (Get-ItemProperty -LiteralPath $regKey -Name $n -ErrorAction SilentlyContinue).$n }
function Set-Pref([string]$n, $v) {
    if (-not (Test-Path -LiteralPath $regKey)) { $null = New-Item -Path $regKey }   # -Force mevcut anahtarı silip yeniden kurar
    Set-ItemProperty -LiteralPath $regKey -Name $n -Value $v
}
# dil seçilmemişse Windows arayüz dili tr ise Türkçe, değilse İngilizce
$lang = Get-Pref Lang
if ($lang -notin 'tr', 'en') { $lang = if ((Get-UICulture).TwoLetterISOLanguageName -eq 'tr') { 'tr' } else { 'en' } }
$L = @{
  tr = @{ projDir = 'projeler'; noDir = 'Klasör bulunamadı: {0}'; exists = 'Hedefte aynı adlı klasör var: {0}'; already = 'Zaten var: {0}'
    installed = 'Masaüstüne "Claunchpad" eklendi.'; noClaude = 'Uyarı: claude bulunamadı. Önce Claude Code kurulmalı: https://claude.com/claude-code'
    hint = 'Çift tık: aç   ·   Sağ tık: seçenekler   ·   Klasör sürükle: ekle'; add = '+  Klasör ekle'; root = 'Projeler klasörü'; new = 'Yeni proje'
    missing = 'Bulunamadı · sağ tık > Yeniden bağla'; folder = 'Klasör'; oops = 'Olmadı'
    mOpen = 'Claude''u aç'; mCont = 'Son konuşmaya devam et'; mPick = 'Eski konuşmalardan seç'; mExp = 'Klasörü aç'; mCode = 'VS Code''da aç'
    mCopy = 'Yolu kopyala'; mRen = 'Yeniden adlandır'; newName = 'Yeni ad:'; mLogo = 'Logo seç'; image = 'Görsel'; mLetter = 'Baş harfe dön'
    mMove = 'Taşı…'; moveTo = '''{0}'' nereye taşınsın? (içine taşınır)'; mRel = 'Yeniden bağla…'; relTo = '''{0}'' klasörünün yeni yeri'
    mDel = 'Kısayolu sil'; delAsk = '''{0}'' kısayolu silinsin mi? (klasöre dokunulmaz)'; del = 'Sil'; pickAdd = 'Claude ile açılacak klasör'
    newAsk = '{0} altında oluşturulacak klasörün adı:'; settings = 'Ayarlar'; language = 'Dil'
    openMode = 'Çift tık ve Claude ▶ ile'; newConv = 'Yeni konuşma başlat'; contConv = 'Son konuşmaya devam et'
    projDesc = 'Yeni projeler burada oluşur, klasör seçici buradan başlar.'; change = 'Değiştir…'; showIntro = 'Karşılama ekranını göster'
    introDesc = "İstediğin projeyi tek tıkla Claude Code'da aç.`nTerminalde cd ile klasör aramak yok."
    introF1 = 'Claude ▶   Proje klasöründe hazır terminal'; introF2 = '↻   Son konuşmana kaldığın yerden devam'; introF3 = '⌂   Projelerin masaüstünde, logolarıyla'
    start = 'Başlayalım  →'; emptyTitle = 'Henüz proje yok'; emptyDesc = "Claude ile açmak istediğin klasörü ekle`nya da bu pencereye sürükle."
    addFirst = '+  İlk projeni ekle'; createNew = 'Sıfırdan yeni proje' }
  en = @{ projDir = 'projects'; noDir = 'Folder not found: {0}'; exists = 'A folder with the same name already exists: {0}'; already = 'Already exists: {0}'
    installed = 'Added "Claunchpad" to the desktop.'; noClaude = 'Warning: claude not found. Install Claude Code first: https://claude.com/claude-code'
    hint = 'Double-click: open   ·   Right-click: options   ·   Drop a folder: add'; add = '+  Add folder'; root = 'Projects folder'; new = 'New project'
    missing = 'Not found · right-click > Relink'; folder = 'Folder'; oops = 'Oops'
    mOpen = 'Open Claude'; mCont = 'Continue last conversation'; mPick = 'Pick an older conversation'; mExp = 'Open folder'; mCode = 'Open in VS Code'
    mCopy = 'Copy path'; mRen = 'Rename'; newName = 'New name:'; mLogo = 'Choose logo'; image = 'Image'; mLetter = 'Back to initial'
    mMove = 'Move…'; moveTo = 'Where should ''{0}'' go? (moved inside)'; mRel = 'Relink…'; relTo = 'New location of ''{0}'''
    mDel = 'Delete shortcut'; delAsk = 'Delete the ''{0}'' shortcut? (the folder is not touched)'; del = 'Delete'; pickAdd = 'Folder to open with Claude'
    newAsk = 'Name of the new folder under {0}:'; settings = 'Settings'; language = 'Language'
    openMode = 'Double-click and Claude ▶'; newConv = 'Start a new conversation'; contConv = 'Continue last conversation'
    projDesc = 'New projects are created here; folder pickers start here.'; change = 'Change…'; showIntro = 'Show welcome screen'
    introDesc = "Open any project in Claude Code with one click.`nNo more cd-ing around in the terminal."
    introF1 = 'Claude ▶   A terminal ready in your project folder'; introF2 = '↻   Pick up your last conversation'; introF3 = '⌂   Your projects on the desktop, with their logos'
    start = 'Get started  →'; emptyTitle = 'No projects yet'; emptyDesc = "Add a folder you want to open with Claude,`nor drag one onto this window."
    addFirst = '+  Add your first project'; createNew = 'Start a new project' }
}[$lang]

# ayarlardan; yoksa mevcut projeler\ klasörü (dil değişse de korunur), o da yoksa dile göre
$projRoot = Get-Pref ProjRoot
if (-not $projRoot) { $projRoot = Join-Path $HOME $(if (Test-Path -LiteralPath (Join-Path $HOME 'projeler')) { 'projeler' } else { $L.projDir }) }
$openFlags = [string](Get-Pref OpenMode)   # çift tık / ▶: '' ya da '--continue'
$claudeExe = (Get-Command claude -ErrorAction SilentlyContinue).Source
$shell    = New-Object -ComObject WScript.Shell
$null = New-Item -ItemType Directory -Force $iconDir

# ---------- ikon ----------
# Windows'un kendi okuyucusu: .NET'in Icon sınıfı PNG içeren .ico'ları açamıyor
function Get-IconBitmap([string]$file, [int]$size = 256) {
    $h = New-Object IntPtr[] 1
    if ($file -and [N]::PrivateExtractIcons($file, 0, $size, $size, $h, $null, 1, 0) -gt 0 -and $h[0] -ne [IntPtr]::Zero) {
        return [Drawing.Icon]::FromHandle($h[0]).ToBitmap()
    }
    New-Object Drawing.Bitmap $size, $size
}
function Get-ClaudeBitmap { Get-IconBitmap $claudeExe 256 }

function Find-Logo([string]$dir, [string]$name) {
    $own = Join-Path $iconDir "$name-logo.png"           # panelden "Logo seç" ile seçilen
    if (Test-Path -LiteralPath $own) { return $own }
    if (Test-Path -LiteralPath (Join-Path $iconDir "$name-nologo")) { return }   # "Baş harfe dön" seçilmiş
    foreach ($cfg in 'app.json', 'mobile\app.json') {      # Expo projeleri
        $f = Join-Path $dir $cfg
        if (Test-Path -LiteralPath $f) {
            try { $i = (Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json).expo.icon } catch { $i = $null }
            if ($i) { $p = Join-Path (Split-Path $f) $i; if (Test-Path -LiteralPath $p) { return (Resolve-Path -LiteralPath $p).Path } }
        }
    }
    foreach ($c in 'web\icon.png', 'assets\images\icon.png', 'assets\icon.png', 'public\brand\logo.png', 'public\logo.png', 'brand\logo.png', 'logo.png', 'icon.png', 'mobile\assets\icon.png') {
        $p = Join-Path $dir $c; if (Test-Path -LiteralPath $p) { return $p }
    }
    Get-ChildItem -LiteralPath $dir -Recurse -Depth 3 -File -Filter '*logo*.png' -ErrorAction SilentlyContinue |
        Where-Object FullName -notmatch '\\(node_modules|tools|dist|out|\.git)\\' | Sort-Object Name -Descending |
        Select-Object -First 1 -ExpandProperty FullName
}

function Save-Ico([Drawing.Bitmap]$src, [string]$path) {
    $sizes = 256, 48, 32, 16
    $pngs = foreach ($s in $sizes) {
        $b = New-Object Drawing.Bitmap $s, $s
        $g = [Drawing.Graphics]::FromImage($b); $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'AntiAlias'
        $g.DrawImage($src, 0, 0, $s, $s); $g.Dispose()
        $ms = New-Object IO.MemoryStream; $b.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
        , $ms.ToArray()
    }
    $fs = [IO.File]::Create($path); $w = New-Object IO.BinaryWriter $fs
    $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
    $off = 6 + 16 * $sizes.Count
    for ($i = 0; $i -lt $sizes.Count; $i++) {
        $s = $sizes[$i] % 256                                # ICO'da 256 = 0 yazılır
        $w.Write([byte]$s); $w.Write([byte]$s); $w.Write([byte]0); $w.Write([byte]0)
        $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$pngs[$i].Length); $w.Write([uint32]$off)
        $off += $pngs[$i].Length
    }
    foreach ($p in $pngs) { $w.Write($p) }
    $w.Close()
}

function New-RoundRect([float]$x, [float]$y, [float]$s, [float]$r) {
    $gp = New-Object Drawing.Drawing2D.GraphicsPath
    $gp.AddArc($x, $y, 2 * $r, 2 * $r, 180, 90); $gp.AddArc($x + $s - 2 * $r, $y, 2 * $r, 2 * $r, 270, 90)
    $gp.AddArc($x + $s - 2 * $r, $y + $s - 2 * $r, 2 * $r, 2 * $r, 0, 90); $gp.AddArc($x, $y + $s - 2 * $r, 2 * $r, 2 * $r, 90, 90)
    $gp.CloseFigure(); $gp
}

# Claude ikonu + sağ altta proje rozeti (logo varsa logo, yoksa beyaz baş harf)
function New-ProjectIcon([string]$dir, [string]$name) {
    $bmp = Get-ClaudeBitmap
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'; $g.TextRenderingHint = 'AntiAliasGridFit'
    $x = 112; $s = 140; $ring = 10
    $g.FillPath((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(26, 18, 16))), (New-RoundRect ($x - $ring) ($x - $ring) ($s + 2 * $ring) 40))
    $inner = New-RoundRect $x $x $s 32
    $logo = Find-Logo $dir $name
    if ($logo) {
        $img = [Drawing.Image]::FromFile($logo)
        $iw = $img.Width; $ih = $img.Height
        # yatay logo (amblem + yazı) -> soldaki amblem karesi; diğerleri ortadan kare
        $src = if ($iw -gt 1.6 * $ih) { New-Object Drawing.Rectangle 0, 0, $ih, $ih }
               else { $m = [Math]::Min($iw, $ih); New-Object Drawing.Rectangle (($iw - $m) / 2), (($ih - $m) / 2), $m, $m }
        $sq = New-Object Drawing.Bitmap $s, $s
        $sg = [Drawing.Graphics]::FromImage($sq); $sg.InterpolationMode = 'HighQualityBicubic'
        $sg.DrawImage($img, (New-Object Drawing.Rectangle 0, 0, $s, $s), $src, 'Pixel'); $sg.Dispose(); $img.Dispose()
        # açık renkli şeffaf logolar koyu zemine, diğerleri beyaz zemine
        $sum = 0; $n = 0
        for ($py = 0; $py -lt $s; $py += 6) { for ($px = 0; $px -lt $s; $px += 6) { $c = $sq.GetPixel($px, $py); if ($c.A -gt 128) { $sum += $c.GetBrightness(); $n++ } } }
        $lightLogo = $n -gt 0 -and $n -lt 500 -and ($sum / $n) -gt 0.75
        $g.SetClip($inner); $g.Clear($(if ($lightLogo) { [Drawing.Color]::FromArgb(38, 38, 36) } else { [Drawing.Color]::White }))
        $g.DrawImage($sq, $x, $x, $s, $s); $g.ResetClip(); $sq.Dispose()
    } else {
        $g.FillPath((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(217, 119, 87))), $inner)
        $font = New-Object Drawing.Font 'Segoe UI', 88, ([Drawing.FontStyle]::Bold), ([Drawing.GraphicsUnit]::Pixel)
        $fmt = New-Object Drawing.StringFormat -Property @{ Alignment = 'Center'; LineAlignment = 'Center' }
        $g.DrawString($name.Substring(0, 1).ToUpper(), $font, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF $x, ($x + 4), $s, $s), $fmt)
    }
    $g.Dispose()
    Get-ChildItem -LiteralPath $iconDir -Filter "$name-*.ico" | Remove-Item
    $ico = Join-Path $iconDir ("$name-" + [DateTime]::Now.Ticks + '.ico')   # yeni ad = Explorer ikon önbelleği yenilenir
    Save-Ico $bmp $ico; $bmp.Dispose()
    $ico
}

# ---------- kısayollar ----------
# kısayollar masaüstünde ya da bir alt klasörde (ör. "Claude WPS") olabilir
function Get-Lnks { Get-ChildItem -LiteralPath $desk -Recurse -Depth 1 -Filter 'Claude - *.lnk' -ErrorAction SilentlyContinue }
function Get-LnkDir { $l = Get-Lnks | Select-Object -First 1; if ($l) { $l.DirectoryName } else { $desk } }

function Get-Items {
    Get-Lnks | Sort-Object Name | ForEach-Object {
        $l = $shell.CreateShortcut($_.FullName)
        [pscustomobject]@{ Name = $_.BaseName.Substring(9); Dir = $l.WorkingDirectory; Lnk = $_.FullName
                           Icon = ($l.IconLocation -split ',')[0]; Exists = (Test-Path -LiteralPath $l.WorkingDirectory) }
    }
}

function Set-Shortcut([string]$dir, [string]$name) {
    if (-not $dir -or -not (Test-Path -LiteralPath $dir -PathType Container)) { throw ($L.noDir -f $dir) }
    if (-not $name) { $name = Split-Path $dir -Leaf }
    $name = $name -replace "['`"\\/:*?<>|]", ''
    $l = $shell.CreateShortcut((Join-Path (Get-LnkDir) "Claude - $name.lnk"))
    $l.TargetPath = 'powershell.exe'
    $l.Arguments = "-NoExit -Command `"`$host.UI.RawUI.WindowTitle='$name'; claude`""
    $l.WorkingDirectory = $dir
    $l.Description = $dir
    $l.IconLocation = (New-ProjectIcon $dir $name) + ',0'
    $l.Save()
}

function Encode-ClaudePath([string]$p) { $p -replace '[^A-Za-z0-9]', '-' }

# Claude'un proje geçmişini/hafızasını yeni yola kopyalar (silmez; eski kopya yedek kalır)
function Copy-ClaudeHistory([string]$old, [string]$new) {
    $root = Join-Path $HOME '.claude\projects'
    $eo = Encode-ClaudePath $old; $en = Encode-ClaudePath $new
    Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -eq $eo -or $_.Name.StartsWith("$eo-") } | ForEach-Object {
            $dest = Join-Path $root ($en + $_.Name.Substring($eo.Length))
            if (-not (Test-Path -LiteralPath $dest)) { Copy-Item -LiteralPath $_.FullName -Destination $dest -Recurse }
        }
}

# Klasör yer değiştirince: içindeki/altındaki tüm kısayolları yeni yola çevir + geçmişi taşı
function Update-Location([string]$old, [string]$new) {
    Get-Items | Where-Object { $_.Dir -eq $old -or $_.Dir.StartsWith("$old\") } | ForEach-Object {
        $l = $shell.CreateShortcut($_.Lnk)
        $l.WorkingDirectory = $new + $_.Dir.Substring($old.Length); $l.Description = $l.WorkingDirectory; $l.Save()
    }
    Copy-ClaudeHistory $old $new
}

function Move-Project([string]$old, [string]$parent) {
    $new = Join-Path $parent (Split-Path $old -Leaf)
    if (Test-Path -LiteralPath $new) { throw ($L.exists -f $new) }
    $null = New-Item -ItemType Directory -Force $parent
    Move-Item -LiteralPath $old -Destination $new -ErrorAction Stop
    Update-Location $old $new
    $new
}

# Kaybolan klasörü aynı adla projeler\ ve ev klasöründe arar; tek eşleşme varsa döner
function Find-Moved([string]$old) {
    $leaf = Split-Path $old -Leaf
    $hits = @(foreach ($r in $projRoot, $HOME) {
        Get-ChildItem -LiteralPath $r -Recurse -Depth 3 -Directory -Filter $leaf -ErrorAction SilentlyContinue |
            Where-Object FullName -notmatch '\\(node_modules|\.git|AppData|\.claude)\\' | Select-Object -ExpandProperty FullName
    }) | Select-Object -Unique
    if ($hits.Count -eq 1) { $hits[0] }
}

function Start-Claude([string]$dir, [string]$name, [string]$flags) {
    # "start <başlık>" ile aç: doğrudan powershell.exe başlatılırsa Windows HKCU\Console'daki mavi PowerShell temasını uygular
    Start-Process cmd.exe -WorkingDirectory $dir -WindowStyle Hidden -ArgumentList "/c start `"$name`" powershell.exe -NoExit -Command `"`$host.UI.RawUI.WindowTitle='$name'; claude $flags`""
}

if ($Install) {
    Remove-Item -LiteralPath (Join-Path $desk 'Claude Kisayol Paneli.lnk') -ErrorAction SilentlyContinue   # eski adı
    $l = $shell.CreateShortcut((Join-Path $desk 'Claunchpad.lnk'))
    $l.TargetPath = 'powershell.exe'
    $l.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    $l.WorkingDirectory = $PSScriptRoot
    if ($claudeExe) { $l.IconLocation = "$claudeExe,0" }
    $l.Save()
    Write-Host $L.installed
    if (-not $claudeExe) { Write-Host $L.noClaude -ForegroundColor Yellow }
    return
}

if ($NoUI) { return }

# ---------- arayüz ----------
$bg = [Drawing.Color]::FromArgb(31, 30, 29); $card = [Drawing.Color]::FromArgb(42, 41, 38); $sel = [Drawing.Color]::FromArgb(58, 52, 47)
$fg = [Drawing.Color]::FromArgb(240, 238, 230); $muted = [Drawing.Color]::FromArgb(150, 146, 136)
$accent = [Drawing.Color]::FromArgb(217, 119, 87); $bad = [Drawing.Color]::FromArgb(235, 110, 100)
$fTitle = New-Object Drawing.Font 'Segoe UI Semibold', 12.5
$fPath  = New-Object Drawing.Font 'Segoe UI', 8.75
$icons = @{}

$f = New-Object Windows.Forms.Form -Property @{ Text = 'Claunchpad'; ClientSize = '460,620'; StartPosition = 'CenterScreen'
    BackColor = $bg; ForeColor = $fg; Font = $fPath; AllowDrop = $true; MinimumSize = '380,360' }
$app = Get-ClaudeBitmap; $f.Icon = [Drawing.Icon]::FromHandle($app.GetHicon())
$f.Add_HandleCreated({ $v = 1; [void][N]::DwmSetWindowAttribute($f.Handle, 20, [ref]$v, 4) })   # koyu başlık çubuğu

$head = New-Object Windows.Forms.Label -Property @{ Text = 'Claunchpad'; Font = (New-Object Drawing.Font 'Segoe UI Semibold', 16); AutoSize = $true; Left = 18; Top = 16 }
$hint = New-Object Windows.Forms.Label -Property @{ Text = $L.hint; ForeColor = $muted; AutoSize = $true; Left = 20; Top = 50 }

# kaydırma çubuğu açık renkli ve temalanamıyor -> çerçeveyle kesip gizle, tekerlek yine kaydırır
$wrap = New-Object Windows.Forms.Panel -Property @{ Left = 14; Top = 80; Width = 432; Height = 470; Anchor = 'Top,Bottom,Left,Right' }
$sbw = [Windows.Forms.SystemInformation]::VerticalScrollBarWidth
$list = New-Object Windows.Forms.ListBox -Property @{ Left = 0; Top = 0; Width = (432 + $sbw); Height = 470; Anchor = 'Top,Bottom,Left,Right'
    DrawMode = 'OwnerDrawFixed'; ItemHeight = 66; BorderStyle = 'None'; BackColor = $bg; IntegralHeight = $false }
$wrap.Controls.Add($list)

function New-Flat($text, $x, $y, $w, $color, $anchor = 'Top,Left', $h = 38) {
    $b = New-Object Windows.Forms.Button -Property @{ Text = $text; Left = $x; Top = $y; Height = $h; Width = $w; FlatStyle = 'Flat'
        BackColor = $color; ForeColor = [Drawing.Color]::White; Font = (New-Object Drawing.Font 'Segoe UI Semibold', 9.5); Anchor = $anchor; Cursor = 'Hand' }
    $b.FlatAppearance.BorderSize = 0; $b
}
function New-Text($text, $x, $y, $font = $fPath, $color = $fg) {
    New-Object Windows.Forms.Label -Property @{ Text = $text; Left = $x; Top = $y; AutoSize = $true; Font = $font; ForeColor = $color }
}
# tam genişlik, ortalı metin; pencere büyüyünce ortada kalır
function New-Center($text, $y, $h, $font, $color, $w) {
    New-Object Windows.Forms.Label -Property @{ Text = $text; Left = 0; Top = $y; Width = $w; Height = $h; Font = $font; ForeColor = $color
        TextAlign = 'MiddleCenter'; Anchor = 'Top,Left,Right'; BackColor = 'Transparent' }
}
$btnAdd  = New-Flat $L.add 14 566 140 $accent 'Bottom,Left'
$btnRoot = New-Flat $L.root 162 566 140 $card 'Bottom,Left'
$btnNew  = New-Flat $L.new 310 566 140 $card 'Bottom,Left'
$btnSet  = New-Flat '⚙' 412 14 34 $bg 'Top,Right' 34
$btnSet.ForeColor = $muted; $btnSet.Font = New-Object Drawing.Font 'Segoe UI Symbol', 13; $btnSet.FlatAppearance.MouseOverBackColor = $card
(New-Object Windows.Forms.ToolTip).SetToolTip($btnSet, $L.settings)

# boş liste: ilk projeyi eklemeye yönlendiren alan (aynı zamanda bırakma alanı)
$empty = New-Object Windows.Forms.Panel -Property @{ Left = 14; Top = 80; Width = 432; Height = 470; Anchor = 'Top,Bottom,Left,Right'; Visible = $false; AllowDrop = $true }
$empty.Add_Paint({ param($s, $e)
    $e.Graphics.SmoothingMode = 'AntiAlias'
    $pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(80, 76, 70)), 1.5; $pen.DashStyle = 'Dash'
    $r = $empty.ClientRectangle; $p = New-Object Drawing.Drawing2D.GraphicsPath; $rad = 14; $w = $r.Width - 3; $h = $r.Height - 3
    $p.AddArc(1, 1, 2 * $rad, 2 * $rad, 180, 90); $p.AddArc($w - 2 * $rad, 1, 2 * $rad, 2 * $rad, 270, 90)
    $p.AddArc($w - 2 * $rad, $h - 2 * $rad, 2 * $rad, 2 * $rad, 0, 90); $p.AddArc(1, $h - 2 * $rad, 2 * $rad, 2 * $rad, 90, 90); $p.CloseFigure()
    $e.Graphics.DrawPath($pen, $p) })
$empty.Add_Resize({ $empty.Invalidate() })
$eAdd = New-Flat $L.addFirst 96 250 240 $accent 'Top' 44
$eNew = New-Flat $L.createNew 96 304 240 $card 'Top' 38
$eAdd.Add_Click({ $btnAdd.PerformClick() }); $eNew.Add_Click({ $btnNew.PerformClick() })
$empty.Controls.AddRange(@(
    (New-Center '📂' 110 60 (New-Object Drawing.Font 'Segoe UI Emoji', 30) $muted 432),
    (New-Center $L.emptyTitle 172 30 (New-Object Drawing.Font 'Segoe UI Semibold', 14) $fg 432),
    (New-Center $L.emptyDesc 202 40 (New-Object Drawing.Font 'Segoe UI', 9.5) $muted 432), $eAdd, $eNew))
$f.Controls.AddRange(@($head, $hint, $empty, $wrap, $btnAdd, $btnRoot, $btnNew, $btnSet))

# ekranlar: ana pencerenin üstünü kaplayan paneller
# Size baştan verilmeli: yoksa panel 200x100 doğar, sonra büyüyünce Anchor'lı çocuklar kayar
function New-Screen { $p = New-Object Windows.Forms.Panel -Property @{ Size = $f.ClientSize; Dock = 'Fill'; BackColor = $bg; Visible = $false }; $f.Controls.Add($p); $p }
function Show-Screen($p) { $p.Visible = $true; $p.BringToFront() }
function Restart-Panel([string]$a) {
    Start-Process powershell.exe -ArgumentList "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" $a"; $f.Close()
}

# ---------- ayarlar ekranı ----------
$pSet = New-Screen
$back = New-Flat '←' 12 14 34 $bg 'Top,Left' 34
$back.ForeColor = $fg; $back.Font = New-Object Drawing.Font 'Segoe UI', 13; $back.FlatAppearance.MouseOverBackColor = $card
$back.Add_Click({ $pSet.Visible = $false })
$fSec = New-Object Drawing.Font 'Segoe UI Semibold', 10.5
$pSet.Controls.AddRange(@($back, (New-Text $L.settings 50 15 (New-Object Drawing.Font 'Segoe UI Semibold', 16)),
    (New-Text $L.language 20 84 $fSec), (New-Text $L.openMode 20 176 $fSec), (New-Text $L.root 20 268 $fSec),
    (New-Text $L.projDesc 20 292 $fPath $muted)))
$i = 0
foreach ($o in @(@('tr', 'Türkçe'), @('en', 'English'))) {
    $b = New-Flat $o[1] (20 + 210 * $i++) 112 200 $(if ($o[0] -eq $lang) { $accent } else { $card }); $b.Tag = $o[0]
    # dil değişince yeniden başlat: tüm metinleri tek tek güncellemekten basit
    $b.Add_Click({ param($s) if ($s.Tag -ne $lang) { Set-Pref Lang $s.Tag; Restart-Panel '-Settings' } })
    $pSet.Controls.Add($b)
}
$i = 0
$modeBtns = foreach ($o in @(@('', $L.newConv), @('--continue', $L.contConv))) {
    $b = New-Flat $o[1] (20 + 210 * $i++) 204 200 $(if ($o[0] -eq $openFlags) { $accent } else { $card }); $b.Tag = $o[0]
    $b.Add_Click({ param($s) Set-Pref OpenMode $s.Tag; $script:openFlags = $s.Tag
        foreach ($m in $modeBtns) { $m.BackColor = $(if ($m.Tag -eq $s.Tag) { $accent } else { $card }) } })
    $pSet.Controls.Add($b); $b
}
$pathBox = New-Object Windows.Forms.Label -Property @{ Text = $projRoot; Left = 20; Top = 318; Width = 290; Height = 38; BackColor = $card; ForeColor = $fg
    TextAlign = 'MiddleLeft'; AutoEllipsis = $true; Padding = '10,0,6,0'; Anchor = 'Top,Left,Right' }
$bPath = New-Flat $L.change 320 318 120 $card 'Top,Right'
$bPath.Add_Click({ $p = Pick-Folder $L.root $projRoot; if ($p) { Set-Pref ProjRoot $p; $script:projRoot = $p; $pathBox.Text = $p } })
$bIntro = New-Flat $L.showIntro 20 400 200 $card
$bIntro.Add_Click({ Show-Screen $pIntro })
$link = New-Object Windows.Forms.LinkLabel -Property @{ Text = 'Claunchpad  ·  github.com/efesengul/claunchpad'; Left = 20; Top = 588; AutoSize = $true
    Anchor = 'Bottom,Left'; LinkColor = $muted; ActiveLinkColor = $accent; LinkBehavior = 'HoverUnderline' }
$link.Add_LinkClicked({ Start-Process 'https://github.com/efesengul/claunchpad' })
$pSet.Controls.AddRange(@($pathBox, $bPath, $bIntro, $link))

# ---------- karşılama ekranı (ilk açılış) ----------
$pIntro = New-Screen
$logo = New-Object Windows.Forms.PictureBox -Property @{ Image = $app; SizeMode = 'Zoom'; Left = 174; Top = 96; Width = 112; Height = 112; Anchor = 'Top' }
$bStart = New-Flat $L.start 130 470 200 $accent 'Top' 46
$bStart.Font = New-Object Drawing.Font 'Segoe UI Semibold', 10.5
$bStart.Add_Click({ Set-Pref IntroSeen 1; $pIntro.Visible = $false })
$fFeat = New-Object Drawing.Font 'Segoe UI', 9.75
$pIntro.Controls.AddRange(@($logo, (New-Center 'Claunchpad' 222 48 (New-Object Drawing.Font 'Segoe UI Semibold', 24) $fg 460),
    (New-Center $L.introDesc 274 46 (New-Object Drawing.Font 'Segoe UI', 10.5) $muted 460),
    (New-Center $L.introF1 344 24 $fFeat $fg 460), (New-Center $L.introF2 370 24 $fFeat $fg 460), (New-Center $L.introF3 396 24 $fFeat $fg 460), $bStart))

function Refresh-List {
    $list.Items.Clear(); $icons.Clear()
    foreach ($it in Get-Items) {
        if (-not $it.Exists) {                                   # otomatik onar
            $found = Find-Moved $it.Dir
            if ($found) { Update-Location $it.Dir $found; $it.Dir = $found; $it.Exists = $true }
        }
        $icons[$it.Lnk] = Get-IconBitmap $it.Icon 48
        [void]$list.Items.Add($it)
    }
    $none = $list.Items.Count -eq 0; $empty.Visible = $none; $wrap.Visible = -not $none   # Visible okuması pencere açılmadan hep false
}

# satır içi düğmeler; liste kaydırma çubuğu kadar geniş olduğundan görünen genişlik $wrap'tan alınır
$fBtn = New-Object Drawing.Font 'Segoe UI Semibold', 9
function Get-RowButtons([Drawing.Rectangle]$r) {
    $right = [Math]::Min($r.Right, $wrap.ClientSize.Width) - 14; $y = $r.Y + 18
    @{ Run = New-Object Drawing.Rectangle ($right - 84), $y, 84, 30
       Dir = New-Object Drawing.Rectangle ($right - 84 - 8 - 70), $y, 70, 30 }
}

$list.Add_DrawItem({ param($s, $e)
    if ($e.Index -lt 0) { return }
    $it = $list.Items[$e.Index]; $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'ClearTypeGridFit'
    $r = $e.Bounds; $g.FillRectangle((New-Object Drawing.SolidBrush $bg), $r)
    $isSel = ($e.State -band [Windows.Forms.DrawItemState]::Selected) -ne 0
    $box = New-Object Drawing.Drawing2D.GraphicsPath
    $w = [Math]::Min($r.Width, $wrap.ClientSize.Width) - 4; $h = $r.Height - 6; $x = $r.X + 2; $y = $r.Y + 3; $rad = 10
    $box.AddArc($x, $y, 2 * $rad, 2 * $rad, 180, 90); $box.AddArc($x + $w - 2 * $rad, $y, 2 * $rad, 2 * $rad, 270, 90)
    $box.AddArc($x + $w - 2 * $rad, $y + $h - 2 * $rad, 2 * $rad, 2 * $rad, 0, 90); $box.AddArc($x, $y + $h - 2 * $rad, 2 * $rad, 2 * $rad, 90, 90)
    $g.FillPath((New-Object Drawing.SolidBrush ($(if ($isSel) { $sel } else { $card }))), $box)
    if ($icons[$it.Lnk]) { $g.DrawImage($icons[$it.Lnk], $x + 10, $y + 6, 48, 48) }
    $textW = $w - 84 - 170
    $g.DrawString($it.Name, $fTitle, (New-Object Drawing.SolidBrush $fg), (New-Object Drawing.RectangleF ($x + 70), ($y + 8), $textW, 24),
        (New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisCharacter'; FormatFlags = 'NoWrap' }))
    $sub = if ($it.Exists) { $it.Dir -replace [regex]::Escape($HOME), '~' } else { $L.missing }
    $tr = New-Object Drawing.RectangleF ($x + 72), ($y + 34), $textW, 18
    $g.DrawString($sub, $fPath, (New-Object Drawing.SolidBrush ($(if ($it.Exists) { $muted } else { $bad }))), $tr,
        (New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisPath'; FormatFlags = 'NoWrap' }))
    $btn = Get-RowButtons $r
    $center = New-Object Drawing.StringFormat -Property @{ Alignment = 'Center'; LineAlignment = 'Center' }
    $alpha = if ($it.Exists) { 255 } else { 70 }
    foreach ($b in @(@($btn.Dir, [Drawing.Color]::FromArgb($alpha, 70, 66, 60), $L.folder), @($btn.Run, [Drawing.Color]::FromArgb($alpha, $accent), 'Claude ▶'))) {
        $p = New-Object Drawing.Drawing2D.GraphicsPath; $bx = $b[0]; $br = 8
        $p.AddArc($bx.X, $bx.Y, 2 * $br, 2 * $br, 180, 90); $p.AddArc($bx.Right - 2 * $br, $bx.Y, 2 * $br, 2 * $br, 270, 90)
        $p.AddArc($bx.Right - 2 * $br, $bx.Bottom - 2 * $br, 2 * $br, 2 * $br, 0, 90); $p.AddArc($bx.X, $bx.Bottom - 2 * $br, 2 * $br, 2 * $br, 90, 90)
        $g.FillPath((New-Object Drawing.SolidBrush $b[1]), $p)
        $g.DrawString($b[2], $fBtn, (New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb($alpha, 255, 255, 255))), [Drawing.RectangleF]$bx, $center)
    }
})
$list.Add_Resize({ $list.Invalidate() })
function Sel { $list.SelectedItem }
function Pick-Folder($desc, $start) {
    $d = New-Object Windows.Forms.FolderBrowserDialog -Property @{ Description = $desc; SelectedPath = $start }
    if ($d.ShowDialog($f) -eq 'OK') { $d.SelectedPath }
}
function Try-Do([scriptblock]$sb) { try { & $sb } catch { [void][Windows.Forms.MessageBox]::Show($f, $_.Exception.Message, $L.oops, 'OK', 'Warning') }; Refresh-List }

$menu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin = $false; Font = (New-Object Drawing.Font 'Segoe UI', 9.5) }
function Add-Menu($text, [scriptblock]$sb) { $i = $menu.Items.Add($text); $i.Add_Click($sb); $i }
$mOpen = Add-Menu $L.mOpen { $it = Sel; Start-Claude $it.Dir $it.Name '' }
$mCont = Add-Menu $L.mCont { $it = Sel; Start-Claude $it.Dir $it.Name '--continue' }
$mPick = Add-Menu $L.mPick { $it = Sel; Start-Claude $it.Dir $it.Name '--resume' }
$mExp  = Add-Menu $L.mExp { Start-Process explorer.exe (Sel).Dir }
$mCode = if (Get-Command code -ErrorAction SilentlyContinue) { Add-Menu $L.mCode { Start-Process code -ArgumentList "`"$((Sel).Dir)`"" -WindowStyle Hidden } }
$mCopy = Add-Menu $L.mCopy { [Windows.Forms.Clipboard]::SetText((Sel).Dir) }
[void]$menu.Items.Add('-')
$mRen  = Add-Menu $L.mRen { $it = Sel
    $n = [Microsoft.VisualBasic.Interaction]::InputBox($L.newName, $L.mRen, $it.Name)
    if ($n -and $n -ne $it.Name) { Try-Do { Remove-Item -LiteralPath $it.Lnk; Set-Shortcut $it.Dir $n } } }
$mLogo = Add-Menu $L.mLogo { $it = Sel
    $d = New-Object Windows.Forms.OpenFileDialog -Property @{ Filter = "$($L.image)|*.png;*.jpg;*.jpeg;*.bmp"; InitialDirectory = $it.Dir }
    if ($d.ShowDialog($f) -eq 'OK') { Try-Do { Copy-Item -LiteralPath $d.FileName (Join-Path $iconDir "$($it.Name)-logo.png") -Force
        Remove-Item -LiteralPath (Join-Path $iconDir "$($it.Name)-nologo") -ErrorAction SilentlyContinue; Set-Shortcut $it.Dir $it.Name } } }
$mLetter = Add-Menu $L.mLetter { $it = Sel
    Try-Do { Remove-Item -LiteralPath (Join-Path $iconDir "$($it.Name)-logo.png") -ErrorAction SilentlyContinue
        $null = New-Item -ItemType File -Force (Join-Path $iconDir "$($it.Name)-nologo"); Set-Shortcut $it.Dir $it.Name } }
$mMove = Add-Menu $L.mMove { $it = Sel
    $p = Pick-Folder ($L.moveTo -f $it.Name) $projRoot
    if ($p) { Try-Do { Move-Project $it.Dir $p | Out-Null } } }
$mRel  = Add-Menu $L.mRel { $it = Sel
    $p = Pick-Folder ($L.relTo -f $it.Name) $projRoot
    if ($p) { Try-Do { Update-Location $it.Dir $p } } }
[void]$menu.Items.Add('-')
$mDel  = Add-Menu $L.mDel { $it = Sel
    if ([Windows.Forms.MessageBox]::Show($f, ($L.delAsk -f $it.Name), $L.del, 'YesNo') -eq 'Yes') {
        Try-Do { Remove-Item -LiteralPath $it.Lnk; Get-ChildItem -LiteralPath $iconDir -Filter "$($it.Name)-*.ico" | Remove-Item } } }
$menu.Add_Opening({ param($s, $e)
    $it = Sel; if (-not $it) { $e.Cancel = $true; return }
    foreach ($m in $mOpen, $mCont, $mPick, $mExp, $mCode, $mCopy, $mMove, $mLogo) { if ($m) { $m.Enabled = $it.Exists } }
    $mRel.Font = New-Object Drawing.Font $menu.Font, ($(if ($it.Exists) { 'Regular' } else { 'Bold' }))
})
$list.ContextMenuStrip = $menu

$list.Add_MouseDown({ param($s, $e) $i = $list.IndexFromPoint($e.Location); if ($i -ge 0) { $list.SelectedIndex = $i } })
$list.Add_DoubleClick({ $it = Sel; if ($it -and $it.Exists) { Start-Claude $it.Dir $it.Name $openFlags } })

function Hit-Button($pt) {   # imleç hangi satırın hangi düğmesinde: @(öğe, 'Run'|'Dir') ya da $null
    $i = $list.IndexFromPoint($pt); if ($i -lt 0) { return }
    $btn = Get-RowButtons $list.GetItemRectangle($i)
    foreach ($k in 'Run', 'Dir') { if ($btn[$k].Contains($pt)) { return , @($list.Items[$i], $k) } }
}
$list.Add_MouseClick({ param($s, $e)
    if ($e.Button -ne 'Left') { return }
    $h = Hit-Button $e.Location; if (-not $h -or -not $h[0].Exists) { return }
    if ($h[1] -eq 'Run') { Start-Claude $h[0].Dir $h[0].Name $openFlags } else { Start-Process explorer.exe $h[0].Dir }
})
$list.Add_MouseMove({ param($s, $e) $list.Cursor = $(if (Hit-Button $e.Location) { [Windows.Forms.Cursors]::Hand } else { [Windows.Forms.Cursors]::Default }) })
$list.Add_KeyDown({ param($s, $e)
    $it = Sel; if (-not $it) { return }
    if ($e.KeyCode -eq 'Enter' -and $it.Exists) { Start-Claude $it.Dir $it.Name $(if ($e.Shift) { '--continue' } else { $openFlags }) }
    if ($e.KeyCode -eq 'Delete') { $mDel.PerformClick() }
    if ($e.KeyCode -eq 'F2') { $mRen.PerformClick() }
})

$btnAdd.Add_Click({ $p = Pick-Folder $L.pickAdd $projRoot; if ($p) { Try-Do { Set-Shortcut $p } } })
$btnRoot.Add_Click({ $null = New-Item -ItemType Directory -Force $projRoot; Start-Process explorer.exe $projRoot })
$btnNew.Add_Click({
    $n = [Microsoft.VisualBasic.Interaction]::InputBox(($L.newAsk -f $projRoot), $L.new, '')
    if ($n) { Try-Do { $d = Join-Path $projRoot $n; if (Test-Path -LiteralPath $d) { throw ($L.already -f $d) }
        $null = New-Item -ItemType Directory $d; Set-Shortcut $d; Start-Claude $d $n '' } } })

$list.AllowDrop = $true
foreach ($c in $f, $list, $empty) {
    $c.Add_DragEnter({ param($s, $e) if ($e.Data.GetDataPresent('FileDrop')) { $e.Effect = 'Copy' } })
    $c.Add_DragDrop({ param($s, $e)
        Try-Do { foreach ($p in $e.Data.GetData('FileDrop')) { if (Test-Path -LiteralPath $p -PathType Container) { Set-Shortcut $p } } } })
}

Refresh-List
if (-not (Get-Pref IntroSeen)) { Show-Screen $pIntro }
if ($Settings) { Show-Screen $pSet }
[void]$f.ShowDialog()
