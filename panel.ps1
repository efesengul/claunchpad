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
    addFirst = '+  İlk projeni ekle'; createNew = 'Sıfırdan yeni proje'; ok = 'Tamam'; cancel = 'İptal'
    test = 'Test'; noTest = 'Çalışan localhost sunucusu ya da .html dosyası bulunamadı. Önce sunucuyu başlat (ör. npm run dev).'
    mAlt = 'Sekmeye taşı'; accName = 'Sekme adı:'; acc = 'Sekme {0}'; tabTip = 'Sağ tık: ad ve Claude hesabı  ·  Projeyi buraya sürükle: taşı'
    newTab = 'Yeni sekme (varsayılan Claude hesabıyla; sağ tıkla değiştirilebilir)'; tabAcc = 'Claude hesabı'
    accMain = 'Varsayılan hesap  (~\.claude)'; accSep = 'Ayrı hesap  (~\.claude-{0})'; accNew = 'Yeni ayrı hesap (ilk açılışta giriş ister)' }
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
    addFirst = '+  Add your first project'; createNew = 'Start a new project'; ok = 'OK'; cancel = 'Cancel'
    test = 'Test'; noTest = 'No running localhost server or .html file found. Start the server first (e.g. npm run dev).'
    mAlt = 'Move to tab'; accName = 'Tab name:'; acc = 'Tab {0}'; tabTip = 'Right-click: name and Claude account  ·  Drop a project here: move'
    newTab = 'New tab (uses the default Claude account; right-click to change)'; tabAcc = 'Claude account'
    accMain = 'Default account  (~\.claude)'; accSep = 'Separate account  (~\.claude-{0})'; accNew = 'New separate account (asks you to log in on first use)' }
}[$lang]

# ayarlardan; yoksa mevcut projeler\ klasörü (dil değişse de korunur), o da yoksa dile göre
$projRoot = Get-Pref ProjRoot
if (-not $projRoot) { $projRoot = Join-Path $HOME $(if (Test-Path -LiteralPath (Join-Path $HOME 'projeler')) { 'projeler' } else { $L.projDir }) }
$openFlags = [string](Get-Pref OpenMode)   # çift tık / ▶: '' ya da '--continue'
$claudeExe = (Get-Command claude -ErrorAction SilentlyContinue).Source
# Claude hesapları: 0 = ~\.claude (varsayılan), n = ~\.claude-(n+1); CLAUDE_CONFIG_DIR ayrı klasörü gösterince giriş/geçmiş ayrı tutulur
$mainDir = Join-Path $HOME '.claude'
function Get-AccDir([int]$a) { if ($a -gt 0) { Join-Path $HOME ".claude-$($a + 1)" } else { $mainDir } }
function Get-Accs { 0; foreach ($d in Get-ChildItem -LiteralPath $HOME -Directory -Force -Filter '.claude-*') { if ($d.Name -match '^\.claude-(\d+)$') { [int]$Matches[1] - 1 } } }
# sekmeler projeleri gruplar; her sekmenin hesabı ayarlanabilir (TabAccN). Eski sürümde 2. sekme ayrı hesaptı, varsayılanı o kalır
$tabCount = [Math]::Max(2, [int](Get-Pref TabCount))
function Get-TabAcc([int]$t) { $v = Get-Pref "TabAcc$($t + 1)"; if ($null -ne $v) { [int]$v } elseif ($t -eq 1) { 1 } else { 0 } }
# adlar ayarlarda (sekmeye sağ tık)
$tabNames = @(foreach ($i in 1..$tabCount) { $v = Get-Pref "Acc$i"; if ($v) { $v } else { $L.acc -f $i } })
$curTab = [Math]::Min([int](Get-Pref TabAlt), $tabCount - 1)
# sekme renkleri: ana hesap turuncu, ikinci mor, sonrakiler sırayla
$tabCols = @(@(217, 119, 87), @(150, 105, 230), @(70, 140, 220), @(70, 170, 120), @(210, 160, 60), @(210, 90, 150)) | ForEach-Object { [Drawing.Color]::FromArgb($_[0], $_[1], $_[2]) }
function Get-TabCol([int]$a, [double]$k = 1) { $c = $tabCols[$a % $tabCols.Count]; [Drawing.Color]::FromArgb($c.R * $k, $c.G * $k, $c.B * $k) }
$shell    = New-Object -ComObject WScript.Shell
$shellApp = New-Object -ComObject Shell.Application   # WScript.Shell yolları ANSI okur/yazar (ı → i); klasör yolu bununla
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
        Where-Object { $_.FullName -notmatch '\\(node_modules|tools|dist|out|\.git)\\' -and -not $_.FullName.StartsWith("$iconDir\", 'OrdinalIgnoreCase') } |   # panelin kendi icons\ klasörü başka projenin logosunu içerir
        Sort-Object Name -Descending |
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
function New-ProjectIcon([string]$dir, [string]$name, [int]$tab) {
    $bmp = Get-ClaudeBitmap
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'; $g.TextRenderingHint = 'AntiAliasGridFit'
    $x = 112; $s = 140; $ring = $(if ($tab) { 16 } else { 10 })   # diğer sekmeler: masaüstünde de ayırt edilsin diye kalın renkli çerçeve
    $g.FillPath((New-Object Drawing.SolidBrush ($(if ($tab) { Get-TabCol $tab } else { [Drawing.Color]::FromArgb(26, 18, 16) }))),(New-RoundRect ($x - $ring) ($x - $ring) ($s + 2 * $ring) 40))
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

function Get-Link([string]$lnk) { $shellApp.NameSpace((Split-Path $lnk)).ParseName((Split-Path $lnk -Leaf)).GetLink }

function Get-Items {
    Get-Lnks | Sort-Object Name | ForEach-Object {
        $l = $shell.CreateShortcut($_.FullName); $k = Get-Link $_.FullName; $dir = $k.WorkingDirectory
        $acc = $(if ($k.Arguments -match "CLAUDE_CONFIG_DIR='[^']*\\\.claude-(\d+)'") { [int]$Matches[1] - 1 } else { 0 })
        $tab = $(if ($k.Arguments -match "CLAUNCHPAD_TAB='(\d+)'") { [int]$Matches[1] } else { $acc })   # eski kısayollar: sekme = hesap
        [pscustomobject]@{ Name = $_.BaseName.Substring(9); Dir = $dir; Lnk = $_.FullName; Acc = $acc; Tab = $tab
                           Icon = ($l.IconLocation -split ',')[0]; Exists = (Test-Path -LiteralPath $dir) }
    }
}

# CLAUDE_CODE_DISABLE_TERMINAL_TITLE: claude terminal başlığını değiştirmesin, sekme proje adıyla kalsın
function Get-EnvPrefix([int]$acc, [int]$tab) {
    "`$env:CLAUDE_CODE_DISABLE_TERMINAL_TITLE='1'; " + $(if ($tab) { "`$env:CLAUNCHPAD_TAB='$tab'; " }) + $(if ($acc) { "`$env:CLAUDE_CONFIG_DIR='$(Get-AccDir $acc)'; " })
}

function Set-Shortcut([string]$dir, [string]$name, [int]$tab) {
    if (-not $dir -or -not (Test-Path -LiteralPath $dir -PathType Container)) { throw ($L.noDir -f $dir) }
    if (-not $name) { $name = Split-Path $dir -Leaf }
    $name = $name -replace "['`"\\/:*?<>|]", ''
    $acc = Get-TabAcc $tab; if ($acc) { Initialize-AccDir $acc }
    $path = Join-Path (Get-LnkDir) "Claude - $name.lnk"
    $tmp = Join-Path (Get-LnkDir) "claunchpad-$([guid]::NewGuid().ToString('N')).lnk"   # WScript dosya adını da ANSI'ye çevirir
    $l = $shell.CreateShortcut($tmp)
    $l.TargetPath = 'powershell.exe'
    $l.IconLocation = (New-ProjectIcon $dir $name $tab) + ',0'
    $l.Save()
    Move-Item -LiteralPath $tmp -Destination $path -Force
    $k = Get-Link $path   # Türkçe karakterli yol/ad için Unicode yaz
    $k.Arguments = "-NoExit -Command `"`$host.UI.RawUI.WindowTitle='$name'; $(Get-EnvPrefix $acc $tab)claude`""
    $k.WorkingDirectory = $dir; $k.Description = $dir; $k.Save()
}

function Encode-ClaudePath([string]$p) { $p -replace '[^A-Za-z0-9]', '-' }

# Claude'un proje geçmişini/hafızasını yeni yola ya da diğer hesaba kopyalar (silmez; eski kopya yedek kalır)
# birleştirir: hedefte olmayan ya da daha yeni olan dosyalar kopyalanır, hedefteki yeniler korunur
function Copy-ClaudeHistory([string]$old, [string]$new, [string]$from = $mainDir, [string]$to = $from) {
    $eo = Encode-ClaudePath $old; $en = Encode-ClaudePath $new
    Get-ChildItem -LiteralPath (Join-Path $from 'projects') -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -eq $eo -or $_.Name.StartsWith("$eo-") } | ForEach-Object {
            $dest = Join-Path $to ('projects\' + $en + $_.Name.Substring($eo.Length))
            $null = robocopy $_.FullName $dest /E /XO /R:0 /W:0 /NJH /NJS /NFL /NDL
            if ($LASTEXITCODE -ge 8) { throw "robocopy: $($_.FullName) -> $dest" }
        }
}

# ek hesap klasörü: giriş ayrı; eklentiler/skill'ler/agent'lar ana klasörden bağlantıyla paylaşılır, ayarlar bir kez kopyalanır
function Initialize-AccDir([int]$acc) {
    $dir = Get-AccDir $acc
    $null = New-Item -ItemType Directory -Force $dir
    foreach ($d in 'plugins', 'skills', 'agents') {
        $src = Join-Path $mainDir $d; $dst = Join-Path $dir $d
        if ((Test-Path -LiteralPath $src) -and -not (Test-Path -LiteralPath $dst)) { $null = New-Item -ItemType Junction -Path $dst -Value $src }
    }
    $s = Join-Path $mainDir 'settings.json'
    if ((Test-Path -LiteralPath $s) -and -not (Test-Path -LiteralPath (Join-Path $dir 'settings.json'))) { Copy-Item -LiteralPath $s -Destination $dir }
}

# projeyi başka sekmeye taşır; sekmenin hesabı farklıysa konuşmalar + hafıza da o hesaba kopyalanır
function Move-ToTab($it, [int]$tab) {
    if ($tab -eq $it.Tab) { return }
    $acc = Get-TabAcc $tab
    if ($acc -ne $it.Acc) { Copy-ClaudeHistory $it.Dir $it.Dir (Get-AccDir $it.Acc) (Get-AccDir $acc) }
    Set-Shortcut $it.Dir $it.Name $tab
}

# sekmenin hesabını değiştirir; içindeki projelerin kısayolları yeni hesaba geçer, geçmişleri kopyalanır
function Set-TabAcc([int]$tab, [int]$acc) {
    Set-Pref "TabAcc$($tab + 1)" $acc
    foreach ($it in Get-Items | Where-Object { $_.Tab -eq $tab -and $_.Acc -ne $acc }) {
        if ($it.Exists) { Copy-ClaudeHistory $it.Dir $it.Dir (Get-AccDir $it.Acc) (Get-AccDir $acc); Set-Shortcut $it.Dir $it.Name $tab }
    }
}

# Klasör yer değiştirince: içindeki/altındaki tüm kısayolları yeni yola çevir + geçmişi taşı
function Update-Location([string]$old, [string]$new) {
    Get-Items | Where-Object { $_.Dir -eq $old -or $_.Dir.StartsWith("$old\") } | ForEach-Object {
        $k = Get-Link $_.Lnk
        $k.WorkingDirectory = $new + $_.Dir.Substring($old.Length); $k.Description = $k.WorkingDirectory; $k.Save()
    }
    foreach ($a in Get-Accs) { Copy-ClaudeHistory $old $new (Get-AccDir $a) }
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
            Where-Object FullName -notmatch '\\(node_modules|\.git|AppData|\.claude[^\\]*)\\' | Select-Object -ExpandProperty FullName
    }) | Select-Object -Unique
    if ($hits.Count -eq 1) { $hits[0] }
}

function Start-Claude([string]$dir, [string]$name, [string]$flags, [int]$acc, [int]$tab) {
    $name = $name -replace "['`"\\/:*?<>|;]", ''
    $cmd = "`$host.UI.RawUI.WindowTitle='$name'; $(Get-EnvPrefix $acc $tab)claude $flags"
    if (Get-Command wt.exe -ErrorAction SilentlyContinue) {
        # Windows Terminal: açık pencereye yeni sekme, proje adı ve sekme rengiyle; uygulamalar başlığı değiştiremez. wt'de ; komut ayırıcı -> \;
        $c = Get-TabCol $tab; $hex = '#{0:X2}{1:X2}{2:X2}' -f $c.R, $c.G, $c.B
        Start-Process wt.exe -ArgumentList ("-w 0 new-tab --title `"$name`" --tabColor $hex --suppressApplicationTitle -d `"$dir`" powershell.exe -NoExit -Command `"$cmd`"" -replace ';', '\;')
        return
    }
    # "start <başlık>" ile aç: doğrudan powershell.exe başlatılırsa Windows HKCU\Console'daki mavi PowerShell temasını uygular
    Start-Process cmd.exe -WorkingDirectory $dir -WindowStyle Hidden -ArgumentList "/c start `"$name`" powershell.exe -NoExit -Command `"$cmd`""
}

# Test: projenin klasöründen çalışan bir sürecin dinlediği localhost portu, yoksa en sığdaki index.html (3 kat alta kadar) / kökteki ilk .html
function Get-TestTarget([string]$dir) {
    $pids = @(Get-CimInstance Win32_Process -Property ProcessId, CommandLine |
        Where-Object { $_.CommandLine -and $_.CommandLine.IndexOf("$dir\", [StringComparison]::OrdinalIgnoreCase) -ge 0 } | ForEach-Object ProcessId)
    $port = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Where-Object { $_.OwningProcess -in $pids } |
        Sort-Object LocalPort | Select-Object -First 1 -ExpandProperty LocalPort
    if ($port) { return "http://localhost:$port" }
    $q = @($dir)   # katman katman ara; node_modules, .git, yedek/arşiv klasörlerine girme
    for ($i = 0; $i -le 3 -and $q; $i++) {
        foreach ($d in $q) { $h = Join-Path $d 'index.html'; if (Test-Path -LiteralPath $h) { return $h } }
        $q = @($q | ForEach-Object { Get-ChildItem -LiteralPath $_ -Directory -ErrorAction SilentlyContinue |
            Where-Object Name -notmatch '^(node_modules|\..*|archive|backup.*|vendor|coverage)$' | ForEach-Object FullName })
    }
    Get-ChildItem -LiteralPath $dir -Filter *.html -File -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
}

# .html dosyasını kendi klasöründen http ile sun: "/style.css" gibi kök yolları file:// ile kırılır.
# Panelin kendi içinde (arka plan runspace) çalışır, panel kapanınca biter; aynı klasör ikinci kez sunulmaz.
# Ayrı gizli powershell + -EncodedCommand antivirüslere (Kaspersky) trojan gibi görünüyordu.
$servers = @{}
$serveScript = {
    param($root, $port, $owner)
    $mime = @{ '.html' = 'text/html; charset=utf-8'; '.htm' = 'text/html; charset=utf-8'; '.css' = 'text/css'; '.js' = 'text/javascript'; '.mjs' = 'text/javascript'
        '.json' = 'application/json'; '.webmanifest' = 'application/manifest+json'; '.svg' = 'image/svg+xml'; '.png' = 'image/png'; '.jpg' = 'image/jpeg'
        '.jpeg' = 'image/jpeg'; '.gif' = 'image/gif'; '.webp' = 'image/webp'; '.ico' = 'image/x-icon'; '.woff' = 'font/woff'; '.woff2' = 'font/woff2'
        '.ttf' = 'font/ttf'; '.mp4' = 'video/mp4'; '.webm' = 'video/webm'; '.mp3' = 'audio/mpeg'; '.txt' = 'text/plain; charset=utf-8'; '.xml' = 'application/xml' }
    $l = New-Object Net.HttpListener; $l.Prefixes.Add("http://localhost:$port/"); $l.Start()
    while ($true) {
        $t = $l.GetContextAsync(); while (-not $t.Wait(1000)) { if (-not (Get-Process -Id $owner -ErrorAction SilentlyContinue)) { exit } }
        $r = $t.Result.Response
        try {
            $p = [IO.Path]::GetFullPath((Join-Path $root ([Uri]::UnescapeDataString($t.Result.Request.Url.AbsolutePath).TrimStart('/'))))
            if (Test-Path -LiteralPath $p -PathType Container) { $p = Join-Path $p 'index.html' }
            elseif (-not (Test-Path -LiteralPath $p) -and (Test-Path -LiteralPath "$p.html")) { $p = "$p.html" }   # /about -> about.html
            if (($p + '\').StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $p -PathType Leaf)) {
                $b = [IO.File]::ReadAllBytes($p); $c = $mime[[IO.Path]::GetExtension($p).ToLower()]
                $r.ContentType = $(if ($c) { $c } else { 'application/octet-stream' }); $r.OutputStream.Write($b, 0, $b.Length)
            } else { $r.StatusCode = 404 }
        } catch { $r.StatusCode = 500 }
        try { $r.Close() } catch {}
    }
}
function Start-StaticServer([string]$file) {
    $root = (Split-Path $file -Parent).TrimEnd('\') + '\'
    $port = $servers[$root]
    if (-not $port -or -not (Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue)) {
        $tl = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback), 0; $tl.Start(); $port = $tl.LocalEndpoint.Port; $tl.Stop()
        $null = [PowerShell]::Create().AddScript($serveScript).AddArgument($root).AddArgument($port).AddArgument($PID).BeginInvoke()
        for ($i = 0; $i -lt 40 -and -not (Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 150 }
        $servers[$root] = $port
    }
    $leaf = Split-Path $file -Leaf
    "http://localhost:$port/" + $(if ($leaf -ne 'index.html') { [Uri]::EscapeDataString($leaf) })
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

$f = New-Object Windows.Forms.Form -Property @{ Text = 'Claunchpad'; ClientSize = '460,620'; StartPosition = 'CenterScreen'   # düzen 460'a göre; açılışta 520'ye genişler
    BackColor = $bg; ForeColor = $fg; Font = $fPath; AllowDrop = $true; MinimumSize = '380,360' }
$app = Get-ClaudeBitmap; $f.Icon = [Drawing.Icon]::FromHandle($app.GetHicon())
$f.Add_HandleCreated({ $v = 1; [void][N]::DwmSetWindowAttribute($f.Handle, 20, [ref]$v, 4) })   # koyu başlık çubuğu

$head = New-Object Windows.Forms.Label -Property @{ Text = 'Claunchpad'; Font = (New-Object Drawing.Font 'Segoe UI Semibold', 16); AutoSize = $true; Left = 18; Top = 16 }
$hint = New-Object Windows.Forms.Label -Property @{ Text = $L.hint; ForeColor = $muted; AutoSize = $true; Left = 20; Top = 50 }

# kaydırma çubuğu açık renkli ve temalanamıyor -> çerçeveyle kesip gizle, tekerlek yine kaydırır
$wrap = New-Object Windows.Forms.Panel -Property @{ Left = 14; Top = 118; Width = 432; Height = 432; Anchor = 'Top,Bottom,Left,Right' }
$sbw = [Windows.Forms.SystemInformation]::VerticalScrollBarWidth
$list = New-Object Windows.Forms.ListBox -Property @{ Left = 0; Top = 0; Width = (432 + $sbw); Height = 432; Anchor = 'Top,Bottom,Left,Right'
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

# sekmeler projeleri gruplar; sağ tık: ad + Claude hesabı, projeyi üstüne bırakmak o sekmeye taşır
# shortcut: sekmeler sığmazsa sağdakiler kesilir (kaydırma yok); çok sekme istenirse kaydırma ekle
$tabBar = New-Object Windows.Forms.FlowLayoutPanel -Property @{ Left = 14; Top = 76; Width = 432; Height = 32; Anchor = 'Top,Left,Right'; WrapContents = $false }
$tabTip = New-Object Windows.Forms.ToolTip
$fTab = New-Object Drawing.Font 'Segoe UI Semibold', 9.5   # New-Flat'in yazı tipi
function Get-TabWidth($text) { [Math]::Max(120, [Windows.Forms.TextRenderer]::MeasureText($text, $fTab).Width + 28) }
function Add-Tab([int]$i) {
    $b = New-Flat $tabNames[$i] 0 0 (Get-TabWidth $tabNames[$i]) $card 'Top,Left' 32; $b.Tag = $i; $b.Margin = '0,0,8,0'; $b.AllowDrop = $true
    $tabTip.SetToolTip($b, $L.tabTip)
    $b.Add_Click({ param($s) $script:curTab = $s.Tag; Set-Pref TabAlt $s.Tag; Update-Tabs; Refresh-List })
    $b.Add_MouseUp({ param($s, $e) if ($e.Button -eq 'Right') { $script:menuBtn = $s; $tabMenu.Show($s, $e.Location) } })
    # listeden sürüklenen proje (bkz. $list MouseMove)
    $b.Add_DragEnter({ param($s, $e) if ($dragItem -and $dragItem.Tab -ne $s.Tag) { $e.Effect = 'Move' } })
    $b.Add_DragDrop({ param($s, $e) $it = $dragItem; Try-Do { Move-ToTab $it $s.Tag } })
    $tabBar.Controls.Add($b)
}
foreach ($i in 0..($tabCount - 1)) { Add-Tab $i }
# sekmeye sağ tık: ad + hangi Claude hesabıyla açılacağı
$menuBtn = $null
$tabMenu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin = $false; Font = (New-Object Drawing.Font 'Segoe UI', 9.5) }
$tRen = $tabMenu.Items.Add($L.mRen)
$tRen.Add_Click({ $s = $menuBtn; $n = Read-Text $L.accName $s.Text $s.Text
    if ($n) { Set-Pref "Acc$($s.Tag + 1)" $n; $script:tabNames[$s.Tag] = $n; $s.Text = $n; $s.Width = Get-TabWidth $n; $list.Invalidate() } })
$tAcc = $tabMenu.Items.Add($L.tabAcc)
$tabMenu.Add_Opening({
    $tAcc.DropDownItems.Clear(); $cur = Get-TabAcc $menuBtn.Tag
    $accs = @(@(Get-Accs) + $cur | Sort-Object -Unique)
    foreach ($a in @($accs) + ($accs[-1] + 1)) {   # son: yeni ayrı hesap
        $t = $(if ($a -eq 0) { $L.accMain } elseif ($a -in $accs) { $L.accSep -f ($a + 1) } else { $L.accNew })
        $m = $tAcc.DropDownItems.Add($t); $m.Tag = $a; $m.Checked = $a -eq $cur
        $m.Add_Click({ param($s) if (-not $s.Checked) { $tab = $menuBtn.Tag; Try-Do { if ($s.Tag) { Initialize-AccDir $s.Tag }; Set-TabAcc $tab $s.Tag } } })
    } })
$btnTab = New-Flat '+' 0 0 32 $card 'Top,Left' 32; $btnTab.Margin = '0,0,0,0'; $btnTab.Font = New-Object Drawing.Font 'Segoe UI', 12
$tabTip.SetToolTip($btnTab, $L.newTab)
$btnTab.Add_Click({
    $n = Read-Text $L.accName $L.newTab ($L.acc -f ($tabCount + 1)); if (-not $n) { return }
    $i = $script:tabCount; $script:tabCount++; $script:tabNames += $n
    Set-Pref TabCount $tabCount; Set-Pref "Acc$($i + 1)" $n
    Add-Tab $i; $tabBar.Controls.SetChildIndex($btnTab, $tabBar.Controls.Count - 1)
    $script:curTab = $i; Set-Pref TabAlt $i; Update-Tabs; Refresh-List })
$tabBar.Controls.Add($btnTab)
function Update-Tabs { foreach ($b in $tabBar.Controls) { if ($b.Tag -is [int]) { $b.BackColor = $(if ($b.Tag -eq $curTab) { Get-TabCol $b.Tag } else { $card }) } } }

# boş liste: ilk projeyi eklemeye yönlendiren alan (aynı zamanda bırakma alanı)
$empty = New-Object Windows.Forms.Panel -Property @{ Left = 14; Top = 118; Width = 432; Height = 432; Anchor = 'Top,Bottom,Left,Right'; Visible = $false; AllowDrop = $true }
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
$f.Controls.AddRange(@($head, $hint, $empty, $wrap, $btnAdd, $btnRoot, $btnNew, $btnSet, $tabBar))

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
    foreach ($it in Get-Items | Where-Object { $_.Tab -eq $curTab }) {   # yalnız açık sekmenin projeleri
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
$fBadge = New-Object Drawing.Font 'Segoe UI', 7.5, ([Drawing.FontStyle]::Bold)
function Get-RowButtons([Drawing.Rectangle]$r) {
    $right = [Math]::Min($r.Right, $wrap.ClientSize.Width) - 14; $y = $r.Y + 18
    @{ Run = New-Object Drawing.Rectangle ($right - 84), $y, 84, 30
       Dir = New-Object Drawing.Rectangle ($right - 84 - 8 - 70), $y, 70, 30
       Test = New-Object Drawing.Rectangle ($right - 84 - 8 - 70 - 8 - 52), $y, 52, 30 }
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
    $g.FillPath((New-Object Drawing.SolidBrush ($(if ($it.Tab) { Get-TabCol $it.Tab $(if ($isSel) { 0.56 } else { 0.43 }) } elseif ($isSel) { $sel } else { $card }))), $box)
    if ($icons[$it.Lnk]) { $g.DrawImage($icons[$it.Lnk], $x + 10, $y + 6, 48, 48) }
    $textW = $w - 84 - 230
    $g.DrawString($it.Name, $fTitle, (New-Object Drawing.SolidBrush $fg), (New-Object Drawing.RectangleF ($x + 70), ($y + 8), $textW, 24),
        (New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisCharacter'; FormatFlags = 'NoWrap' }))
    $sub = if ($it.Exists) { $it.Dir -replace [regex]::Escape($HOME), '~' } else { $L.missing }
    $tr = New-Object Drawing.RectangleF ($x + 72), ($y + 34), $textW, 18
    # hesap rozeti: hesap adının baş harfi (R / H gibi)
    $acc = "$($tabNames[$it.Tab])?"; $bb = New-Object Drawing.RectangleF $tr.X, ($tr.Y + 1), 16, 16
    $g.FillEllipse((New-Object Drawing.SolidBrush (Get-TabCol $it.Tab)), $bb)
    $g.DrawString($acc.Substring(0, 1).ToUpper(), $fBadge, [Drawing.Brushes]::White, $bb, (New-Object Drawing.StringFormat -Property @{ Alignment = 'Center'; LineAlignment = 'Center' }))
    $tr.X += 22; $tr.Width -= 22
    $g.DrawString($sub, $fPath, (New-Object Drawing.SolidBrush ($(if ($it.Exists) { $muted } else { $bad }))), $tr,
        (New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisPath'; FormatFlags = 'NoWrap' }))
    $btn = Get-RowButtons $r
    $center = New-Object Drawing.StringFormat -Property @{ Alignment = 'Center'; LineAlignment = 'Center' }
    $alpha = if ($it.Exists) { 255 } else { 70 }
    foreach ($b in @(@($btn.Test, [Drawing.Color]::FromArgb($alpha, 52, 110, 82), $L.test), @($btn.Dir, [Drawing.Color]::FromArgb($alpha, 70, 66, 60), $L.folder), @($btn.Run, [Drawing.Color]::FromArgb($alpha, $accent), 'Claude ▶'))) {
        $p = New-Object Drawing.Drawing2D.GraphicsPath; $bx = $b[0]; $br = 8
        $p.AddArc($bx.X, $bx.Y, 2 * $br, 2 * $br, 180, 90); $p.AddArc($bx.Right - 2 * $br, $bx.Y, 2 * $br, 2 * $br, 270, 90)
        $p.AddArc($bx.Right - 2 * $br, $bx.Bottom - 2 * $br, 2 * $br, 2 * $br, 0, 90); $p.AddArc($bx.X, $bx.Bottom - 2 * $br, 2 * $br, 2 * $br, 90, 90)
        $g.FillPath((New-Object Drawing.SolidBrush $b[1]), $p)
        $g.DrawString($b[2], $fBtn, (New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb($alpha, 255, 255, 255))), [Drawing.RectangleF]$bx, $center)
    }
})
$list.Add_Resize({ $list.Invalidate() })
function Sel { $list.SelectedItem }
# VB InputBox Ctrl+A'yı tanımıyor; bu yüzden kendi küçük giriş penceremiz
function Read-Text([string]$prompt, [string]$title, [string]$text) {
    $d = New-Object Windows.Forms.Form -Property @{ Text = $title; FormBorderStyle = 'FixedDialog'; MinimizeBox = $false; MaximizeBox = $false
        StartPosition = 'CenterParent'; ShowInTaskbar = $false; ClientSize = (New-Object Drawing.Size 380, 128); Font = (New-Object Drawing.Font 'Segoe UI', 9) }
    $tb = New-Object Windows.Forms.TextBox -Property @{ Text = $text; Left = 12; Top = 54; Width = 356 }
    $tb.Add_KeyDown({ param($s, $e) if ($e.Control -and $e.KeyCode -eq 'A') { $s.SelectAll(); $e.SuppressKeyPress = $true } })
    $ok = New-Object Windows.Forms.Button -Property @{ Text = $L.ok; DialogResult = 'OK'; Left = 212; Top = 90; Width = 75 }
    $no = New-Object Windows.Forms.Button -Property @{ Text = $L.cancel; DialogResult = 'Cancel'; Left = 293; Top = 90; Width = 75 }
    $d.Controls.AddRange(@((New-Object Windows.Forms.Label -Property @{ Text = $prompt; Left = 12; Top = 8; Width = 356; Height = 42 }), $tb, $ok, $no))
    $d.AcceptButton = $ok; $d.CancelButton = $no
    if ($d.ShowDialog($f) -eq 'OK') { $tb.Text }
    $d.Dispose()
}

function Pick-Folder($desc, $start) {
    $d = New-Object Windows.Forms.FolderBrowserDialog -Property @{ Description = $desc; SelectedPath = $start }
    if ($d.ShowDialog($f) -eq 'OK') { $d.SelectedPath }
}
function Try-Do([scriptblock]$sb) { try { & $sb } catch { [void][Windows.Forms.MessageBox]::Show($f, $_.Exception.Message, $L.oops, 'OK', 'Warning') }; Refresh-List }

$menu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin = $false; Font = (New-Object Drawing.Font 'Segoe UI', 9.5) }
function Add-Menu($text, [scriptblock]$sb) { $i = $menu.Items.Add($text); $i.Add_Click($sb); $i }
$mOpen = Add-Menu $L.mOpen { $it = Sel; Start-Claude $it.Dir $it.Name '' $it.Acc $it.Tab }
$mCont = Add-Menu $L.mCont { $it = Sel; Start-Claude $it.Dir $it.Name '--continue' $it.Acc $it.Tab }
$mPick = Add-Menu $L.mPick { $it = Sel; Start-Claude $it.Dir $it.Name '--resume' $it.Acc $it.Tab }
$mExp  = Add-Menu $L.mExp { Start-Process explorer.exe (Sel).Dir }
$mCode = if (Get-Command code -ErrorAction SilentlyContinue) { Add-Menu $L.mCode { Start-Process code -ArgumentList "`"$((Sel).Dir)`"" -WindowStyle Hidden } }
$mCopy = Add-Menu $L.mCopy { [Windows.Forms.Clipboard]::SetText((Sel).Dir) }
[void]$menu.Items.Add('-')
$mRen  = Add-Menu $L.mRen { $it = Sel
    $n = Read-Text $L.newName $L.mRen $it.Name
    if ($n -and $n -ne $it.Name) { Try-Do { Remove-Item -LiteralPath $it.Lnk; Set-Shortcut $it.Dir $n $it.Tab } } }
$mLogo = Add-Menu $L.mLogo { $it = Sel
    $d = New-Object Windows.Forms.OpenFileDialog -Property @{ Filter = "$($L.image)|*.png;*.jpg;*.jpeg;*.bmp"; InitialDirectory = $it.Dir }
    if ($d.ShowDialog($f) -eq 'OK') { Try-Do { Copy-Item -LiteralPath $d.FileName (Join-Path $iconDir "$($it.Name)-logo.png") -Force
        Remove-Item -LiteralPath (Join-Path $iconDir "$($it.Name)-nologo") -ErrorAction SilentlyContinue; Set-Shortcut $it.Dir $it.Name $it.Tab } } }
$mLetter = Add-Menu $L.mLetter { $it = Sel
    Try-Do { Remove-Item -LiteralPath (Join-Path $iconDir "$($it.Name)-logo.png") -ErrorAction SilentlyContinue
        $null = New-Item -ItemType File -Force (Join-Path $iconDir "$($it.Name)-nologo"); Set-Shortcut $it.Dir $it.Name $it.Tab } }
$mAlt  = $menu.Items.Add($L.mAlt)   # alt menü: diğer sekmeler, açılırken doldurulur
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
    foreach ($m in $mOpen, $mCont, $mPick, $mExp, $mCode, $mCopy, $mMove, $mLogo, $mAlt) { if ($m) { $m.Enabled = $it.Exists } }
    $mAlt.DropDownItems.Clear()
    foreach ($a in 0..($tabCount - 1)) { if ($a -ne $it.Tab) {
        $m = $mAlt.DropDownItems.Add($tabNames[$a]); $m.Tag = $a; $m.Add_Click({ param($s) $it = Sel; Try-Do { Move-ToTab $it $s.Tag } }) } }
    $mRel.Font = New-Object Drawing.Font $menu.Font, ($(if ($it.Exists) { 'Regular' } else { 'Bold' }))
})
$list.ContextMenuStrip = $menu

$dragStart = $null; $dragItem = $null   # satırı sekmeye sürükleme
$list.Add_MouseDown({ param($s, $e) $i = $list.IndexFromPoint($e.Location); if ($i -ge 0) { $list.SelectedIndex = $i }
    $script:dragStart = $(if ($i -ge 0 -and $e.Button -eq 'Left' -and -not (Hit-Button $e.Location)) { $e.Location }) })
$list.Add_MouseUp({ $script:dragStart = $null })
$list.Add_DoubleClick({ $it = Sel; if ($it -and $it.Exists) { Start-Claude $it.Dir $it.Name $openFlags $it.Acc $it.Tab } })

function Hit-Button($pt) {   # imleç hangi satırın hangi düğmesinde: @(öğe, 'Run'|'Dir'|'Test') ya da $null
    $i = $list.IndexFromPoint($pt); if ($i -lt 0) { return }
    $btn = Get-RowButtons $list.GetItemRectangle($i)
    foreach ($k in 'Run', 'Dir', 'Test') { if ($btn[$k].Contains($pt)) { return , @($list.Items[$i], $k) } }
}
$list.Add_MouseClick({ param($s, $e)
    if ($e.Button -ne 'Left') { return }
    $h = Hit-Button $e.Location; if (-not $h -or -not $h[0].Exists) { return }
    switch ($h[1]) {
        'Run'  { Start-Claude $h[0].Dir $h[0].Name $openFlags $h[0].Acc $h[0].Tab }
        'Dir'  { Start-Process explorer.exe $h[0].Dir }
        'Test' { $f.Cursor = 'WaitCursor'; $t = Get-TestTarget $h[0].Dir; if ($t -and $t -notlike 'http*') { $t = Start-StaticServer $t }; $f.Cursor = 'Default'
                 if ($t) { Start-Process $t } else { [void][Windows.Forms.MessageBox]::Show($f, $L.noTest, $L.test, 'OK', 'Information') } }
    }
})
$list.Add_MouseMove({ param($s, $e)
    $d = [Windows.Forms.SystemInformation]::DragSize
    if ($dragStart -and $e.Button -eq 'Left' -and ([Math]::Abs($e.X - $dragStart.X) -gt $d.Width -or [Math]::Abs($e.Y - $dragStart.Y) -gt $d.Height)) {
        $script:dragStart = $null; $script:dragItem = Sel
        [void]$list.DoDragDrop($dragItem.Lnk, 'Move'); $script:dragItem = $null; return
    }
    $list.Cursor = $(if (Hit-Button $e.Location) { [Windows.Forms.Cursors]::Hand } else { [Windows.Forms.Cursors]::Default }) })
$list.Add_KeyDown({ param($s, $e)
    $it = Sel; if (-not $it) { return }
    if ($e.KeyCode -eq 'Enter' -and $it.Exists) { Start-Claude $it.Dir $it.Name $(if ($e.Shift) { '--continue' } else { $openFlags }) $it.Acc $it.Tab }
    if ($e.KeyCode -eq 'Delete') { $mDel.PerformClick() }
    if ($e.KeyCode -eq 'F2') { $mRen.PerformClick() }
})

$btnAdd.Add_Click({ $p = Pick-Folder $L.pickAdd $projRoot; if ($p) { Try-Do { Set-Shortcut $p '' $curTab } } })
$btnRoot.Add_Click({ $null = New-Item -ItemType Directory -Force $projRoot; Start-Process explorer.exe $projRoot })
$btnNew.Add_Click({
    $n = Read-Text ($L.newAsk -f $projRoot) $L.new ''
    if ($n) { Try-Do { $d = Join-Path $projRoot $n; if (Test-Path -LiteralPath $d) { throw ($L.already -f $d) }
        $null = New-Item -ItemType Directory $d; Set-Shortcut $d '' $curTab; Start-Claude $d $n '' (Get-TabAcc $curTab) $curTab } } })

$list.AllowDrop = $true
foreach ($c in $f, $list, $empty) {
    $c.Add_DragEnter({ param($s, $e) if ($e.Data.GetDataPresent('FileDrop')) { $e.Effect = 'Copy' } })
    $c.Add_DragDrop({ param($s, $e)
        Try-Do { foreach ($p in $e.Data.GetData('FileDrop')) { if (Test-Path -LiteralPath $p -PathType Container) { Set-Shortcut $p '' $curTab } } } })
}

# eski kısayollar: claude terminal başlığını değiştirmesin
foreach ($it in Get-Items) { $k = Get-Link $it.Lnk
    if ($k.Arguments -notmatch 'DISABLE_TERMINAL_TITLE') { $k.Arguments = $k.Arguments -replace "WindowTitle='([^']*)'; ", 'WindowTitle=''$1''; $$env:CLAUDE_CODE_DISABLE_TERMINAL_TITLE=''1''; '; $k.Save() } }
Update-Tabs; Refresh-List
if (-not (Get-Pref IntroSeen)) { Show-Screen $pIntro }
if ($Settings) { Show-Screen $pSet }
$f.ClientSize = '520,620'   # Test düğmesine yer; Anchor'lar her şeyi esnetir
[void]$f.ShowDialog()
