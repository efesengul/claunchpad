# Claunchpad: Claude Code proje paneli. Masaüstündeki "Claude - <ad>.lnk" kısayolları tek kaynak; ayrı ayar dosyası yok.
# panel.ps1        -> pencereyi açar
# . panel.ps1 -NoUI -> sadece fonksiyonları yükler (betik içinden kullanım için)
# panel.ps1 -Install -> masaüstüne panel kısayolunu koyar (install.cmd bunu çağırır)
# panel.ps1 -Settings -> ayarlar ekranıyla açılır (dil değişince yeniden başlatma için)
# panel.ps1 -Tray -> pencere açılmadan tepside başlar (Windows ile başlat)
# panel.ps1 -Patrol -> devriye modu: tüm projelerde gözetimsiz claude çalıştırır, sabah raporu yazar
# panel.ps1 -Guard -> devriyedeki Claude'un PreToolUse kancası: silmeyi ve çalışma klasörü dışına yazmayı engeller
# panel.ps1 -View [-Open <dosya>] [-Proj <proje>] -> oynatıcı: projelerde üretilen görsel/video/PDF'ler tek pencerede
# panel.ps1 -ViewHook -> Claude'un Stop kancası: cevapta adı geçen görsel/video/PDF'leri oynatıcıda açar
# panel.ps1 -IdeasHost -> Fikirler (fikir defteri) sayfasının yerel sunucusu; panelin Fikirler düğmesi başlatır
# panel.ps1 -Sync [-Proj <ad>|*] -> GitHub'da olup bu bilgisayarda olmayan projeleri listeler; -Proj ile klonlayıp panele ekler
# panel.ps1 -PatrolJob <iş dosyası> -> paralel devriyede tek projenin süreci; Start-ParallelPatrol başlatır
param([switch]$NoUI, [switch]$Install, [switch]$Settings, [switch]$Tray, [switch]$Patrol, [switch]$Guard, [switch]$View, [switch]$ViewHost, [switch]$ViewHook, [switch]$IdeasHost, [string]$PatrolJob, [switch]$Sync, [string]$Open, [string]$Proj, [string]$Transcript, [string]$Cwd)

# Claude'un son cevabında (son kullanıcı mesajından beri) geçen ve var olan medya dosyaları, geçiş sırasıyla
$mediaRx = 'png|jpe?g|gif|webp|bmp|svg|avif|mp4|webm|mov|m4v|mkv|ogv|mp3|wav|m4a|ogg|flac|aac|pdf'
function Get-MediaMentions([string]$text, [string]$cwd) {
    $rx = '(?i)`([^`\r\n]+?\.(?:M))`|"([^"\r\n]+?\.(?:M))"|\]\(([^)\r\n]+?\.(?:M))\)|(?<![\w/\\.:~-])((?:[A-Za-z]:)?[\w./\\~-]*\w\.(?:M))(?!\w|\.\w)'.Replace('M', $mediaRx)
    $seen = @{}; $recent = $null
    foreach ($m in [regex]::Matches($text, $rx)) {
        # Git Bash (/c/Users/..) ve WSL (/mnt/c/..) yazımı Windows yoluna
        $s = ($m.Groups[1..4] | Where-Object Success | Select-Object -First 1).Value -replace '^file:/+', '' -replace '^~(?=[\\/])', $HOME -replace '^/(?:mnt/)?([A-Za-z])(?=/)', '$1:'
        $f = $null
        try {
            if ($s -match '^[A-Za-z]:|^\\\\') { $f = [IO.Path]::GetFullPath($s); if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { $f = $null } }
            else {
                # Claude alt klasördeyken çoğu zaman proje köküne göre yazar: cwd ve (klasörlü yolda) en çok 3 üst klasör, ev klasörüne çıkmadan
                $s = $s.TrimStart('/', '\'); $d = $cwd
                for ($k = 0; $k -le $(if ($s -match '[\\/]') { 3 } else { 0 }) -and $d -and $d -ne $HOME; $k++) {
                    $c = [IO.Path]::GetFullPath((Join-Path $d $s)); if (Test-Path -LiteralPath $c -PathType Leaf) { $f = $c; break }; $d = Split-Path $d }
            }
        } catch { continue }
        # yalnız dosya adı ("kapak.png hazır"): projede son $recentMin dakikada değişmiş aynı adlı dosya; eski dosyaların sayıldığı listeler açılmasın
        if (-not $f) { if ($null -eq $recent) { $recent = Get-RecentMedia $cwd }; $f = $recent[(Split-Path $s -Leaf)] }
        if ($f -and -not $seen[$f]) { $seen[$f] = 1; $f }
    }
}
$recentMin = 120
function Get-RecentMedia([string]$cwd) {
    $out = @{}; $root = $cwd
    $d = $cwd; for ($k = 0; $d -and $k -lt 4; $k++) { if (Test-Path -LiteralPath (Join-Path $d '.git')) { $root = $d; break }; $d = Split-Path $d }
    if (-not $root -or $root -eq $HOME -or $root.Length -le 3) { return $out }   # ev klasörü ya da sürücü kökü taranmaz
    $since = (Get-Date).AddMinutes(-$recentMin); $ext = "^\.(?:$mediaRx)$"; $stack = [Collections.Stack]::new(); $stack.Push(@($root, 0)); $n = 0
    while ($stack.Count -and $n++ -lt 3000) { $dir, $dep = $stack.Pop()
        try {
            foreach ($fi in ([IO.DirectoryInfo]$dir).EnumerateFiles()) { if ($fi.LastWriteTime -gt $since -and $fi.Extension -match $ext) {
                $o = $out[$fi.Name]; if (-not $o -or (Get-Item -LiteralPath $o).LastWriteTime -lt $fi.LastWriteTime) { $out[$fi.Name] = $fi.FullName } } }
            if ($dep -lt 6) { foreach ($sd in ([IO.DirectoryInfo]$dir).EnumerateDirectories()) {
                if ($sd.Name -notmatch '^(\.|\$|node_modules$|__pycache__$|venv$|site-packages$)' -and -not ($sd.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $stack.Push(@($sd.FullName, ($dep + 1))) } } }
        } catch {}
    }
    $out
}
function Get-LastReply([string]$tp) {
    # dökümün yalnızca sonu okunur: uzun oturumlarda dosya çok büyür
    $fs = [IO.File]::Open($tp, 'Open', 'Read', 'ReadWrite'); $n = [int][Math]::Min($fs.Length, 2MB); [void]$fs.Seek(-$n, 'End')
    $b = New-Object byte[] $n; [void]$fs.Read($b, 0, $n); $fs.Close()
    $lines = [Text.Encoding]::UTF8.GetString($b) -split "`n"; $out = @()
    for ($i = $lines.Count - 1; $i -ge 0; $i--) { $ln = $lines[$i]
        if ($ln -match '"type":"user"' -and $ln -notmatch '"tool_result"') { break }   # kullanıcının mesajı: tur başı
        if ($ln -match '"type":"assistant"' -and $ln -match '"type":"text"') {
            try { $out = @(@((ConvertFrom-Json $ln).message.content) | Where-Object type -eq 'text' | ForEach-Object text) + $out } catch {} } }
    $out -join "`n"
}
# Stop kancası her cevapta çalışır: medya yoksa WinForms yüklenmeden çıkar. Devriyede (gece, gözetimsiz) pencere açılmaz
if ($ViewHook) {
    if ($env:CLAUNCHPAD_GUARD_ROOT) { exit 0 }
    if (-not $Transcript) {
        # kanca anında son cevap henüz dökümde değil (last_assistant_message de eski olabiliyor): Claude'u bekletmeden
        # ayrı bir süreç turun kapanmasını (stop_hook_summary satırı) bekleyip dökümü okur
        try { [Console]::InputEncoding = [Text.Encoding]::UTF8; $j = [Console]::In.ReadToEnd() | ConvertFrom-Json
            $a = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -ViewHook -Transcript `"$($j.transcript_path)`" -Cwd `"$($j.cwd)`""
            $si = New-Object Diagnostics.ProcessStartInfo 'powershell.exe', $a -Property @{ UseShellExecute = $false; CreateNoWindow = $true }
            [void][Diagnostics.Process]::Start($si) } catch {}
        exit 0
    }
    $hookFiles = @(); $why = ''
    try {
        for ($i = 0; $i -lt 40; $i++) {   # en çok 20 sn
            $tail = (Get-Content -LiteralPath $Transcript -Tail 30 -Encoding UTF8) -join "`n"
            $u = $tail.LastIndexOf('"type":"user"'); if ($tail.LastIndexOf('stop_hook_summary') -gt $u) { break }
            Start-Sleep -Milliseconds 500 }
        $reply = Get-LastReply $Transcript; $why = "bekleme $($i * 0.5) sn, "
        $hookFiles = @(Get-MediaMentions $reply $Cwd)
    } catch { $why += "hata: $_ " }
    # son çalışmanın kısa kaydı (sorun ararken): %TEMP%\claunchpad-viewhook.log
    try { [IO.File]::WriteAllText((Join-Path $env:TEMP 'claunchpad-viewhook.log'), "$(Get-Date -Format s) $why$($reply.Length) karakter -> $($hookFiles -join ' | ')") } catch {}
    if (-not $hookFiles.Count) { exit 0 }
}

# kanca her araç çağrısında çalışır: WinForms yüklenmeden, hızlıca karar verip çıkar. exit 2 = engelle (stderr Claude'a gider)
# shortcut: komut metninde kalıp arar; python/node betiğine gömülü silmeyi yakalamayabilir. Asıl güvence geri yazmanın hiç silmemesi
$guardRx = '(?i)(^|[\s;&|(''"`])(rm|rmdir|rd|del|erase|unlink|shred|mv|move)(\.exe)?(\s|$)|Remove-Item|Move-Item|Clear-Content|Clear-RecycleBin|(?-i:[.:]Delete(File|Directory)?)\s*\(|shutil\.(rmtree|move)|os\.(remove|unlink|rmdir|removedirs|rename|replace)\b|\brimraf\b|fs\.(rm|unlink|rmdir|rename)(Sync)?\b|/(MIR|PURGE|MOV|MOVE)\b|git\s+(clean|rm|reset\s+--hard)\b|Format-Volume|\bformat\s+[a-z]:'
# dışarıya giden / geri alınamayan işler (push, yayın, deploy): istemde de yasak, burada kesin engel
$outRx = '(?i)\bgit\s+(?:-c\s+(?:"[^"]*"|\S+)\s+|--?[\w-]+(?:=\S+)?\s+)*push\b|\b(npm|pnpm|yarn|bun)\s+publish\b|\bgh\s+(pr\s+(create|merge)|release\s+create|repo\s+create)\b|(?<![\w./\\-])vercel(?=\s+(--prod|deploy|--yes|-y)\b|\s*($|[;&|]))|\b(netlify|firebase|wrangler|flyctl|fly|railway|surge|gcloud|heroku)\b[^\r\n|;&]*\b(deploy|publish|--prod)\b|\beas\s+submit\b|\bdocker\s+push\b|\btwine\s+upload\b|\bcargo\s+publish\b'
# bağlantı: kopyadaki bir junction/symlink, Write aracının yazdığı yolu klasör dışına (ör. projeye) taşır
$linkRx = '(?i)\bmklink\b|-ItemType\s+["'']?(Junction|SymbolicLink|HardLink)|\bln\s+-\w*s|\b(os|fs)\.(symlink|link)(Sync)?\b|\bcreateSymbolicLink'
# komutta yolu geçen yer: C:\a\b, C:/a/b, /c/a/b ve ~/ aynı biçime
function ConvertTo-GuardPath([string]$s) { ($s -replace '\\', '/' -replace '(?i)(^|[\s"''=(])/(?:mnt/)?([a-z])/', '$1$2:/' -replace '(^|[\s"''=(])~/', "`$1$($HOME -replace '\\', '/')/").ToLower() }
if ($Guard) {
  # hata olursa (bozuk girdi, beklenmeyen durum) izin verme: exit 2 dışındaki çıkışlar araç çağrısını geçirir
  try {
    [Console]::InputEncoding = [Text.Encoding]::UTF8
    $j = [Console]::In.ReadToEnd() | ConvertFrom-Json; $in = $j.tool_input
    $f = [string]$(if ($in.file_path) { $in.file_path } else { $in.notebook_path })
    $cmd = [string]$in.command
    # orijinal proje (ve ek klasörleri) komut satırından okunmaz da yazılmaz da: okumak için Read/Grep/Glob araçları var
    $deny = @($env:CLAUNCHPAD_GUARD_DENY -split '\|' | Where-Object { $_ } | Where-Object { (ConvertTo-GuardPath $cmd) -match ([regex]::Escape((ConvertTo-GuardPath $_).TrimEnd('/')) + '(/|[\s"''`;|&)]|$)') })
    $why = $(if ($j.tool_name -like 'mcp__*') { "DEVRIYE: bağlayıcılar (MCP) gözetimsiz çalışmada kapalı ($($j.tool_name)). Gerekiyorsa rapora yaz." }
        elseif ($cmd -match $guardRx) { "DEVRIYE: silme/taşıma yasak ($($Matches[0].Trim())). Dosya silme, taşıma ya da yeniden adlandırma yapma; gereksiz dosyaları rapora 'Silinmesi önerilenler' başlığıyla yaz." }
        elseif ($cmd -match $outRx) { "DEVRIYE: dışarıya giden işlem yasak ($($Matches[0].Trim())). Push, yayın ve deploy yapma; hazırla ve raporda belirt." }
        elseif ($cmd -match $linkRx) { "DEVRIYE: bağlantı (junction/symlink) oluşturmak yasak ($($Matches[0].Trim()))." }
        elseif ($deny) { "DEVRIYE: orijinal projeye ($($deny[0])) komutla erişmek yasak. Yalnızca kopyada çalış; orijinali okuman gerekirse Read/Grep/Glob araçlarını kullan." }
        elseif ($f) {
            $p = [IO.Path]::GetFullPath($(if ([IO.Path]::IsPathRooted($f)) { $f } else { Join-Path $j.cwd $f }))
            # kök başlangıçta sabitlenir: Claude başka klasöre cd edince (ör. projeye) j.cwd kayar ve orası yazılabilir olurdu
            $home0 = $(if ($env:CLAUNCHPAD_GUARD_ROOT) { $env:CLAUNCHPAD_GUARD_ROOT } else { [string]$j.cwd })
            $under = { param($x) $x -and "$p\".StartsWith("$($x.TrimEnd('\'))\", 'OrdinalIgnoreCase') }
            $ok = @($home0, $env:TEMP) | Where-Object { & $under $_ }
            # yasak klasör (orijinal proje) her durumda yazılamaz, TEMP altında olsa bile
            if ($env:CLAUNCHPAD_GUARD_DENY -split '\|' | Where-Object { & $under $_ }) { $ok = $null }
            if (-not $ok) { "DEVRIYE: çalışma klasörü dışına yazma yasak ($p). Yalnızca $home0 içinde çalış." } })
  } catch { $why = "DEVRIYE: güvenlik kancası bu çağrıyı denetleyemedi, engellendi ($($_.Exception.Message))." }
    if ($why) { [Console]::Error.WriteLine($why); exit 2 }
    exit 0
}

Add-Type -AssemblyName System.Windows.Forms, System.Drawing, Microsoft.VisualBasic
if (-not ('N' -as [type])) {
    Add-Type @'
using System; using System.Runtime.InteropServices;
public static class N {
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern uint PrivateExtractIcons(string f, int i, int cx, int cy, IntPtr[] h, uint[] id, uint n, uint fl);
  [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
  [DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);
  [DllImport("shell32.dll", CharSet=CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n); [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow(); [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  public static void CloseAll(string t) { IntPtr h = IntPtr.Zero; for (int i = 0; i < 20; i++) { h = FindWindowEx(IntPtr.Zero, h, null, t); if (h == IntPtr.Zero) break; PostMessage(h, 0x10, IntPtr.Zero, IntPtr.Zero); } }
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string t);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h); [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r); public struct RECT { public int l, t, r, b; }
  // Chrome aynı başlıkla görünmez 0x0 pencere de tutuyor; FindWindow onu bulabiliyor: görünür ve boyutlu olanı al
  public static IntPtr FindViewer(string t) { IntPtr h = IntPtr.Zero; for (int i = 0; i < 50; i++) { h = FindWindowEx(IntPtr.Zero, h, null, t); if (h == IntPtr.Zero) break; RECT r; GetWindowRect(h, out r); if (IsWindowVisible(h) && (IsIconic(h) || r.r - r.l > 50)) return h; } return IntPtr.Zero; }
  [DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool on); [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId(); [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr h); [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);
  // arka plandaki süreç odak alamaz (Windows odak kilidi, kullanıcı başka pencerede yazarken): en azından görünür olsun diye bir an "her zaman üstte" yapılır
  public static void Front(IntPtr h) { if (IsIconic(h)) ShowWindow(h, 9); SetWindowPos(h, (IntPtr)(-1), 0, 0, 0, 0, 0x13); SetWindowPos(h, (IntPtr)(-2), 0, 0, 0, 0, 0x13); uint me = GetCurrentThreadId(), fg = GetWindowThreadProcessId(GetForegroundWindow(), IntPtr.Zero);
    if (fg != me) AttachThreadInput(me, fg, true); BringWindowToTop(h); SetForegroundWindow(h); if (fg != me) AttachThreadInput(me, fg, false); }}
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
    hint = 'Sürükle: sırala   ·   F2: yeniden adlandır   ·   Sağ tık: seçenekler'; add = 'Klasör ekle'; root = 'Projeler klasörü'; new = 'Yeni proje'
    missing = 'Bulunamadı · sağ tık > Yeniden bağla'; folder = 'Klasör'; oops = 'Olmadı'
    mOpen = 'Claude''u aç'; mCont = 'Son konuşmaya devam et'; mPick = 'Eski konuşmalardan seç'; mExp = 'Klasörü aç'; mCode = 'VS Code''da aç'
    mCopy = 'Yolu kopyala'; mRen = 'Yeniden adlandır'; newName = 'Yeni ad:'; mLogo = 'Logo seç'; image = 'Görsel'; mLetter = 'Baş harfe dön'
    mMove = 'Taşı…'; moveTo = '''{0}'' nereye taşınsın? (içine taşınır)'; mRel = 'Yeniden bağla…'; relTo = '''{0}'' klasörünün yeni yeri'
    mDel = 'Kısayolu sil'; delAsk = '''{0}'' kısayolu silinsin mi? (klasöre dokunulmaz)'; del = 'Sil'; pickAdd = 'Claude ile açılacak klasör'
    newAsk = '{0} altında oluşturulacak klasörün adı:'; settings = 'Ayarlar'; language = 'Dil'
    openMode = 'Çift tık ve Enter'; newConv = 'Yeni konuşma başlat'; contConv = 'Son konuşmaya devam et'
    projDesc = 'Yeni projeler burada oluşur, klasör seçici buradan başlar.'; change = 'Değiştir…'; showIntro = 'Karşılama ekranını göster'
    introDesc = "İstediğin projeyi tek tıkla Claude Code'da aç.`nTerminalde cd ile klasör aramak yok."
    introF1 = 'Proje klasöründe hazır Claude terminali'; introF2 = 'Son konuşmana kaldığın yerden devam'; introF3 = 'Ctrl+Alt+Space ile her yerden aç'
    start = 'Başlayalım  →'; emptyTitle = 'Henüz proje yok'; emptyDesc = "Claude ile açmak istediğin klasörü ekle`nya da bu pencereye sürükle."
    addFirst = '+  İlk projeni ekle'; createNew = 'Sıfırdan yeni proje'; ok = 'Tamam'; cancel = 'İptal'
    test = 'Test'; noTest = 'Çalışan localhost sunucusu ya da .html dosyası bulunamadı. Önce sunucuyu başlat (ör. npm run dev).'
    mAlt = 'Sekmeye taşı'; accName = 'Sekme adı:'; acc = 'Sekme {0}'; tabTip = 'Sağ tık: ad ve Claude hesabı  ·  Projeyi buraya sürükle: taşı'
    newTab = 'Yeni sekme (varsayılan Claude hesabıyla; sağ tıkla değiştirilebilir)'; tabAcc = 'Claude hesabı'; allAccTip = 'Tüm sekmelerin Claude hesabı (hepsine uygulanır)'
    accMain = 'Varsayılan hesap  (~\.claude)'; accSep = 'Ayrı hesap  (~\.claude-{0})'; accNew = 'Yeni ayrı hesap (ilk açılışta giriş ister)'; more = 'Diğer seçenekler'
    tabsCap = 'SEKMELER'; newTabS = 'Yeni sekme'; search = 'Proje ara…   (Ctrl+K)'; openAll = 'Tümünü aç'; openAllAsk = '{0} proje birden açılsın mı?'
    sortNames = 'Elle|Son açılan|Ad'; ago = 'şimdi|{0} dk|{0} sa|{0} g|{0} hf'; results = 'Arama sonuçları'
    noRes = 'Eşleşen proje yok'; noResDesc = 'Tüm sekmelerde arandı.  Esc ile temizle.'
    mPin = 'Sabitle'; mUnpin = 'Sabitlemeyi kaldır'; mLaunch = 'Başlatma ayarları…'; mColor = 'Renk'; colTab = 'Sekmenin rengi'; accTab = 'Sekmenin hesabı'; colCustom = 'Özel renk…'
    colNames = 'Turuncu|Mor|Mavi|Yeşil|Altın|Pembe|Turkuaz|Kırmızı|Fıstık|Gri'; tDel = 'Sekmeyi sil (boşsa)'; tOpen = 'Sekmedekilerin hepsini aç'
    launchTitle = 'Başlatma ayarları: {0}'; lMode = 'Çift tık ve Enter ile'; lDefault = 'Genel ayar'; lNew = 'Yeni'; lCont = 'Devam'; lPick = 'Seç'
    lArgs = 'Ek claude argümanları  (ör. --model opus)'; lEnv = 'Ortam değişkenleri  (satır başına AD=değer)'; lNote = 'Masaüstü kısayolu da bu ayarlarla açılır.'
    secLook = 'GÖRÜNÜM'; secBeh = 'DAVRANIŞ'; secGen = 'GENEL'; secKeys = 'KLAVYE'; secPat = 'DEVRİYE'; pParLbl = 'Aynı anda proje'; pUntilLbl = 'Yeni projeye son saat'
    pParNote = "Deneysel. 1 = sırayla. Fazlası limiti daha hızlı tüketir, 2 ile başla.`nSon saat yalnız birden çok proje birlikte çalışırken geçerlidir."
    theme = 'Tema'; thDark = 'Koyu'; thGraphite = 'Grafit'; thLight = 'Açık'; accentLbl = 'Vurgu rengi'; density = 'Yoğunluk'; dComfy = 'Rahat'; dCompact = 'Sıkı'; showAcc = 'Claude hesabını göster'; showBranch = 'Git dalını göster'
    fontSize = 'Yazı boyutu'; fsS = 'Küçük'; fsM = 'Normal'; fsL = 'Büyük'; sortLbl = 'Sıralama'
    trayLbl = 'Kapatınca tepside çalış'; startup = 'Windows ile başlat'; hotkey = 'Ctrl+Alt+Space ile aç'; on = 'Açık'; off = 'Kapalı'; show = 'Göster'
    keys = "Ctrl+K|Proje ara (tüm sekmelerde)`nEnter  ·  Shift+Enter|Aç  ·  son konuşmaya devam et`nCtrl+Shift+Enter|Listedekilerin hepsini aç`nF2|Yeniden adlandır`nCtrl+P|Sabitle`nAlt+↑ / Alt+↓|Sırayı değiştir`nCtrl+Tab  ·  Ctrl+1…9|Sekme değiştir`nCtrl+T  ·  Ctrl+N  ·  Ctrl+O|Yeni sekme  ·  yeni proje  ·  klasör ekle`nCtrl+Alt+Space|Paneli her yerden aç"
    prio = 'Devriye önceliği (devriye yüksekten başlar)'; prioNames = 'Odaklan|Yüksek|Orta|Düşük|Çalıştırma'; patrol = 'Devriye modu'; patrolOff = 'Devriye: kapalı'; patrolOn = 'Devriye açık · {0}'; patrolStopping = 'Durduruluyor…'; patrolDesc = 'Gece tüm projeleri sırayla gözetimsiz çalıştırır, sabah rapor verir. Tıkla: aç / kapat · Sağ tık: son rapor'
    patrolStopAsk = "Devriye durdurulsun mu?`n`nŞu an çalışan Claude kapatılır, o proje değiştirilmeden kalır. Sabah raporu yine yazılır."
    cleanList = "# İş bitince silinecekler (Claunchpad)`n`nBu oturumda oluşturduğun ya da çalıştırdığın araçların bıraktığı geçici dosyaları iş bitince sil. Projenin dosyalarına, kullanıcının çıktılarına ve önbelleklere (node_modules, npm/pip önbelleği, Playwright tarayıcıları) dokunma. Silmeden önce yolun aşağıdakilerden birine uyduğunu ve hâlâ çalışan bir işin kullanmadığını kontrol et; emin değilsen kullanıcıya sor.`n`n- %TEMP%\remotion-webpack-bundle-* : Remotion bundle() her çalıştırmada public/ klasörünün kopyasını bırakır (her biri ~1 GB; 06.12.2026'da 89 tane, 69 GB birikti). Render betiğine, iş bitince fs.rmSync(serveUrl, { recursive: true, force: true }) ekle.`n- %TEMP%\wsl-crashes\*.dmp : WSL çökme dökümleri (her biri GB'larca).`n- %TEMP%\playwright*, %TEMP%\puppeteer_dev_* : test tarayıcısı profilleri.`n- Kendi açtığın geçici render, kare ve ses klasörleri ile *.tmp dosyaları.`n- Arka planda bıraktığın geliştirme sunucularını, tarayıcıları ve izleme süreçlerini kapat.`n`nYeni bir sızıntı fark edersen bu listeye ekle: {0}`n"
    pStopped = 'Devriye durduruldu'; pAllSpent = 'Tüm hesapların limiti doldu; kalan projeler atlandı'; pAccSw = 'Devriye {1} hesabıyla çalıştı (projenin hesabı {0})'; pIssues = 'Hatalar ve eksikler'
    p_f = 'ÖNCELİK: ODAK. Bu gecenin asıl projesi bu: en uzun süre sende. Planı ayrıntılandır ve uygula, build ve testleri geçir, hazır ve yarım kalmış işlerin hepsini sonuna kadar götür; bitince kalan iyileştirmelere geç. Proje yalnızca bir plan/md dosyasından ibaretse ona göre projeyi ayağa kaldır (iskelet + ilk çalışan sürüm).'
    p_h = 'ÖNCELİK: YÜKSEK. Zamanın bol: planı ayrıntılandır ve uygula; build, test ve hazır işleri sonuna kadar götür. Proje yalnızca bir plan/md dosyasından ibaretse ona göre projeyi ayağa kaldır (iskelet + ilk çalışan sürüm).'
    p_m = 'ÖNCELİK: ORTA. Hazır işleri ve gerekli iyileştirmeleri yap. Proje yalnızca bir plan/md dosyasından ibaretse ona göre projeyi ayağa kaldır (iskelet + ilk çalışan sürüm).'
    p_l = 'ÖNCELİK: DÜŞÜK. Yalnızca durumu çıkar, test/build çalıştırıp kontrol et ve planı güncelle; büyük değişiklik, yeniden düzenleme ya da yeni özellik yapma.'
    pEmpty = 'Boş proje, dokunulmadı'; pNoSpace = 'Yedek için diskte yer yok (proje {0} GB, boş {1} GB); dokunulmadı';pWait = 'Tüm hesapların limiti doldu; {0} saatine kadar bekleniyor, sonra devam edilecek'
    pRules = "Kopyada node_modules, .venv gibi kurulum klasörleri ve junction (bağlantı) klasörleri bilerek yok: gerekirse lock dosyasından kur (npm ci vb.), junction'ların içeriğini orijinal projeden yalnızca Read/Grep/Glob araçlarıyla oku (komut satırından orijinal projeye erişim engelli); bunları sorun olarak yazma. Claude belleğine (memory) yazma; belleğe eklenmesi gerekenleri raporda 'Belleğe önerilenler' başlığı altında yaz. Proje git deposu değilse git init yapma; raporda git'e alınmasını öner. Windows'ta Python ile dosya yazarken ikili mod ya da newline='' kullan, satır sonlarını (LF/CRLF) koru. Ters eğik çizgi içeren betikleri heredoc yerine Write aracıyla yaz. Uzun süren sunucu/testleri en uzun zaman aşımıyla başlat."
    pExtra = "Projenin klasör dışındaki parçaları da bu klasörün {0} alt klasörüne kopyalandı ({1}). Onlarda da çalışabilirsin; kontrol onaylarsa asıllarına işlenir."
    lExtra = 'Devriye ek klasörleri  (proje dışındaki parçalar, satır başına bir yol)'
    pSelf = 'BU CLAUNCHPAD''İN KENDİSİ. Devriyelerde biriken hata ve eksik listesini oku ({0}) ve Claunchpad V3 için hem devriye modunu hem paneli geliştir; CLAUDE.md kurallarına uy.'
    patrolAsk = "Devriye başlasın mı?`n`nHer proje için önce birebir yedek alınır, Claude yeni bir çalışma kopyasında soru sormadan çalışır (izin istemeden). İkinci bir kontrol onaylarsa değişiklikler projeye işlenir; onaylamazsa proje hiç değişmez.`n`nKlasör: {0}`nProjelerinde hiçbir dosya silinmez ya da taşınmaz; devriye yalnızca yeni ve değişen dosyaları yazar. Push, yayın, deploy ve proje klasörüne komutla erişim engellidir. Bilgisayar bitene kadar uyumaz, bitince uyku moduna geçer."
    pDone = 'Projeye işlendi (eski hali: {0})'; pHeld = 'İşlenmedi, inceleme bekliyor: {0}'; pFail = 'Hata: {0}'; pBrief = 'Sabah briefing'; pNotApplied = 'projeye işlenmedi, proje değişmedi; çalışma kopyası: {0}'; pLast = 'Son sabah briefing''ini aç'; pFolder = 'Devriye klasörünü aç'
    pPrev = 'Bu projenin önceki devriyeleri (yeniden eskiye; durum ve rapor yolu): {0}. Önceki devriye işlenmediyse ya da hata ile bittiyse onun yaptıkları projede yoktur: gerekirse o klasörün calisma kopyasından okuyup buraya al.'; pNoPrev = 'Bu proje için önceki devriye raporu yok; bağlamı proje dosyalarından ve önceki konuşmalardan çıkar.'
    pApply = 'Kontrol onaylarsa bu klasör projeye kendiliğinden işlenir (DEVRIYE-RAPOR.md ve DEVRIYE-SORUNLAR.md hariç); "orijinale kopyalanacaklar" listesi gerekmez. Yalnızca yeni ve değişen dosyalar işlenir; silme ve taşıma projeye hiç yansımaz. Geçici dosyalar için TEMP kullan; TEMP bu devriyenin klasörüne yönlendirildi.'
    pPrompt = "DEVRİYE MODU. Kullanıcı uyuyor: hiçbir soru sorma, onay bekleme, proaktif çalış. Bu klasör projenin devriye için alınmış kopyası; yalnızca bu klasörün içinde çalış, orijinal projeye ({0}) ve klasör dışındaki hiçbir şeye yazma. Sırayla: 1) En son nerede kalındığını, kullanıcının ne istediğini ve planda neler olduğunu çıkar (önceki konuşmalar, git log, README, CLAUDE.md, TODO/plan notları). 2) Dosya silme, taşıma ya da yeniden adlandırma yapma (engellidir, projeye hiçbir silme yansımaz); gereksiz bulduğun dosyaları ve klasör düzeni önerini raporda 'Silinmesi önerilenler' başlığı altında yaz, kararı kullanıcı verir. 3) Hazır bekleyen işleri yap: metni/içeriği hazır video, uygulanmayı bekleyen geri bildirim, gereken güncelleme ve build. Dışarıya giden ya da geri alınamayan işleri (push, deploy, mağazaya yükleme, e-posta, ödeme, paylaşım) YAPMA; hazırla ve raporda belirt. 4) Projeyi iyileştir: hataları düzelt, eksikleri tamamla, kaliteyi artır (davranışı bozmadan). 5) Gelecek adımları planla. Önceki devriyelerin raporları {1} altındaki tarihli klasörlerde ({2}\DEVRIYE-RAPOR.md; işlenmemişse {2}\calisma\DEVRIYE-RAPOR.md); yalnızca oku. Sonunda bu klasöre DEVRIYE-RAPOR.md yaz (Türkçe): bitenler, geliştirilenler, kullanıcının kararını bekleyenler, gelecek adımlar. Çalışırken karşılaştığın genel hataları ve eksikleri (kırık build, eksik araç/erişim, belirsiz istek, devriyenin kendisindeki aksaklıklar) DEVRIYE-SORUNLAR.md dosyasına madde madde yaz."
    pVerify = "DEVRİYE KONTROLÜ. Bu klasör, {0} projesinin devriye sırasında değiştirilmiş kopyası; değişmemiş hali {1} klasöründe. İkisini karşılaştır (dosya listesi, git diff, önemli dosyalar). Veri kaybı, silinmiş ya da bozulmuş önemli dosya, çalışmayan kod/build, açığa çıkmış sır gibi bir sorun var mı bak; küçük sorunları bu klasörde düzelt. Soru sorma; bu klasör dışında hiçbir şeye yazma. Sonunda DEVRIYE-RAPOR.md dosyasının en altına kısa kontrol notunu ve tek başına şu satırlardan birini ekle: VERDICT: OK  ya da  VERDICT: REJECT - <neden>"
    syNoGh = 'GitHub CLI (gh) bulunamadı. Kur: https://cli.github.com'; syLogin = 'GitHub depoları okunamadı. Oturum aç: gh auth login'; syFail = 'Klonlanamadı: {0}'; syNone = 'GitHub''daki bütün projelerin bu bilgisayarda var.'
    syHow = '{0} proje bu bilgisayarda yok. Almak için: panel.ps1 -Sync -Proj <ad>  (hepsi: -Proj *)'; syWhich = 'Listede yok: {0}'; syDone = 'Panele eklendi: {0}'
    noClaudeAsk = 'Kurduktan sonra paneli kapatıp yeniden aç. Yine de terminal açılsın mı?'
    pResume = 'Oturum kesilmişti (kullanım limiti ya da geçici hata), şimdi yeniden açıldı. Kaldığın yerden sürdür, bitenleri baştan yapma. Görev aynen geçerli:'
    pWrap = 'Süre doldu. Yeni iş açma. Yarım kalan değişikliği en fazla 10 dakikada çalışır hale getir ya da geri al, sonra DEVRIYE-RAPOR.md dosyasını yaz: bitenler, yarım kalanlar, denenmeyenler, sonraki adımlar.'
    pGitCut = 'Git bağlantısı ({0}) proje klasörünün dışındaki bir depoyu gösteriyor. Asıl depoya yazılmasın diye kopyada kesildi; o klasörde git bu devriyede çalışmadı.'
    pClash = 'Devriye sürerken sen de aynı dosyaları ya da git geçmişini değiştirdin ({0}); üzerine yazılmadı. Devriyenin sonucu: {1}'
    pPar = 'Aynı anda başka projeler de bu bilgisayarda çalışıyor: sunucular için yalnızca {0}-{1} portlarını kullan, yalnızca kendi başlattığın süreçleri PID ile kapat, ağır testleri en çok 2 işçiyle koş.'
    pStates = 'Sırada|Çalışıyor|Projeye işlendi|İncelemeni bekliyor|Hata, proje değişmedi|Boş proje|Atlandı|Yarım yazıldı, kontrol et'; pPart = 'Projeye yazma yarıda kaldı ({0}); proje eski ve yeni dosyaları karışık içeriyor olabilir. Eski hali: {1} · yeni hali: {2}'; pOldV = 'kontrolden önce yazılmış'; pOrphan = 'Devriyenin ana süreci kapandı'; pCols = 'Proje|Durum|Şu an / sonuç'; pUpd = 'Güncelleme: {0}'; pNoRep = 'Rapor yazılmadı.'
    pDied = 'Projenin devriye süreci beklenmedik biçimde kapandı'; pLate = 'Bitiş saati ({0}) geldi'; pAccFull = '{0} hesabının limiti doldu'
    patrolPlan = 'Sırada {0} proje var, aynı anda en çok {1} proje çalışır. Hesaplar: {2}. Öncelik seçmediğin projeler de dahildir; istemediklerini "Çalıştırma" yap. Devriye, Claude planının kullanım limitinden harcar.'
    trayShow = 'Claunchpad''i göster'; quit = 'Çıkış'; logoTip = 'Logo değiştir (tıkla ya da görsel sürükle)'; dirty = 'kaydedilmemiş değişiklik var'
    viewer = 'Oynatıcı'; viewTitle = 'Claunchpad Oynatıcı'; mView = 'Oynatıcıda aç'; viewTip = 'Projelerde üretilen görsel, video ve PDF''ler tek yerde, en yenisi üstte'
    ideas = 'Fikirler'; ideasTip = 'Instagram ve X yer imlerinden çıkan fikir notları'; ideasTitle = 'Fikir Defteri'; ideasPrompt = 'Bookmarkları topla ve işle'
    i_search = 'Ara: başlık, özet, not, yazar, etiket   (/)'; i_sorts = 'Son kaydedilen üstte|Yayın: yeniden eskiye|Yayın: eskiden yeniye|Karara göre'
    i_count = '{0} / {1} fikir'; i_wait = '{0} kayıt işlenmeyi bekliyor'; i_collect = 'Topla ve işle'; i_folder = 'Klasör'; i_clear = 'Filtreleri temizle'
    i_gStatus = 'Durum'; i_gPl = 'Platform'; i_gVerdict = 'Karar'; i_gTopic = 'Konu'; i_gKind = 'Tür'; i_gProj = 'Proje'; i_gTags = 'Etiketler (hepsi)'
    i_sNames = 'Yeni|Gönderildi|Yapıldı|Vazgeçildi'; i_vNames = 'Uygula|Dene|İzle|Atla'
    i_saved = 'Kaydettin'; i_savedHow = '{0}. sırada · {1} toplandı'; i_after = '{0} sonrası'; i_posted = 'Yayınlandı'; i_noted = 'Not yazıldı'; i_old = 'eski'
    i_savedTip = 'Instagram ve X kaydetme tarihini vermiyor. Sıra kesin; tarih tahmin: listede altında kalan (daha önce kaydettiğin) gönderilerin en yenisinin tarihi.'
    i_post = 'Gönderiyi aç'; i_reveal = 'Klasörde göster'; i_send = 'Gönder'; i_other = 'Başka proje…'; i_sent = 'Gönderildi: {0}'; i_fit = 'Uygun projeler'
    i_target = 'Gönderildi'; i_none = 'Bu filtrelerle fikir yok'; i_empty = 'Henüz not yok. “Topla ve işle” ile başla.'; i_lost = 'Bağlantı koptu: Fikirler''i panelden yeniden aç.'
    i_err = 'Hata: {0}'; i_keys = '↑↓ gez · / ara · Enter gönderiyi aç · Esc temizle'
    v_all = 'Tümü'; v_img = 'Görsel'; v_vid = 'Video'; v_aud = 'Ses'; v_allProj = 'Tüm projeler'; v_reveal = 'Klasörde göster'; v_pick = 'Soldan bir dosya seç'; v_play = 'Oynat'
    v_empty = 'Henüz bir şey yok. Claude projelerinde görsel, video ya da PDF ürettiğinde burada kendiliğinden belirir.'; v_lost = 'Oynatıcı kapandı. Panelden Oynatıcı düğmesiyle yeniden aç.'
    v_desk = 'Masaüstü'; v_dl = 'İndirilenler'; v_sent = 'Gönderilen'; v_newB = 'YENİ'; v_zin = 'Yakınlaştır'; v_zout = 'Uzaklaştır'; v_fit = 'Sığdır'; v_open = 'Uygulamada aç'; v_search = 'Dosya adı ara'; v_noMatch = 'Bu süzgece uyan dosya yok.' }
  en = @{ projDir = 'projects'; noDir = 'Folder not found: {0}'; exists = 'A folder with the same name already exists: {0}'; already = 'Already exists: {0}'
    installed = 'Added "Claunchpad" to the desktop.'; noClaude = 'Warning: claude not found. Install Claude Code first: https://claude.com/claude-code'
    hint = 'Drag: reorder   ·   F2: rename   ·   Right-click: options'; add = 'Add folder'; root = 'Projects folder'; new = 'New project'
    missing = 'Not found · right-click > Relink'; folder = 'Folder'; oops = 'Oops'
    mOpen = 'Open Claude'; mCont = 'Continue last conversation'; mPick = 'Pick an older conversation'; mExp = 'Open folder'; mCode = 'Open in VS Code'
    mCopy = 'Copy path'; mRen = 'Rename'; newName = 'New name:'; mLogo = 'Choose logo'; image = 'Image'; mLetter = 'Back to initial'
    mMove = 'Move…'; moveTo = 'Where should ''{0}'' go? (moved inside)'; mRel = 'Relink…'; relTo = 'New location of ''{0}'''
    mDel = 'Delete shortcut'; delAsk = 'Delete the ''{0}'' shortcut? (the folder is not touched)'; del = 'Delete'; pickAdd = 'Folder to open with Claude'
    newAsk = 'Name of the new folder under {0}:'; settings = 'Settings'; language = 'Language'
    openMode = 'Double-click and Enter'; newConv = 'Start a new conversation'; contConv = 'Continue last conversation'
    projDesc = 'New projects are created here; folder pickers start here.'; change = 'Change…'; showIntro = 'Show welcome screen'
    introDesc = "Open any project in Claude Code with one click.`nNo more cd-ing around in the terminal."
    introF1 = 'A Claude terminal ready in your project folder'; introF2 = 'Pick up your last conversation'; introF3 = 'Open it from anywhere with Ctrl+Alt+Space'
    start = 'Get started  →'; emptyTitle = 'No projects yet'; emptyDesc = "Add a folder you want to open with Claude,`nor drag one onto this window."
    addFirst = '+  Add your first project'; createNew = 'Start a new project'; ok = 'OK'; cancel = 'Cancel'
    test = 'Test'; noTest = 'No running localhost server or .html file found. Start the server first (e.g. npm run dev).'
    mAlt = 'Move to tab'; accName = 'Tab name:'; acc = 'Tab {0}'; tabTip = 'Right-click: name and Claude account  ·  Drop a project here: move'
    newTab = 'New tab (uses the default Claude account; right-click to change)'; tabAcc = 'Claude account'; allAccTip = 'Claude account for every tab (applies to all)'
    accMain = 'Default account  (~\.claude)'; accSep = 'Separate account  (~\.claude-{0})'; accNew = 'New separate account (asks you to log in on first use)'; more = 'More options'
    tabsCap = 'TABS'; newTabS = 'New tab'; search = 'Search projects…   (Ctrl+K)'; openAll = 'Open all'; openAllAsk = 'Open {0} projects at once?'
    sortNames = 'Manual|Recent|Name'; ago = 'now|{0}m|{0}h|{0}d|{0}w'; results = 'Search results'
    noRes = 'No matching projects'; noResDesc = 'Searched all tabs.  Press Esc to clear.'
    mPin = 'Pin to top'; mUnpin = 'Unpin'; mLaunch = 'Launch settings…'; mColor = 'Color'; colTab = 'Use the tab color'; accTab = 'Use the tab''s account'; colCustom = 'Custom color…'
    colNames = 'Orange|Purple|Blue|Green|Gold|Pink|Teal|Red|Lime|Slate'; tDel = 'Delete tab (if empty)'; tOpen = 'Open every project in this tab'
    launchTitle = 'Launch settings: {0}'; lMode = 'Double-click and Enter'; lDefault = 'Global'; lNew = 'New'; lCont = 'Continue'; lPick = 'Pick'
    lArgs = 'Extra claude arguments  (e.g. --model opus)'; lEnv = 'Environment variables  (NAME=value per line)'; lNote = 'The desktop shortcut uses these settings too.'
    secLook = 'APPEARANCE'; secBeh = 'BEHAVIOR'; secGen = 'GENERAL'; secKeys = 'KEYBOARD'; secPat = 'PATROL'; pParLbl = 'Projects at a time'; pUntilLbl = 'Start no more after'
    pParNote = "Experimental. 1 = one by one. More uses your limit faster, start with 2.`nThe time only applies when several projects run together."
    theme = 'Theme'; thDark = 'Dark'; thGraphite = 'Graphite'; thLight = 'Light'; accentLbl = 'Accent color'; density = 'Density'; dComfy = 'Comfortable'; dCompact = 'Compact'; showAcc = 'Show Claude account'; showBranch = 'Show git branch'
    fontSize = 'Text size'; fsS = 'Small'; fsM = 'Normal'; fsL = 'Large'; sortLbl = 'Sort'
    trayLbl = 'Keep running in the tray'; startup = 'Start with Windows'; hotkey = 'Open with Ctrl+Alt+Space'; on = 'On'; off = 'Off'; show = 'Show'
    keys = "Ctrl+K|Search projects (all tabs)`nEnter  ·  Shift+Enter|Open  ·  continue last conversation`nCtrl+Shift+Enter|Open everything in the list`nF2|Rename`nCtrl+P|Pin`nAlt+↑ / Alt+↓|Reorder`nCtrl+Tab  ·  Ctrl+1…9|Switch tab`nCtrl+T  ·  Ctrl+N  ·  Ctrl+O|New tab  ·  new project  ·  add folder`nCtrl+Alt+Space|Open the panel from anywhere"
    prio = 'Patrol priority (the patrol starts with high)'; prioNames = 'Focus|High|Medium|Low|Skip'; patrol = 'Patrol mode'; patrolOff = 'Patrol: off'; patrolOn = 'Patrol on · {0}'; patrolStopping = 'Stopping…'; patrolDesc = 'Runs every project unattended overnight and leaves a morning briefing. Click: on / off · Right-click: last report'
    patrolStopAsk = "Stop the patrol?`n`nThe running Claude is closed and that project stays unchanged. The morning briefing is still written."
    cleanList = "# Delete when the work is done (Claunchpad)`n`nWhen the work is done, delete the temporary files this session or the tools you ran left behind. Do not touch the project's files, the user's outputs or caches (node_modules, npm/pip caches, Playwright browsers). Before deleting, check that the path matches one below and that no running job still uses it; if unsure, ask the user.`n`n- %TEMP%\remotion-webpack-bundle-* : Remotion bundle() leaves a copy of public/ on every run (~1 GB each; 89 of them, 69 GB, piled up on 2026-12-06). Add fs.rmSync(serveUrl, { recursive: true, force: true }) to the render script once it is done.`n- %TEMP%\wsl-crashes\*.dmp : WSL crash dumps (GBs each).`n- %TEMP%\playwright*, %TEMP%\puppeteer_dev_* : test browser profiles.`n- Temporary render, frame and audio folders you made, and *.tmp files.`n- Close dev servers, browsers and watchers you left running in the background.`n`nIf you notice a new leak, add it to this list: {0}`n"
    pStopped = 'Patrol stopped'; pAllSpent = 'Every account hit its limit; remaining projects were skipped'; pAccSw = 'Patrol ran on {1} (the project''s account is {0})'; pIssues = 'Errors and gaps'
    p_f = 'PRIORITY: FOCUS. This is tonight''s main project and gets the most time. Detail the plan and execute it, get builds and tests passing, finish all ready and half-done work; then move on to remaining improvements. If the project is only a plan/md file, stand the project up from it (skeleton + first working version).'
    p_h = 'PRIORITY: HIGH. You have plenty of time: detail the plan and execute it; take builds, tests and ready work all the way. If the project is only a plan/md file, stand the project up from it (skeleton + first working version).'
    p_m = 'PRIORITY: MEDIUM. Do the ready work and needed improvements. If the project is only a plan/md file, stand the project up from it (skeleton + first working version).'
    p_l = 'PRIORITY: LOW. Only work out the status, run tests/build to check, and update the plan; no big changes, restructuring or new features.'
    pEmpty = 'Empty project, left untouched'; pNoSpace = 'Not enough disk space for the backup (project {0} GB, free {1} GB); left untouched';pWait = 'Every account hit its limit; waiting until {0}, then continuing'
    pRules = "Install folders such as node_modules and .venv and junction folders are deliberately missing from the copy: install from the lock file if needed (npm ci etc.) and read junction contents from the original project only with the Read/Grep/Glob tools (shell commands cannot touch the original project); do not report these as problems. Do not write to Claude's memory; put anything that belongs there in the report under 'Suggested for memory'. If the project is not a git repository, do not run git init; suggest it in the report. When writing files from Python on Windows use binary mode or newline='' and keep the line endings (LF/CRLF). Write scripts containing backslashes with the Write tool, not a heredoc. Start long-running servers/tests with the longest timeout."
    pExtra = "The project's parts outside its folder were copied into the {0} subfolder of this folder ({1}). You may work on them too; if the check approves, they are applied to the originals."
    lExtra = 'Patrol extra folders  (outside parts, one path per line)'
    pSelf = 'THIS IS CLAUNCHPAD ITSELF. Read the list of errors and gaps collected by patrols ({0}) and improve both patrol mode and the panel for Claunchpad V3; follow CLAUDE.md.'
    patrolAsk = "Start the patrol?`n`nEvery project is first backed up as-is, then Claude works in a new working copy without asking questions (permissions skipped). Changes are applied to the project only if a second check approves them; otherwise the project stays untouched.`n`nFolder: {0}`nNo file in your projects is ever deleted or moved; the patrol only writes new and changed files. Push, publish, deploy and shell access to the project folder are blocked. The computer stays awake until it finishes, then goes to sleep."
    pDone = 'Applied to the project (previous version: {0})'; pHeld = 'Not applied, waiting for review: {0}'; pFail = 'Error: {0}'; pBrief = 'Morning briefing'; pNotApplied = 'not applied, project unchanged; working copy: {0}'; pLast = 'Open the last morning briefing'; pFolder = 'Open the patrol folder'
    pPrev = 'Earlier patrols of this project (newest first; status and report path): {0}. If an earlier patrol was not applied or ended with an error, its work is not in the project: if needed, read it from that folder''s calisma copy and bring it here.'; pNoPrev = 'There is no earlier patrol report for this project; work out the context from the project files and past conversations.'
    pApply = 'If the check approves, this folder is applied to the project automatically (except DEVRIYE-RAPOR.md and DEVRIYE-SORUNLAR.md); no "files to copy to the original" list is needed. Only new and changed files are applied; deletes and moves never reach the project. Use TEMP for temporary files; TEMP points into this patrol''s folder.'
    pPrompt = "PATROL MODE. The user is asleep: ask no questions, wait for no approval, work proactively. This folder is a patrol copy of the project; work only inside it and never write to the original project ({0}) or anything outside this folder. In order: 1) Work out where things were left off, what the user wants and what was planned (past conversations, git log, README, CLAUDE.md, TODO/plan notes). 2) Do not delete, move or rename files (blocked; no delete ever reaches the project); list files you find useless and folder layout suggestions in the report under 'Suggested for removal', the user decides. 3) Do the work that is ready: videos whose script/content is ready, feedback waiting to be applied, needed updates and builds. Do NOT do anything outbound or irreversible (push, deploy, store upload, email, payment, posting); prepare it and note it in the report. 4) Improve the project: fix bugs, fill gaps, raise quality (without breaking behavior). 5) Plan the next steps. Reports of earlier patrols are in the dated folders under {1} ({2}\DEVRIYE-RAPOR.md; if not applied, {2}\calisma\DEVRIYE-RAPOR.md); read only. Finally write DEVRIYE-RAPOR.md in this folder: done, improved, waiting for the user's decision, next steps. List the general errors and gaps you hit while working (broken build, missing tool/access, unclear request, problems with the patrol itself) as bullets in DEVRIYE-SORUNLAR.md."
    pVerify = "PATROL CHECK. This folder is a copy of the project {0} changed during the patrol; the unchanged version is in {1}. Compare them (file list, git diff, key files). Look for data loss, deleted or corrupted important files, broken code/build, exposed secrets; fix small issues in this folder. Ask no questions; write nothing outside this folder. Finally append a short check note to the bottom of DEVRIYE-RAPOR.md and, on its own line, one of: VERDICT: OK  or  VERDICT: REJECT - <reason>"
    syNoGh = 'GitHub CLI (gh) not found. Install it: https://cli.github.com'; syLogin = 'Could not read your GitHub repositories. Sign in: gh auth login'; syFail = 'Could not clone: {0}'; syNone = 'Every project on your GitHub is already on this computer.'
    syHow = '{0} projects are not on this computer. To get one: panel.ps1 -Sync -Proj <name>  (all: -Proj *)'; syWhich = 'Not in the list: {0}'; syDone = 'Added to the panel: {0}'
    noClaudeAsk = 'After installing it, close and reopen the panel. Open a terminal anyway?'
    pResume = 'The session was interrupted (usage limit or a temporary error) and is open again. Continue where you left off, do not redo finished work. The task still stands:'
    pWrap = 'Time is up. Start nothing new. Within 10 minutes get any half-finished change working or undo it, then write DEVRIYE-RAPOR.md: done, unfinished, not tested, next steps.'
    pGitCut = 'A git link ({0}) points to a repository outside the project folder. It was cut in the copy so nothing is written to the original repository; git did not work in that folder during this patrol.'
    pClash = 'You changed the same files or the git history while the patrol was running ({0}); nothing was overwritten. The patrol result: {1}'
    pPar = 'Other projects are running on this computer at the same time: use only ports {0}-{1} for servers, stop only processes you started yourself by PID, and run heavy tests with at most 2 workers.'
    pStates = 'Queued|Running|Applied to the project|Waiting for your review|Error, project unchanged|Empty project|Skipped|Partly written, please check'; pPart = 'Writing to the project stopped halfway ({0}); it may contain a mix of old and new files. Previous version: {1} · new version: {2}'; pOldV = 'written before the check'; pOrphan = 'The main patrol process closed'; pCols = 'Project|Status|Now / result'; pUpd = 'Updated: {0}'; pNoRep = 'No report was written.'
    pDied = 'The patrol process of this project closed unexpectedly'; pLate = 'The end time ({0}) was reached'; pAccFull = '{0} hit its usage limit'
    patrolPlan = '{0} projects are queued, at most {1} at a time. Accounts: {2}. Projects without a chosen priority are included; set the ones you do not want to "Skip". The patrol uses your Claude plan''s usage limit.'
    trayShow = 'Show Claunchpad'; quit = 'Quit'; logoTip = 'Change logo (click or drop an image)'; dirty = 'uncommitted changes'
    viewer = 'Viewer'; viewTitle = 'Claunchpad Viewer'; mView = 'Open in viewer'; viewTip = 'Images, videos and PDFs your projects produce, in one place, newest first'
    ideas = 'Ideas'; ideasTip = 'Idea notes from your Instagram and X bookmarks'; ideasTitle = 'Idea Notebook'; ideasPrompt = 'Collect and process my bookmarks'
    i_search = 'Search title, summary, note, author, tag   (/)'; i_sorts = 'Latest saved first|Posted: newest first|Posted: oldest first|By verdict'
    i_count = '{0} of {1} ideas'; i_wait = '{0} saved posts waiting'; i_collect = 'Collect and process'; i_folder = 'Folder'; i_clear = 'Clear filters'
    i_gStatus = 'Status'; i_gPl = 'Platform'; i_gVerdict = 'Verdict'; i_gTopic = 'Topic'; i_gKind = 'Kind'; i_gProj = 'Project'; i_gTags = 'Tags (all of)'
    i_sNames = 'New|Sent|Done|Dropped'; i_vNames = 'Apply|Try|Watch|Skip'
    i_saved = 'You saved'; i_savedHow = '#{0} · collected {1}'; i_after = 'after {0}'; i_posted = 'Posted'; i_noted = 'Note written'; i_old = 'old'
    i_savedTip = 'Instagram and X do not give the save date. The order is exact; the date is an estimate: the newest post below it in the list (saved earlier).'
    i_post = 'Open post'; i_reveal = 'Show in folder'; i_send = 'Send'; i_other = 'Other project…'; i_sent = 'Sent: {0}'; i_fit = 'Fits'
    i_target = 'Sent'; i_none = 'No ideas match these filters'; i_empty = 'No notes yet. Start with “Collect and process”.'; i_lost = 'Connection lost: reopen Ideas from the panel.'
    i_err = 'Error: {0}'; i_keys = '↑↓ move · / search · Enter open post · Esc clear'
    v_all = 'All'; v_img = 'Images'; v_vid = 'Video'; v_aud = 'Audio'; v_allProj = 'All projects'; v_reveal = 'Show in folder'; v_pick = 'Pick a file on the left'; v_play = 'Play'
    v_empty = 'Nothing yet. When Claude makes an image, video or PDF in your projects, it shows up here by itself.'; v_lost = 'The viewer has closed. Reopen it with the Viewer button in the panel.'
    v_desk = 'Desktop'; v_dl = 'Downloads'; v_sent = 'Sent'; v_newB = 'NEW'; v_zin = 'Zoom in'; v_zout = 'Zoom out'; v_fit = 'Fit to window'; v_open = 'Open in app'; v_search = 'Search file names'; v_noMatch = 'No files match this filter.' }
}[$lang]

# ayarlardan; yoksa mevcut projeler\ klasörü (dil değişse de korunur), o da yoksa dile göre
$projRoot = Get-Pref ProjRoot
if (-not $projRoot) { $projRoot = Join-Path $HOME $(if (Test-Path -LiteralPath (Join-Path $HOME 'projeler')) { 'projeler' } else { $L.projDir }) }
$openFlags = [string](Get-Pref OpenMode)   # çift tık / ▶: '' ya da '--continue'
$claudeExe = (Get-Command claude -ErrorAction SilentlyContinue).Source
# logo için .exe şart: npm kurulumu önce claude.ps1/.cmd verir, onlarda ikon yok
$claudeIco = (Get-Command claude -All -CommandType Application -ErrorAction SilentlyContinue | Where-Object Extension -eq '.exe' | Select-Object -First 1).Source
# Claude hesapları: 0 = ~\.claude (varsayılan), n = ~\.claude-(n+1); CLAUDE_CONFIG_DIR ayrı klasörü gösterince giriş/geçmiş ayrı tutulur
$mainDir = Join-Path $HOME '.claude'
function Get-AccDir([int]$a) { if ($a -gt 0) { Join-Path $HOME ".claude-$($a + 1)" } else { $mainDir } }
# hesabın giriş e-postası (satırda gösterilir): ana hesap ~\.claude.json, ayrı hesap <klasör>\.claude.json. Dosya büyük olabilir, önbellekli; boş sonuç önbelleğe girmez (sonradan giriş yapılabilir)
$accMail = @{}
function Get-AccEmail([int]$a) {
    if (-not $accMail[$a]) { $p = $(if ($a -gt 0) { Join-Path (Get-AccDir $a) '.claude.json' } else { Join-Path $HOME '.claude.json' })
        # ConvertFrom-Json değil: PS 5.1'de yalnız harf büyüklüğü farklı anahtarlarda (C:/x ve c:/x projeleri) hata verir
        try { Add-Type -AssemblyName System.Web.Extensions; $js = New-Object Web.Script.Serialization.JavaScriptSerializer -Property @{ MaxJsonLength = [int]::MaxValue }
            $accMail[$a] = [string]$js.DeserializeObject([IO.File]::ReadAllText($p))['oauthAccount']['emailAddress'] } catch { } }
    $accMail[$a]
}
function Get-Accs { 0;foreach ($d in Get-ChildItem -LiteralPath $HOME -Directory -Force -Filter '.claude-*') { if ($d.Name -match '^\.claude-(\d+)$') { [int]$Matches[1] - 1 } } }
# sekmeler projeleri gruplar; her sekmenin hesabı ayarlanabilir (TabAccN). Eski sürümde 2. sekme ayrı hesaptı, varsayılanı o kalır
$tabCount = [Math]::Max(2, [int](Get-Pref TabCount))
function Get-TabAcc([int]$t) { $v = Get-Pref "TabAcc$($t + 1)"; if ($null -ne $v) { [int]$v } elseif ($t -eq 1) { 1 } else { 0 } }
# projeye özel hesap (Acc:<ad>) sekmenin hesabını geçersiz kılar
function Get-ProjAcc([string]$name, [int]$tab) { $v = Get-Pref "Acc:$name"; if ($null -ne $v) { [int]$v } else { Get-TabAcc $tab } }
# adlar ayarlarda (sekmeye sağ tık)
$tabNames = @(foreach ($i in 1..$tabCount) { $v = Get-Pref "Acc$i"; if ($v) { $v } else { $L.acc -f $i } })
$curTab = [Math]::Min([int](Get-Pref TabAlt), $tabCount - 1)
# sekme renkleri: ana hesap turuncu, ikinci mor, sonrakiler sırayla
$tabCols = @(@(217, 119, 87), @(150, 105, 230), @(70, 140, 220), @(70, 170, 120), @(210, 160, 60), @(210, 90, 150), @(40, 170, 170), @(220, 80, 80), @(150, 190, 70), @(125, 135, 155)) | ForEach-Object { [Drawing.Color]::FromArgb($_[0], $_[1], $_[2]) }
function Remove-Pref([string]$n) { Remove-ItemProperty -LiteralPath $regKey -Name $n -ErrorAction SilentlyContinue }
function ConvertTo-Hex($c) { '#{0:X2}{1:X2}{2:X2}' -f $c.R, $c.G, $c.B }
function ConvertFrom-Hex([string]$h) { if ($h -match '^#[0-9A-Fa-f]{6}$') { [Drawing.ColorTranslator]::FromHtml($h) } }
# sekme rengi: ayarda seçildiyse o (TabColorN), yoksa paletten sırayla. Çizimde sık çağrılır, önbellekli
$colCache = @{}
function Get-TabCol([int]$a) {
    if (-not $colCache.ContainsKey($a)) { $c = ConvertFrom-Hex (Get-Pref "TabColor$($a + 1)"); $colCache[$a] = $(if ($c) { $c } else { $tabCols[$a % $tabCols.Count] }) }
    $colCache[$a]
}
# proje rengi (Windows Terminal sekmesi): projeye özel seçildiyse o, yoksa sekmenin rengi
function Get-ItemCol([string]$name, [int]$tab) { $c = ConvertFrom-Hex (Get-Pref "Color:$name"); if ($c) { $c } else { Get-TabCol $tab } }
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
function Get-ClaudeBitmap { Get-IconBitmap $claudeIco 256 }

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

# "<ad>-<sayı>.ico": yalnız bu projenin ikonları ("web" silinirken "web-app" ikonları kalsın)
function Remove-ProjectIcons([string]$name) {
    Get-ChildItem -LiteralPath $iconDir -Filter "$name-*.ico" | Where-Object { $_.BaseName -match "^$([regex]::Escape($name))-\d+$" } | Remove-Item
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
    Remove-ProjectIcons $name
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
                           Icon = ($l.IconLocation -split ',')[0]; Exists = (Test-Path -LiteralPath $dir); Col = (Get-ItemCol $_.BaseName.Substring(9) $tab) }
    }
}

# proje başına başlatma ayarı: Mode ('' | --continue | --resume), ek claude argümanları, ortam değişkenleri (satır başına AD=değer)
# devriye önceliği, sırayla: f (odaklan) | h | m (varsayılan) | l | x (hiç çalıştırma)
$prioKeys = 'f', 'h', 'm', 'l', 'x'
function Get-Prio([string]$name) { $v = [string](Get-Pref "Prio:$name"); if ($v -in $prioKeys) { $v } else { 'm' } }
function Get-Launch([string]$name) { @{ Mode = [string](Get-Pref "Mode:$name"); Args = [string](Get-Pref "Args:$name"); Env = [string](Get-Pref "Env:$name") } }
function Get-ClaudeCmd([string]$name, [int]$acc, [int]$tab, [string]$flags) {
    $ln = Get-Launch $name
    $envs = foreach ($kv in $ln.Env -split '\r?\n') { if ($kv -match '^\s*([A-Za-z_]\w*)\s*=(.*)$') { "`$env:$($Matches[1])='$($Matches[2].Trim() -replace '"', '' -replace "'", "''")'; " } }
    # komut "-Command `"...`"" içinde gider: çift tırnak kırar
    ("`$host.UI.RawUI.WindowTitle='$name'; $(Get-EnvPrefix $acc $tab)$(-join $envs)claude $flags --append-system-prompt-file '$((Get-CleanList) -replace "'", "''")' $($ln.Args -replace '"', "'")").TrimEnd()
}
# her terminaldeki Claude'un bildiği "iş bitince silinecekler" listesi (06.12: Remotion paketleri %TEMP%'te 69 GB birikti).
# yoksa varsayılanla yazılır; kullanıcı ya da Claude ekledikçe panel üzerine yazmaz
function Get-CleanList {
    $p = Join-Path $PSScriptRoot 'temizlik.md'
    if (-not (Test-Path -LiteralPath $p)) { [IO.File]::WriteAllText($p, $L.cleanList.Replace('{0}', $p), (New-Object Text.UTF8Encoding $false)) }
    $p
}

# CLAUDE_CODE_DISABLE_TERMINAL_TITLE: claude terminal başlığını değiştirmesin, sekme proje adıyla kalsın
# sekme işareti yoksa Get-Items sekme = hesap sayar: 0. sekme başka hesaptaysa da işaret yazılmalı
function Get-EnvPrefix([int]$acc, [int]$tab) {
    "`$env:CLAUDE_CODE_DISABLE_TERMINAL_TITLE='1'; " + $(if ($tab -or $acc) { "`$env:CLAUNCHPAD_TAB='$tab'; " }) + $(if ($acc) { "`$env:CLAUDE_CONFIG_DIR='$(Get-AccDir $acc)'; " })
}

function Set-Shortcut([string]$dir, [string]$name, [int]$tab) {
    if (-not $dir -or -not (Test-Path -LiteralPath $dir -PathType Container)) { throw ($L.noDir -f $dir) }
    if (-not $name) { $name = Split-Path $dir -Leaf }
    $name = $name -replace "['`"\\/:*?<>|]", ''
    $acc = Get-ProjAcc $name $tab; if ($acc) { Initialize-AccDir $acc }
    $path =Join-Path (Get-LnkDir) "Claude - $name.lnk"
    $tmp = Join-Path (Get-LnkDir) "claunchpad-$([guid]::NewGuid().ToString('N')).lnk"   # WScript dosya adını da ANSI'ye çevirir
    $l = $shell.CreateShortcut($tmp)
    $l.TargetPath = 'powershell.exe'
    $l.IconLocation = (New-ProjectIcon $dir $name $tab) + ',0'
    $l.Save()
    Move-Item -LiteralPath $tmp -Destination $path -Force
    $k = Get-Link $path   # Türkçe karakterli yol/ad için Unicode yaz
    $k.Arguments = "-NoExit -Command `"$(Get-ClaudeCmd $name $acc $tab (Get-Launch $name).Mode)`""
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
    $acc = Get-ProjAcc $it.Name $tab
    if ($acc -ne $it.Acc) { Copy-ClaudeHistory $it.Dir $it.Dir (Get-AccDir $it.Acc) (Get-AccDir $acc) }
    Set-Shortcut $it.Dir $it.Name $tab
}

# sekmenin hesabını değiştirir; içindeki projelerin kısayolları yeni hesaba geçer, geçmişleri kopyalanır
function Set-TabAcc([int]$tab, [int]$acc) {
    Set-Pref "TabAcc$($tab + 1)" $acc
    # kendi hesabı seçilmiş projeler yerinde kalır
    foreach ($it in Get-Items | Where-Object { $_.Tab -eq $tab -and $_.Acc -ne (Get-ProjAcc $_.Name $tab) }) {
        if ($it.Exists) { Copy-ClaudeHistory $it.Dir $it.Dir (Get-AccDir $it.Acc) (Get-AccDir $acc); Set-Shortcut $it.Dir $it.Name $tab }
    }
}

# tek projenin hesabı; $acc -lt 0 ya da sekmenin hesabıyla aynıysa sekmeyi izlemeye döner
function Set-ProjAcc($it, [int]$acc) {
    if ($acc -lt 0 -or $acc -eq (Get-TabAcc $it.Tab)) { Remove-Pref "Acc:$($it.Name)" } else { Set-Pref "Acc:$($it.Name)" $acc }
    $acc = Get-ProjAcc $it.Name $it.Tab
    if ($acc -ne $it.Acc) { if ($acc) { Initialize-AccDir $acc }; Copy-ClaudeHistory $it.Dir $it.Dir (Get-AccDir $it.Acc) (Get-AccDir $acc); Set-Shortcut $it.Dir $it.Name $it.Tab }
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

function Start-Claude([string]$dir, [string]$name, [string]$flags, [int]$acc, [int]$tab, $col) {
    Start-Claudes @([pscustomobject]@{ Dir = $dir; Name = $name; Flags = $flags; Acc = $acc; Tab = $tab; Col = $col })
}
# ---------- başka bilgisayardaki projeler (panel.ps1 -Sync) ----------
# GitHub deposu olup bu bilgisayarın panelinde olmayanları listeler; -Proj ile seçileni (ya da * ile hepsini) klonlar ve panele ekler. Hiçbir şey göndermez
function Get-RepoKey([string]$url) { if ($url -match '^(?:https?://|ssh://|git@)(?:[^@/\s]+@)?([^/:\s]+)[/:]([^/\s]+)/([^/\s]+?)(?:\.git)?/?\s*$') { "$($Matches[1])/$($Matches[2])/$($Matches[3])".ToLowerInvariant() } }
function Get-OriginKey([string]$dir) { $c = Join-Path $dir '.git\config'
    if ([IO.File]::Exists($c)) { $m = [regex]::Match([IO.File]::ReadAllText($c), '(?m)^\[remote "origin"\][^\[]*?^\s*url\s*=\s*(\S+)'); if ($m.Success) { Get-RepoKey $m.Groups[1].Value } } }
function Get-MissingRepos {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw $L.syNoGh }
    $txt = (& gh repo list --limit 500 --json nameWithOwner,url,pushedAt,isArchived) -join "`n"; if ($LASTEXITCODE) { throw $L.syLogin }
    $have = @(Get-Items | Where-Object Exists | ForEach-Object { Get-OriginKey $_.Dir })
    ConvertFrom-Json $txt | ForEach-Object { $_ } | Where-Object { -not $_.isArchived -and $have -notcontains (Get-RepoKey $_.url) } | Sort-Object pushedAt -Descending
}
function Import-Repo($r) {
    $dir = Join-Path $projRoot ($r.nameWithOwner -split '/')[1]
    # panelde aynı adla başka klasör varsa kısayolunun yerine geçme (klasörü o an takılı olmayan bir diskte olabilir)
    $own = Get-Items | Where-Object Name -eq (Split-Path $dir -Leaf) | Select-Object -First 1; if ($own -and $own.Dir -ne $dir) { throw ($L.already -f "$($own.Name) ($($own.Dir))") }
    if (-not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Force $projRoot; & gh repo clone $r.nameWithOwner $dir; if ($LASTEXITCODE) { throw ($L.syFail -f $r.nameWithOwner) } }
    elseif ((Get-OriginKey $dir) -ne (Get-RepoKey $r.url)) { throw ($L.already -f $dir) }   # aynı adlı başka klasöre dokunma; zaten bu depoysa yalnız panele ekle
    if (-not $own) { Set-Shortcut $dir '' 0 }
}
function Sync-Repos([string]$pick) {
    $miss = @(Get-MissingRepos); if (-not $miss) { Write-Host $L.syNone; return }
    if (-not $pick) { foreach ($r in $miss) { Write-Host ('  {0}  {1}' -f ([datetime]$r.pushedAt).ToString('yyyy-MM-dd'), $r.nameWithOwner) }; Write-Host ($L.syHow -f $miss.Count); return }
    $sel = @($miss | Where-Object { $pick -eq '*' -or $_.nameWithOwner -eq $pick -or ($_.nameWithOwner -split '/')[1] -eq $pick }); if (-not $sel) { Write-Host ($L.syWhich -f $pick) -ForegroundColor Yellow; return }
    foreach ($r in $sel) { try { Import-Repo $r; Write-Host ($L.syDone -f $r.nameWithOwner) } catch { Write-Host "$_" -ForegroundColor Yellow } }
}
# claude yoksa boş terminalde "komut tanınmıyor" yerine açıklama. Engellemez, sorar: claude yalnızca PowerShell profilinde tanımlı olabilir
function Test-ClaudeReady([scriptblock]$ask) { [bool](Get-Command claude -ErrorAction SilentlyContinue) -or [bool](& $ask "$($L.noClaude)`n`n$($L.noClaudeAsk)") }
# birden çok proje: Windows Terminal'de tek komutla, aynı pencerede sırayla sekme (ayrı ayrı başlatınca pencereler karışıyor)
function Start-Claudes($items) {
    # PATH'te WindowsApps yoksa (bazı sistemlerde siliniyor) wt.exe takma adını doğrudan bul
    $wtExe = (Get-Command wt.exe -ErrorAction SilentlyContinue).Source
    if (-not $wtExe) { $c = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\wt.exe'; if (Test-Path $c) { $wtExe = $c } }
    $wt = [bool]$wtExe; $parts = @()
    foreach ($p in $items) {
        $title = $p.Name -replace "['`"\\/:*?<>|;]", ''
        $cmd = Get-ClaudeCmd $p.Name $p.Acc $p.Tab $p.Flags
        if ($wt) {
            # proje adı ve rengiyle; uygulamalar başlığı değiştiremez. wt'de ; komut ayırıcı -> \;
            $hex = ConvertTo-Hex $(if ($p.Col) { $p.Col } else { Get-ItemCol $p.Name $p.Tab })
            # üstte Ctrl+tıklanır klasör bağlantısı (OSC 8; BEL sonlandırıcı, wt komut satırında \ sorun çıkarmasın)
            $uri = ([uri]$p.Dir).AbsoluteUri -replace "'", "''"
            $cmd = "Write-Host ([char]27+']8;;$uri'+[char]7+'[$($L.mExp)]'+[char]27+']8;;'+[char]7) -ForegroundColor Cyan; $cmd"
            $parts += "new-tab --title `"$title`" --tabColor $hex --suppressApplicationTitle -d `"$($p.Dir)`" powershell.exe -NoExit -Command `"$cmd`"" -replace ';', '\;'
        } else {
            # "start <başlık>" ile aç: doğrudan powershell.exe başlatılırsa Windows HKCU\Console'daki mavi PowerShell temasını uygular
            Start-Process cmd.exe -WorkingDirectory $p.Dir -WindowStyle Hidden -ArgumentList "/c start `"$title`" powershell.exe -NoExit -Command `"$cmd`""
        }
    }
    if ($parts) { Start-Process $wtExe -ArgumentList ('-w 0 ' + ($parts -join ' ; ')) }
}

# ---------- fikir defteri: Instagram/X yer imlerinden Claude'un yazdığı notlar (akış: fikir-defteri\CLAUDE.md) ----------
$ideaDir = Join-Path $PSScriptRoot 'fikir-defteri'
function Get-Ideas {
    foreach ($p in Get-ChildItem -LiteralPath (Join-Path $ideaDir 'notlar') -Filter *.md -ErrorAction SilentlyContinue) {
        $t = [IO.File]::ReadAllText($p.FullName); $h = @{}
        if ($t -match '(?s)^﻿?---\r?\n(.*?)\r?\n---') { foreach ($ln in $Matches[1] -split '\r?\n') { if ($ln -match '^(\w+):\s*(.*)$') { $h[$Matches[1]] = $Matches[2].Trim() -replace '^"(.*)"$|^''(.*)''$', '$1$2' } } }   # YAML tırnağı varsa at
        [pscustomobject]@{ Path = $p.FullName; Title = $(if ($h.baslik) { $h.baslik } else { $p.BaseName }); Summary = $h.ozet; Verdict = $(if ($h.ozet -match '\s—\s*(\w+)\s*$') { $Matches[1] } else { $null }); Platform = $h.platform; Kind = $h.tur
                           Status = $(if ($h.durum) { $h.durum } else { 'yeni' }); Target = $h.hedef_proje; Fit = ($h.uygun_projeler -replace '^\[|\]$', ''); Date = $p.LastWriteTime
                           Id = $p.BaseName; Author = $h.yazar; Source = $h.kaynak; Topic = $h.konu; Tags = ($h.etiketler -replace '^\[|\]$', ''); Noted = $h.tarih
                           Body = ($t -replace '(?s)^﻿?---\r?\n.*?\r?\n---[ \t]*\r?\n', '').Trim() }
    }
}
# notu projenin "from bookmarked ideas" klasörüne kopyalar; defterdeki notta durum/hedef_proje güncellenir.
# Tarz klasörü notun yanına kopyalanır; kurulum (indirilen repolar, büyük) kopyalanmaz, projeden açılsın diye tam yola çevrilir
function Send-Idea($idea, $it) {
    $dst = Join-Path $it.Dir 'from bookmarked ideas'; $null = New-Item -ItemType Directory -Force $dst
    $name = ($idea.Title -replace '[\\/:*?"<>|]', '' -replace '\s+', ' ').Trim(); if (-not $name) { $name = [IO.Path]::GetFileNameWithoutExtension($idea.Path) }
    $t = [IO.File]::ReadAllText($idea.Path) -replace '(?m)^durum:.*$', 'durum: gonderildi' -replace '(?m)^hedef_proje:.*$', "hedef_proje: $($it.Name.Replace('$', '$$'))"
    $pt = $t
    foreach ($m in [regex]::Matches($t, '(?m)^- Tarz klasörü:\s*tarzlar/([^/\r\n]+)/?[ \t]*(?=\r?$)')) {   # notlar CRLF de olabilir
        $src = Join-Path $ideaDir "tarzlar\$($m.Groups[1].Value)"; if (-not (Test-Path -LiteralPath $src)) { continue }
        $to = Join-Path $dst "tarz - $($m.Groups[1].Value)"; $null = New-Item -ItemType Directory -Force $to
        Copy-Item -Path (Join-Path ([WildcardPattern]::Escape($src)) '*') -Destination $to -Recurse -Force
        $pt = $pt.Replace($m.Value, "- Tarz klasörü: tarz - $($m.Groups[1].Value)/ (STIL.md, ref/)")
    }
    $k = (Join-Path $ideaDir 'kurulum').Replace('$', '$$')
    $pt = [regex]::Replace($pt, '(?m)^- Kurulum:\s*kurulum/([^\r\n]*?)[ \t]*(?=\r?$)', "- Kurulum: $k\`$1 (deneme komutları: $k\_repo-rehberi.md, _skill-rehberi.md)")
    $out = Join-Path $dst "$name.md"; $enc = New-Object Text.UTF8Encoding $false
    [IO.File]::WriteAllText($out, $pt, $enc); [IO.File]::WriteAllText($idea.Path, $t, $enc); $out
}
function Set-IdeaStatus($idea, [string]$s) {
    if ($s -notin 'yeni', 'gonderildi', 'yapildi', 'vazgecildi') { throw "durum: $s" }
    $t = [IO.File]::ReadAllText($idea.Path); if ($t -notmatch '(?m)^durum:') { throw "durum: yok ($($idea.Path))" }
    [IO.File]::WriteAllText($idea.Path, ($t -replace '(?m)^durum:[^\r\n]*', "durum: $s"), (New-Object Text.UTF8Encoding $false))
}
# yer imi sırası ve tarihleri, yeni\*.json ham kayıtlarından. Platformlar kaydetme tarihini vermiyor: elde sıra (sira: 0 = en son
# kaydedilen) ve toplama zamanı var. Bir toplama = dosyaları 5 dakikadan az arayla yazılmış kayıtlar. Tahmini kaydetme tarihi
# (After): aynı toplamada altında kalan, yani daha önce kaydedilmiş gönderilerin en yeni yayın tarihi; ondan önce kaydedilmiş olamaz
$ideaSaves = @{ Key = ''; Map = @{} }
function Get-IdeaSaves {
    $fs = @(Get-ChildItem -LiteralPath (Join-Path $ideaDir 'yeni') -Filter *.json -ErrorAction SilentlyContinue | Sort-Object LastWriteTime)
    $key = "$($fs.Count)|$(if ($fs) { $fs[-1].LastWriteTime.Ticks })"; if ($script:ideaSaves.Key -eq $key) { return $script:ideaSaves.Map }
    $run = 0; $prev = $null; $grp = @{}
    foreach ($f in $fs) {
        if ($prev -and ($f.LastWriteTime - $prev).TotalMinutes -gt 5) { $run++ }; $prev = $f.LastWriteTime
        $t = [IO.File]::ReadAllText($f.FullName); $pl, $id = $f.BaseName -split '-', 2
        $posted = if ($pl -eq 'x' -and $id -match '^\d{1,19}$') { ([long]$id -shr 22) + 1288834974657 } elseif ($t -match '"posted":\s*(\d+)') { [long]$Matches[1] * 1000 } else { $null }   # X kimliğinde zaman var; else: boş if JSON'da {} olur
        $r = [pscustomobject]@{ Key = $f.BaseName; Run = $run; Sira = $(if ($t -match '"sira":\s*(\d+)') { [int]$Matches[1] } else { 0 }); Posted = $posted; After = $null; AfterL = 0L; Rank = 0
                                Collected = ([DateTimeOffset]$f.LastWriteTime).ToUnixTimeMilliseconds() }
        $g = "$run|$pl"; if (-not $grp[$g]) { $grp[$g] = New-Object Collections.ArrayList }; [void]$grp[$g].Add($r)
    }
    foreach ($g in $grp.Values) { $m = $null; foreach ($r in $g | Sort-Object Sira -Descending) { if ($r.Posted -gt $m) { $m = $r.Posted }; $r.After = $m; $r.AfterL = [long]$m } }
    # tek sıra: tahmini tarihe göre (bir toplamanın içinde After sira ile birlikte azalır, sıra korunur); farklı toplamalar ve platformlar araya girer
    $i = 0; $h = @{}; foreach ($r in $grp.Values | ForEach-Object { $_ } | Sort-Object @{ e = 'AfterL'; Descending = $true }, @{ e = 'Run'; Descending = $true }, Sira) { $r.Rank = --$i; $h[$r.Key] = $r }
    $script:ideaSaves = @{ Key = $key; Map = $h }; $h
}
# Fikirler sayfasının verisi (JSON): notlar + yer imi tarihleri + medya dosya adları + projeler
function Get-IdeaData {
    $sv = Get-IdeaSaves
    $ideas = foreach ($x in Get-Ideas) { $s = $sv[$x.Id]
        [ordered]@{ id = $x.Id; title = $x.Title; summary = ($x.Summary -replace '\s—\s*\w+\s*$', ''); verdict = $x.Verdict; pl = $(if ($x.Platform) { $x.Platform } else { ($x.Id -split '-')[0] })
            kind = $x.Kind; topic = $x.Topic; status = $x.Status; target = $x.Target; author = $x.Author; src = $x.Source; noted = $x.Noted; body = $x.Body
            fit = @($x.Fit -split '\s*,\s*' | Where-Object { $_ }); tags = @($x.Tags -split '\s*,\s*' | Where-Object { $_ })
            media = @($(if ([IO.Directory]::Exists(($md = Join-Path $ideaDir "medya\$($x.Id)"))) { [IO.Directory]::GetFiles($md) | ForEach-Object { [IO.Path]::GetFileName($_) } | Where-Object { $_ -match '^[\w-]+\.(jpe?g|png|webp|gif)$' } | Sort-Object }))
            posted = $s.Posted; after = $s.After; sira = $s.Sira; collected = $s.Collected; bm = $(if ($s) { $s.Rank } else { -1e9 }) }   # bm büyük = daha son kaydedilen
    }
    $done = @{}; foreach ($d in 'notlar', 'atlanan') { foreach ($f in Get-ChildItem -LiteralPath (Join-Path $ideaDir $d) -File -ErrorAction SilentlyContinue) { $done[$f.BaseName] = 1 } }
    $wait = @($sv.Keys | Where-Object { -not $done[$_] }).Count
    ConvertTo-Json -Depth 4 -Compress @{ ideas = @($ideas); projects = @(Get-Items | Where-Object Exists | ForEach-Object Name); wait = $wait }
}

# yeniden adlandır: önce yeni kısayol, sonra eskisini sil; logo, ayarlar, sabitleme ve sıra yeni ada taşınır
function Rename-Project($it, [string]$new) {
    $new = $new.Trim() -replace "['`"\\/:*?<>|]", ''
    if (-not $new -or $new -ceq $it.Name) { return }
    if ($new -ne $it.Name -and (Get-Lnks | Where-Object { $_.BaseName -eq "Claude - $new" })) { throw ($L.already -f $new) }
    foreach ($s in '-logo.png', '-nologo') { $p = Join-Path $iconDir "$($it.Name)$s"; if (Test-Path -LiteralPath $p) { Move-Item -LiteralPath $p (Join-Path $iconDir "$new$s") -Force } }
    foreach ($k in 'Mode', 'Args', 'Env', 'Color', 'Prio', 'Acc', 'Extra') { $v = Get-Pref "${k}:$($it.Name)"; if ($null -ne $v) { Set-Pref "${k}:$new" $v; Remove-Pref "${k}:$($it.Name)" } }
    foreach ($k in 'Pins', 'Order') { $v = Get-Pref $k; if ($v) { Set-Pref $k ((@($v -split "`n") | ForEach-Object { if ($_ -eq $it.Name) { $new } else { $_ } }) -join "`n") } }
    $tmp = "$($it.Lnk).old"; Move-Item -LiteralPath $it.Lnk $tmp   # büyük/küçük harf değişiminde aynı dosya
    try { Set-Shortcut $it.Dir $new $it.Tab } catch { Move-Item -LiteralPath $tmp $it.Lnk; throw }
    Remove-Item -LiteralPath $tmp; if ($new -ne $it.Name) { Remove-ProjectIcons $it.Name }
}
function Set-Logo($it, [string]$file) {
    Copy-Item -LiteralPath $file (Join-Path $iconDir "$($it.Name)-logo.png") -Force
    Remove-Item -LiteralPath (Join-Path $iconDir "$($it.Name)-nologo") -ErrorAction SilentlyContinue; Set-Shortcut $it.Dir $it.Name $it.Tab
}

# git dalı: yalnız .git\HEAD okunur (git gerekmez); worktree'lerde .git bir dosyadır
function Get-GitBranch([string]$dir) {
    $g = Join-Path $dir '.git'
    if (Test-Path -LiteralPath $g -PathType Leaf) {
        if ([IO.File]::ReadAllText($g) -match 'gitdir:\s*(.+)') { $g = $Matches[1].Trim(); if (-not [IO.Path]::IsPathRooted($g)) { $g = Join-Path $dir $g } }
    }
    $h = Join-Path $g 'HEAD'; if (-not (Test-Path -LiteralPath $h -PathType Leaf)) { return }
    $t = [IO.File]::ReadAllText($h).Trim()
    if ($t -match '^ref: refs/heads/(.+)$') { $Matches[1] } elseif ($t.Length -ge 7) { $t.Substring(0, 7) }
}
# son kullanım: Claude'un bu proje için yazdığı en yeni konuşma dosyası (masaüstü kısayolundan açılanlar da sayılır)
function Get-LastUsed([string]$dir, [int]$acc) {
    $d = Join-Path (Get-AccDir $acc) ('projects\' + (Encode-ClaudePath $dir))
    if (-not [IO.Directory]::Exists($d)) { return [DateTime]::MinValue }
    $m = [DateTime]::MinValue; foreach ($x in [IO.Directory]::GetFiles($d, '*.jsonl')) { $t = [IO.File]::GetLastWriteTime($x); if ($t -gt $m) { $m = $t } }; $m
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

# paneli konsolsuz başlat. Kısayol bir konsol programını (powershell.exe, conhost.exe) açınca Windows Terminal
# "Claunchpad" adlı bir sekme açıyor, sekme kapanınca panel de kapanıyor. Bu yüzden pencere sistemi uygulaması olan
# küçük bir başlatıcı: PowerShell'i pencere oluşturmadan (CreateNoWindow) çalıştırır. Yerelde derlenir, git'e girmez
$launcher = Join-Path $PSScriptRoot 'Claunchpad.exe'
function Get-Launcher {
    if (-not (Test-Path -LiteralPath $launcher)) {
        Add-Type -OutputAssembly $launcher -OutputType WindowsApplication -TypeDefinition @'
using System; using System.Diagnostics; using System.IO;
static class ClaunchpadLauncher {
  static void Main(string[] a) {
    string dir = AppDomain.CurrentDomain.BaseDirectory;
    string args = "-NoProfile -ExecutionPolicy Bypass -File \"" + Path.Combine(dir, "panel.ps1") + "\"";
    foreach (string x in a) args += " " + x;
    Process.Start(new ProcessStartInfo("powershell.exe", args) { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = dir });
  }
}
'@
    }
    $launcher
}
function Set-PanelLnk([string]$path, [string]$extra) {
    $lnk = $shell.CreateShortcut($path); $lnk.TargetPath = Get-Launcher; $lnk.Arguments = $extra; $lnk.WorkingDirectory = $PSScriptRoot
    if ($claudeIco) { $lnk.IconLocation = "$claudeIco,0" }; $lnk.Save()
}

# ---------- devriye modu ----------
# her proje: önce birebir yedek (onceki), claude yeni kopyada (calisma) çalışır, ikinci claude kontrol eder;
# yalnızca "VERDICT: OK" ise calisma projeye işlenir. Her projenin son $patrolKeep devriye kaydı kalır (Remove-OldPatrols).
# durum kayıt defterinde: PatrolPid (çalışıyor), PatrolNow (şu anki proje), PatrolStop (panelden durdur isteği)
$patrolRoot = Join-Path $HOME 'Claunchpad-Devriye'
$patrolSkip = 'node_modules', '.venv', 'venv', '__pycache__'   # yeniden kurulabilir; projedekiler hiç dokunulmadan kalır
$patrolOut  = 'DEVRIYE-RAPOR.md', 'DEVRIYE-SORUNLAR.md'   # devriye klasöründe kalır, projeye işlenmez
$limitRx    = 'usage limit|limit reached|hit your .{0,20}limit|rate.?limit|out of (extra )?usage'   # ör. "You've hit your 5-hour limit"
$softRx     = 'temporarily limiting|rate.?limit|overloaded|\b(429|50[0234]|529)\b|internal server error|connection error|ECONNRESET|ETIMEDOUT|ENOTFOUND|fetch failed'
$softWait   = 60   # saniye: geçici hatada n. denemeden önce n x bu kadar beklenir
$gitLinks   = '.git', 'gitdir'   # worktree işaretçi DOSYALARI: kopyada değiştirilir, projeye yazılmaz (.git klasörünü etkilemez)
$extraDir   = '_devriye-ek'   # projenin klasör dışındaki parçaları (Extra:<ad>) kopyada bu alt klasörde
function Get-Extras([string]$name, [string]$dir) {
    foreach ($x in [string](Get-Pref "Extra:$name") -split '\r?\n') { $x = [Environment]::ExpandEnvironmentVariables($x.Trim()).TrimEnd('\')
        # projenin içi ya da üstü olan yol çift kopya + çakışan geri yazma demek
        if ($x -and -not "$x\".StartsWith("$($dir.TrimEnd('\'))\", 'OrdinalIgnoreCase') -and -not "$($dir.TrimEnd('\'))\".StartsWith("$x\", 'OrdinalIgnoreCase')) { $x } }
}
# limit mesajındaki sıfırlanma saati ("resets 6:10am", "resets Dec 3, 5pm"); bulunamazsa $null
# shortcut: mesajdaki saat dilimi yok sayılıp yerel saat varsayılıyor (claude makinenin dilimini yazıyor); makine başka dilimdeyse çevrilmeli
function Get-ResetTime([string[]]$msgs, [datetime]$now = (Get-Date)) {
    $t = foreach ($s in $msgs) { if ($s -match 'resets\s+(?:([A-Za-z]{3})\w*\s+(\d{1,2}),?\s+(?:at\s+)?)?(\d{1,2})(?::(\d{2}))?\s*([ap]m)') {
        $h = [int]$Matches[3] % 12 + $(if ($Matches[5] -eq 'pm') { 12 } else { 0 })
        $d = $(if ($Matches[1]) { [datetime]::ParseExact("$($Matches[1]) $($Matches[2]) $($now.Year)", 'MMM d yyyy', [Globalization.CultureInfo]::InvariantCulture) } else { $now.Date })
        $d = $d.AddHours($h).AddMinutes([int]$Matches[4]); if (-not $Matches[1]) { if ($d -lt $now.AddMinutes(-5)) { $d = $d.AddDays(1) } }
        elseif ($d -lt $now.AddDays(-30)) { $d = $d.AddYears(1) }   # aralıkta gelen "resets Jan 2" gelecek yıldır
        $d } }
    $t | Sort-Object | Select-Object -First 1
}
# claude hatası: 'limit' = hesabın kullanımı doldu, sıfırlanmayı bekle; 'soft' = geçici sunucu/ağ sorunu, az sonra yeniden dene; '' = gerçek hata
function Get-FailKind([string]$err) {
    $e = $err -replace '(?i)not your usage limit'   # "temporarily limiting requests (not your usage limit)" hesabı harcanmış saydırıyordu
    if ($e -match 'usage limit|hit your .{0,20}limit|(?<!rate.?)limit reached|out of (extra )?usage') { return 'limit' }   # yanında 429 da yazabilir
    if ($e -match $limitRx -and ($e -match 'resets\s' -or $e -notmatch $softRx)) { 'limit' } elseif ($e -match $softRx) { 'soft' } else { '' }
}
# git worktree/submodule bağlantıları (.git dosyası, worktrees\*\gitdir, config worktree=) mutlak yol taşır: olduğu gibi kopyalanınca
# kopyadaki commit ASIL depoya yazılır. Projenin içini gösterenler kopyaya çevrilir, dışarıyı gösterenler kesilir (git orada çalışmaz).
# $maps: @{ From = asıl klasör; To = kopyası }. Değiştirilenleri döndürür; geri yazmada bunlar projeye taşınmaz (Sync-Tree, Invoke-PatrolProject)
function Repair-GitLinks([string]$work, $maps) {
    $work = $work.TrimEnd('\'); $utf8 = New-Object Text.UTF8Encoding $false; $cut = "$work\_devriye-git-kapali" -replace '\\', '/'
    $in = { param($p, $r) "$p\".StartsWith("$($r.TrimEnd('\'))\", 'OrdinalIgnoreCase') }
    $map = { param([string]$v, [string]$base)   # yeni yol; değişmeyecekse $null
        $q = $v.Trim() -replace '^/(?:mnt/)?([A-Za-z])/', '$1:/' -replace '/', '\'
        if (-not [IO.Path]::IsPathRooted($q)) { if (& $in ([IO.Path]::GetFullPath((Join-Path $base $q))) $work) { return } else { return $cut } }
        $q = [IO.Path]::GetFullPath($q); if (& $in $q $work) { return }
        foreach ($m in $maps) { $f = $m.From.TrimEnd('\'); if (& $in $q $f) { return ($m.To.TrimEnd('\') + $q.Substring($f.Length)) -replace '\\', '/' } }
        $cut }
    $fix = { param([IO.FileInfo]$file, [string]$rx, [string]$base)
        $txt = [IO.File]::ReadAllText($file.FullName); $m = [regex]::Match($txt, $rx); if (-not $m.Success) { return }
        $g = $m.Groups[1]; $new = & $map $g.Value $base; if (-not $new) { return }
        $at = $file.Attributes; $time = $file.LastWriteTimeUtc; $file.Attributes = 'Normal'   # git .git dosyasını gizler, gizli dosyaya yazılamaz
        [IO.File]::WriteAllText($file.FullName, $txt.Substring(0, $g.Index) + $new + $txt.Substring($g.Index + $g.Length), $utf8); $file.Attributes = $at
        [pscustomobject]@{ Rel = $file.FullName.Substring($work.Length + 1); Cut = $new -eq $cut; Old = $txt; Time = $time } }
    $stack = [Collections.Stack]::new(); $stack.Push([IO.DirectoryInfo]$work)
    while ($stack.Count) { $d = $stack.Pop()
        foreach ($f in $d.GetFiles('.git')) { & $fix $f '^gitdir:[ \t]*([^\r\n]+)' $d.FullName }
        foreach ($c in $d.GetDirectories()) {
            if ($c.Attributes -band [IO.FileAttributes]::ReparsePoint -or $patrolSkip -contains $c.Name) { continue }
            if ($c.Name -ne '.git') { $stack.Push($c); continue }
            foreach ($s in 'worktrees', 'modules') { $sd = Join-Path $c.FullName $s; if (-not [IO.Directory]::Exists($sd)) { continue }
                foreach ($f in ([IO.DirectoryInfo]$sd).GetFiles('gitdir', 'AllDirectories')) { & $fix $f '^([^\r\n]+)' $f.DirectoryName }
                foreach ($f in ([IO.DirectoryInfo]$sd).GetFiles('config*', 'AllDirectories')) { & $fix $f '(?m)^\s*worktree\s*=\s*"?([^"\r\n]+)' $f.DirectoryName } }
            foreach ($f in $c.GetFiles('config')) { & $fix $f '(?m)^\s*worktree\s*=\s*"?([^"\r\n]+)' $c.FullName } } }
}
# Repair-GitLinks'in değiştirdiği dosyaları eski metnine ve saatine döndürür (saat yeni kalırsa Sync-Tree /XO kullanıcının değişikliğini ezer)
function Restore-GitLinks([string]$root, $links) {
    foreach ($g in $links) { $f = [IO.FileInfo](Join-Path $root $g.Rel); if (-not $f.Exists) { continue }
        $at = $f.Attributes; $f.Attributes = 'Normal'; [IO.File]::WriteAllText($f.FullName, $g.Old, (New-Object Text.UTF8Encoding $false)); $f.LastWriteTimeUtc = $g.Time; $f.Attributes = $at }
}
# kullanıcı devriye sürerken aynı dosyayı ya da git geçmişini değiştirdiyse o yollar (boş = çakışma yok): karışık sonuç yazılmasın
function Get-PatrolClash([string]$dir, [string]$bak, [string]$work) {
    $diff = { param($a, $b) $a = $a.TrimEnd('\')   # $a'da olup $b'den farklı/yeni dosyalar; derleme çıktıları sayılmaz, .git'ten yalnız HEAD ve dallar
        robocopy $a $b /L /E /XJ /XO /R:0 /W:0 /NJH /NJS /NDL /NP /NC /NS /FP /XD @patrolSkip .expo .next .turbo .wrangler dist (Join-Path $a $extraDir) /XF @patrolOut @gitLinks |
            ForEach-Object { $_.Trim() } | Where-Object { $_.StartsWith("$a\", 'OrdinalIgnoreCase') } | ForEach-Object { $_.Substring($a.Length + 1) } |
            Where-Object { $_ -notmatch '(^|\\)\.git\\' -or $_ -match '(^|\\)\.git\\((modules|worktrees)\\.+\\)?(HEAD|packed-refs|refs\\(heads\\.+|stash))$' } }
    $mine = @(& $diff $work $bak); @(& $diff $dir $bak | Where-Object { $mine -contains $_ -or $_ -match '(^|\\)\.git\\' })
}
# Copy-Tree'nin kopyalayacağı toplam bayt (robocopy /L: hiçbir şey yazmadan sayar)
# shortcut: İngilizce robocopy özetindeki "Bytes" satırını okur; Türkçe Windows'ta 0 döner ve yer kontrolü gevşer, o zaman /UNILOG + ölçüm gerekir
function Get-TreeBytes([string]$dir) {
    # özet satırları Windows'un dilinde yazılır (Bytes, Bayt, Octets…): ada değil sıraya bakılır; klasör, dosya, bayt
    $s = @(robocopy $dir "$env:TEMP\_claunchpad_none" /L /E /XJ /BYTES /R:0 /W:0 /NJH /NFL /NDL /NP /XD @patrolSkip | Select-String '^[^:]+:\s*(\d+)(?:\s+\d+){5}\s*$')
    if ($s.Count -lt 3) { throw "robocopy: $dir" }   # boyut bilinmiyorsa 0 sayıp yer denetimini boşa çıkarma
    [double]$s[2].Matches[0].Groups[1].Value
}
function Copy-Tree([string]$from, [string]$to) {
    $null = robocopy $from $to /E /XJ /R:1 /W:1 /NJH /NJS /NFL /NDL /NP /XD @patrolSkip
    if ($LASTEXITCODE -ge 8) { throw "robocopy $from -> $to ($LASTEXITCODE)" }
}
# hedefte silinmemesi gerekenler: junction/symlink ve atlanan klasörler (node_modules…).
# robocopy /MIR, /XJ olsa bile fazla klasörü silerken junction'ın içine girip hedefini boşaltır (30.11'de içerik böyle kayboldu).
# her biri için kaynakta olmayan en üst atası korunur: o ata silinmez, içine kopyalama da yapılmaz
function Get-Protected([string]$src, [string]$dst) {
    $dst = $dst.TrimEnd('\'); $stack = [Collections.Stack]::new(); $stack.Push([IO.DirectoryInfo]$dst)
    $out = while ($stack.Count) {
        foreach ($c in $stack.Pop().GetDirectories()) {   # erişilemeyen klasör hata atar: emin olunamıyorsa geri yazma yapılmaz
            if (-not ($c.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $patrolSkip -notcontains $c.Name) { $stack.Push($c); continue }
            $p = ''; foreach ($part in $c.FullName.Substring($dst.Length + 1) -split '\\') { $p = $(if ($p) { "$p\$part" } else { $part }); if (-not (Test-Path -LiteralPath (Join-Path $src $p))) { break } }
            Join-Path $dst $p; Join-Path $src $p } }   # /XD tam yolu kaynakta da eşleşmeli: kopyada aynı adla klasör varsa junction'ın içine yazmasın
    @($out | Select-Object -Unique)
}
# çalışma kopyasındaki yeni/değişen dosyaları projeye yazar; ASLA silmez (/MIR /PURGE yasak: kullanıcı kararı, 01.12).
# atlanan klasörler, junction'lar ve devriye dosyaları hedefte olduğu gibi kalır
function Sync-Tree([string]$from, [string]$to, [string[]]$exclude) {
    $prot = Get-Protected $from $to
    # /XO: devriye sürerken kullanıcının projede değiştirdiği (kopyadakinden yeni) dosya eski kopyayla ezilmesin
    $null = robocopy $from $to /E /XO /XJ /R:1 /W:1 /NJH /NJS /NFL /NDL /NP /XD @patrolSkip @exclude @prot /XF @patrolOut @gitLinks
    $LASTEXITCODE
}
# son VERDICT satırı tek başına OK olmalı (raporda alıntılanan "OK ya da REJECT" geçmez)
function Test-Verdict([string]$report) { $m = [regex]::Matches($report, '(?m)^\W*VERDICT:(.*)$'); $m.Count -gt 0 -and $m[$m.Count - 1].Groups[1].Value.Trim() -match '^OK\W*$' }
function Test-PatrolOn { $id = Get-Pref PatrolPid; [bool]($id -and (Get-Process -Id $id -ErrorAction SilentlyContinue | Where-Object ProcessName -eq 'powershell')) }
function Get-AccLabel([int]$a) { Split-Path (Get-AccDir $a) -Leaf }
# projenin ek argümanları devriyede: bağlayıcı/tarayıcı açan ve oturumu değiştirenler atılır (oturumu ve çıktı biçimini devriye yönetir)
function Get-PatrolArgs([string]$a) {
    $skip = 0   # atılan seçeneğin arkasından atılacak değer sayısı
    @(foreach ($m in [regex]::Matches($a, '(?:"[^"]*"|''[^'']*''|[^\s"''])+')) { $w = $m.Value; $o = ($w -split '=')[0]
        if ($skip -and $w -notlike '-*') { $skip--; continue }
        $skip = 0
        if ($o -ceq '--mcp-config') { if ($w -eq $o) { $skip = 99 } }
        elseif ($o -cin '--resume', '-r', '--session-id', '--output-format', '--input-format', '--settings', '--permission-mode') { if ($w -eq $o) { $skip = 1 } }
        elseif ($o -cnotin '--chrome', '--continue', '-c', '--fork-session') { $w } }) -join ' '
}
# boş döner = başarılı; yoksa hata metni. $sid verilirse oturum o kimlikle açılır, $resume ile kaldığı yerden sürer
function Invoke-PatrolClaude([string]$dir, [string]$prompt, [int]$acc, [string]$name, [string]$log, [int]$minutes, [string]$model, [string]$sid, [bool]$resume) {
    $in = "$log.prompt.txt"; [IO.File]::WriteAllText($in, $prompt, (New-Object Text.UTF8Encoding $false))
    $old = $env:CLAUDE_CONFIG_DIR; $env:CLAUDE_CONFIG_DIR = $(if ($acc) { Get-AccDir $acc } else { $null })
    # geçici dosyalar devriye klasöründe kalsın (testler %TEMP%'e yazıp klasör dışına taşıyordu)
    # TMPDIR: Git Bash mktemp TEMP'i değil bunu dinler. Playwright tarayıcısı gece gece yeniden inmesin diye kalıcı önbellekte
    $oldTmp = $env:TEMP, $env:TMP, $env:TMPDIR, $env:PLAYWRIGHT_BROWSERS_PATH; $env:TEMP = $env:TMP = $env:TMPDIR = (New-Item -ItemType Directory -Force (Join-Path (Split-Path $log) 'tmp')).FullName
    $env:PLAYWRIGHT_BROWSERS_PATH = Join-Path $patrolRoot '_onbellek\ms-playwright'
    $env:CLAUNCHPAD_GUARD_ROOT = $dir   # kanca yazma sınırını buradan alır (claude'un cd'sinden değil)
    $ln = Get-Launch $name; $set = @()
    foreach ($kv in $ln.Env -split '\r?\n') { if ($kv -match '^\s*([A-Za-z_]\w*)\s*=(.*)$') { $set += $Matches[1]; Set-Item "env:$($Matches[1])" $Matches[2].Trim() } }
    try {
        # gözetimsiz: izin sorusu yok. Çalışma klasörü kopya olduğu için orijinal yalnızca kontrol onaylarsa değişir
        # Start-Process .ps1 çalıştıramaz (npm kurulumu claude.ps1 verebilir): PATH'teki claude.exe/.cmd kullanılır
        $exe = $(if ($claudeExe -like '*.ps1') { (Get-Command claude -All -CommandType Application -ErrorAction SilentlyContinue | Where-Object Extension -in '.exe', '.cmd' | Sort-Object { $_.Extension -ne '.exe' } | Select-Object -First 1).Source } else { $claudeExe })
        # --strict-mcp-config: bağlayıcılar (posta, takvim, ödeme…) gözetimsiz çalışmada kapalı; kanca zaten mcp__* çağrısını da engeller
        $xa = Get-PatrolArgs $ln.Args; $ses = $(if ($sid) { "$(if ($resume) { '--resume' } else { '--session-id' }) $sid " })
        $pr = Start-Process $exe -ErrorAction Stop -ArgumentList "-p --dangerously-skip-permissions --strict-mcp-config --no-chrome --output-format json --settings `"$guardSet`" $ses$(if ($model -and $xa -notmatch '--model') { "--model $model " })$xa" -WorkingDirectory $dir -WindowStyle Hidden -PassThru `
            -RedirectStandardInput $in -RedirectStandardOutput $log -RedirectStandardError "$log.err.txt"
        $null = $pr.Handle   # tutulmazsa ExitCode boş döner
        $end = (Get-Date).AddMinutes($minutes)
        while (-not $pr.WaitForExit(5000)) {
            $why = $(if ($halt = Test-PatrolHalt) { $halt } elseif ((Get-Date) -gt $end) { "timeout ($minutes min)" })
            if ($why) { & taskkill.exe /T /F /PID $pr.Id *> $null; return $why }
        }
        # API hatasında (limit gibi) sonuç JSON'unda is_error doğru olur, subtype "success" kalabilir
        $j = $null; try { $j = [IO.File]::ReadAllText($log) | ConvertFrom-Json } catch { }
        if ($j.is_error) { return $(if ($j.result) { [string]$j.result } else { "exit $($pr.ExitCode): $($j.subtype)" }) }
        if ($pr.ExitCode) { return "exit $($pr.ExitCode): $((Get-Content -LiteralPath "$log.err.txt", $log -Tail 3 -Encoding UTF8 -ErrorAction SilentlyContinue) -join ' ')" }
    } finally { $env:CLAUDE_CONFIG_DIR = $old; $env:TEMP, $env:TMP, $env:TMPDIR, $env:PLAYWRIGHT_BROWSERS_PATH = $oldTmp; Remove-Item env:CLAUNCHPAD_GUARD_ROOT -ErrorAction SilentlyContinue; foreach ($n in $set) { Remove-Item "env:$n" -ErrorAction SilentlyContinue } }
}
# limit dolunca o hesabı bu devriye boyunca bırakıp sıradaki hesapla aynı adımı tekrarlar.
# yalnızca çalışma kopyasının geçmişi diğer hesaba kopyalanır: projenin kısayolu, hesabı ve geçmişi değişmez
# hesap sırası: PatrolAccs (ör. "1,0" = önce claude-2, sonra claude-1); yoksa ek hesaplar önce, ana hesap (~\.claude) en son
function Get-PatrolAccs { $v = [string](Get-Pref PatrolAccs); if ($v) { $v -split ',' | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ } } else { @(Get-Accs | Where-Object { $_ }) + 0 } }
# model: önceliğe göre (yüksek opus, orta sonnet, düşük haiku); kontrol adımı sonnet; projenin kendi --model ayarı varsa o geçerli
$patrolModel = @{ f = 'opus'; h = 'opus'; m = 'sonnet'; l = 'haiku' }
$patrolTime  = @{ f = 480; h = 240; m = 120; l = 45 }   # dakika: yüksek öncelikte daha uzun çalışır
# tüm hesaplar dolunca durmaz: mesajdaki sıfırlanma saatine kadar bekler (bilgisayar uyumaz), sonra aynı adımı yeniden dener.
# saat okunamazsa 60 dk bekler; adım başına 3 bekleyişten ya da 12 saatten uzun bekleme gerekirse (ör. haftalık limit) devriye biter
function Invoke-PatrolStep($it, [string]$work, [string]$prompt, [string]$log, [int]$minutes, [string]$model, [string]$wrap) {
    # kesilen iş baştan başlamaz: her hesabın oturumu --resume ile sürer. $left yalnızca çalışılan süreyi sayar, beklemeyi değil
    $sess = @{}; $left = [timespan]::FromMinutes($minutes); $soft = $lost = 0
    $closing = $false   # süre doldu: yapılanlar çöpe gitmesin, aynı oturumdan kısa kapanış ve rapor istenir (kontrol adımı yine karar verir)
    for ($wait = 0; ; $wait++) {
        foreach ($a in @($(if ($null -ne $onlyAcc) { $onlyAcc } else { Get-PatrolAccs }))) {
            if ($spent[$a]) { continue }
            if (-not $sess[$a]) { Copy-ClaudeHistory $it.Dir $work (Get-AccDir $it.Acc) (Get-AccDir $a) }
            $script:usedAcc = $a
            while ($true) {
                $old = [bool]$sess[$a]; if (-not $old) { $sess[$a] = [guid]::NewGuid().ToString() }
                $t0 = Get-Date
                $ask = $(if ($closing) { if ($old) { $wrap } else { "$prompt`n`n$wrap" } } elseif ($old) { "$($L.pResume)`n`n$prompt" } else { $prompt })
                $err = [string](Invoke-PatrolClaude $work $ask $a $it.Name $log $(if ($closing) { 15 } else { [Math]::Max(1, [Math]::Ceiling($left.TotalMinutes)) }) $model $sess[$a] $old)
                if ($wrap -and -not $closing -and $err -like 'timeout*') { $closing = $true; $soft = 0; continue }
                $left -= (Get-Date) - $t0
                if ($old -and $err -match 'No conversation found' -and ++$lost -le 2) { $sess.Remove($a); continue }
                if ((Get-FailKind $err) -ne 'soft' -or ++$soft -gt 4) { break }
                $till = (Get-Date).AddSeconds($softWait * $soft)
                while ((Get-Date) -lt $till) { if ($halt = Test-PatrolHalt) { return $halt }; Start-Sleep -Seconds 5 }
            }
            if ((Get-FailKind $err) -ne 'limit') {
                $k = "$($it.Acc)>$a"   # aynı hesap geçişi gece boyunca bir kez yazılır
                if ($a -ne $it.Acc -and -not $accNoted[$k]) { $accNoted[$k] = $true; Add-Issue $it.Name ($L.pAccSw -f (Get-AccLabel $it.Acc), (Get-AccLabel $a)) }
                return $err
            }
            $spent[$a] = [string]$err; Add-Issue $it.Name "$(Get-AccLabel $a): $err"
        }
        $until = Get-ResetTime @($spent.Values); if (-not $until) { $until = (Get-Date).AddMinutes(60) }
        $until = $until.AddMinutes(2)
        if ($wait -ge 3 -or $until -gt (Get-Date).AddHours(12)) { $script:allSpent = $true; return $L.pAllSpent }
        $msg = $L.pWait -f $until.ToString('HH:mm'); $prev = $(if ($jobState) { $jobState.Phase } else { Get-Pref PatrolNow })
        Add-Issue $it.Name $msg; Write-Host "  $msg" -ForegroundColor Yellow; Set-PatrolPhase $msg $true
        while ((Get-Date) -lt $until) { if ($halt = Test-PatrolHalt) { return $halt }; Start-Sleep -Seconds 20 }
        Set-PatrolPhase $prev; $script:spent = @{}
    }
}
# son 5 devriyede bu projenin durumu (briefing'deki "## ad" altındaki kalın satır) ve raporu; prompt'a hazır yol verir
function Get-PrevPatrols([string]$name, [string]$safe, [string]$run) {
    Get-ChildItem -LiteralPath $patrolRoot -Directory | Where-Object { $_.FullName -ne $run -and $_.Name -match '^\d{4}-\d\d-\d\d_\d{4}$' } | Sort-Object Name -Descending | Select-Object -First 5 | ForEach-Object {
        $b = [string](Get-Content -LiteralPath (Join-Path $_.FullName 'SABAH-BRIEFING.md') -Raw -Encoding UTF8 -ErrorAction SilentlyContinue)
        $m = [regex]::Match($b, "(?m)^## $([regex]::Escape($name))\r?\n\*\*(.+?)\*\*")
        $r = Join-Path $_.FullName "$safe\DEVRIYE-RAPOR.md"   # işlenmişse calisma silinir, rapor buraya alınır
        if (-not (Test-Path -LiteralPath $r)) { $r = Join-Path $_.FullName "$safe\calisma\DEVRIYE-RAPOR.md" }
        if (-not (Test-Path -LiteralPath $r)) { $r = Join-Path $_.FullName "$safe-DEVRIYE-RAPOR.md" }; $hasR = Test-Path -LiteralPath $r   # eski kayıt temizlenmişse (Remove-OldPatrols)
        if ($m.Success -or $hasR) { "$($_.Name): $(if ($m.Success) { $m.Groups[1].Value } else { '?' })$(if ($hasR) { " ($r)" })" } }
}
# projenin eski devriye kayıtlarından yalnızca en yeni ($patrolKeep - 1) tanesi kalır; yeni açılanla birlikte $patrolKeep olur (kullanıcı kararı, 01.12).
# yalnızca devriye klasöründeki <tarih>\<proje> alt klasörü silinir; proje, briefing ve SORUNLAR.md'ye dokunulmaz.
# o gecenin raporu kalır (kullanıcı kararı, 07.12): DEVRIYE-RAPOR.md/SORUNLAR.md önce <tarih>\<proje>-<dosya> olarak dışarı alınır
# rmdir junction'ın içine girmez (Remove-Item -Recurse PS 5.1'de girebilir)
$patrolKeep = 2
function Remove-OldPatrols([string]$safe, [string]$run, [string]$root = $patrolRoot) {
    Get-ChildItem -LiteralPath $root -Directory | Where-Object { $_.FullName -ne $run -and $_.Name -match '^\d{4}-\d\d-\d\d_\d{4}$' -and $safe -and (Test-Path -LiteralPath (Join-Path $_.FullName $safe)) } |
        Sort-Object Name -Descending | Select-Object -Skip ($patrolKeep - 1) | ForEach-Object { $d = Join-Path $_.FullName $safe
            # işlenmişse rapor <proje>\ altında, işlenmemişse <proje>\calisma\ altında
            foreach ($o in $patrolOut) { $r = @("$d\$o", "$d\calisma\$o") | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
                if ($r) { Copy-Item -LiteralPath $r (Join-Path $_.FullName "$safe-$o") -Force } }
            cmd /c rmdir /s /q "$d" }
}
# paralel devriyede süreçler aynı anda yazabilir (ya da dosya açık olabilir): kilitliyse kısa süre yeniden dene
function Add-Text([string]$file, [string]$text) {
    for ($n = 0; ; $n++) { try { [IO.File]::AppendAllText($file, $text, (New-Object Text.UTF8Encoding $false)); return } catch { if ($n -ge 20) { throw }; Start-Sleep -Milliseconds 100 } }
}
function Add-Issue([string]$name, [string]$text) { Add-Text (Join-Path $patrolRoot 'SORUNLAR.md') "`r`n## $(Get-Date -Format 'yyyy-MM-dd HH:mm') · $name`r`n$($text.Trim())`r`n" }
# yarım dosya okunmasın: önce yanına yaz, sonra yerine koy
function Save-Json([string]$p, $o) {
    $tmp = "$p.$PID.yeni"; [IO.File]::WriteAllText($tmp, ($o | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
    for ($n = 0; ; $n++) { try { if ([IO.File]::Exists($p)) { [IO.File]::Replace($tmp, $p, [NullString]::Value) } else { [IO.File]::Move($tmp, $p) }; return } catch { if ($n -ge 20) { throw }; Start-Sleep -Milliseconds 100 } }
}
function Read-Json([string]$p) { for ($n = 0; $n -lt 10; $n++) { if (-not [IO.File]::Exists($p)) { return }; try { return ([IO.File]::ReadAllText($p) | ConvertFrom-Json) } catch { Start-Sleep -Milliseconds 100 } } }
# şu anki aşama: sıralı devriyede panelin düğmesinde, paralelde projenin kendi durum dosyasında ($jobState). $limited: hesap doldu, zamanlayıcı ona yeni iş vermesin
function Set-PatrolPhase([string]$phase, [bool]$limited) {
    if (-not $jobState) { Set-Pref PatrolNow $phase; return }
    $jobState.Phase = $phase; $jobState.Limited = $limited; Save-Json $jobStateFile $jobState
}
# projenin devriye klasörünün adı; aynı adlı projelerde Get-PatrolItems ayrı bir ad (Safe) verir
function Get-PatrolSafe($it) { if ($it.Safe) { $it.Safe } else { $it.Name -replace '[\\/:*?"<>|]', '' } }
$diskMutex = 'Local\ClaunchpadDevriyeDisk'
function Enter-PatrolDisk {
    $m = New-Object Threading.Mutex $false, $diskMutex
    while ($true) {
        try { if ($m.WaitOne(2000)) { return $m } } catch { if ($_.Exception.GetBaseException() -is [Threading.AbandonedMutexException]) { return $m }; throw }   # önceki sahibi yarıda ölmüş: sıra bize geçti
        if ($why = Test-PatrolHalt) { $m.Dispose(); throw $why }
    }
}
function Exit-PatrolDisk($m) { if ($m) { $m.ReleaseMutex(); $m.Dispose() } }
# devriye durmalı mı: kullanıcı durdurdu ya da (paralelde) zamanlayıcı süreci artık yok. Durmayacaksa boş döner
function Test-PatrolOrphan { if ($jobParent) { $p = Get-Process -Id $jobParent.Id -ErrorAction SilentlyContinue; -not $p -or "$($p.StartTime.Ticks)" -ne $jobParent.Start } else { $false } }
function Test-PatrolHalt { if (Get-Pref PatrolStop) { $L.pStopped } elseif (Test-PatrolOrphan) { $L.pOrphan } }
# tek projenin devriyesi: yedek, kopya, çalışma, kontrol, geri yazma. Kind: done | held | error | empty | partial (yazma yarıda kaldı)
function Invoke-PatrolProject($it, [string]$run) {
    $safe = Get-PatrolSafe $it; $bak = Join-Path $run "$safe\onceki"; $work = Join-Path $run "$safe\calisma"; $log = Join-Path $run "$safe\claude"
    Write-Host "[$(Get-Date -Format HH:mm)] $($it.Name)" -ForegroundColor Cyan
    $report = $issues = $who = ''; $kind = 'error'; $gitEnv = $bakLinks = @(); $writing = $false; $mx = $null
    $status = try {
        if (-not (Get-ChildItem -LiteralPath $it.Dir -Force | Where-Object Name -ne '.git' | Select-Object -First 1)) { $kind = 'empty'; $L.pEmpty } else {
        Remove-OldPatrols $safe $run   # yer kontrolünden önce: eski kopyaların yeri yeni yedeğe kalsın
        # yedek + çalışma kopyası için yer yoksa hiç başlama: yarım yedekle devriye olmaz
        # paralelde sırayla: hepsi aynı boş yeri kendine sayıp diski birlikte doldurmasın
        $mx = Enter-PatrolDisk
        $sz = Get-TreeBytes $it.Dir; foreach ($x in Get-Extras $it.Name $it.Dir) { if (Test-Path -LiteralPath $x -PathType Container) { $sz += Get-TreeBytes $x } }
        $free = (Get-PSDrive (Split-Path $patrolRoot -Qualifier).TrimEnd(':')).Free
        if ($free -lt 2 * $sz + 5GB) { throw ($L.pNoSpace -f [math]::Round($sz / 1GB, 1), [math]::Round($free / 1GB, 1)) }
        Copy-Tree $it.Dir $bak
        # ek klasörler yedeğin içine, oradan çalışma kopyasına: kontrol adımı hepsini birlikte karşılaştırır
        $n = 0; $extras = @(foreach ($x in Get-Extras $it.Name $it.Dir) {
            if (-not (Test-Path -LiteralPath $x -PathType Container)) { Add-Issue $it.Name ($L.noDir -f $x); continue }
            $n++; $sub = "$extraDir\$n-$(Split-Path $x -Leaf)"; Copy-Tree $x (Join-Path $bak $sub); [pscustomobject]@{ Src = $x; Sub = $sub } })
        Copy-Tree $bak $work; Exit-PatrolDisk $mx; $mx = $null
        $links = @(Repair-GitLinks $work (@(@{ From = $it.Dir; To = $work }) + @($extras | ForEach-Object { @{ From = $_.Src; To = (Join-Path $work $_.Sub) } })))
        # yedekte de: kontrol adımı orada git çalıştırırsa asıl depoya yazmasın; devriye bitince eski haline döner (yarıda ölürse metinler bu dosyada)
        $bakLinks = @(Repair-GitLinks $bak (@(@{ From = $it.Dir; To = $bak }) + @($extras | ForEach-Object { @{ From = $_.Src; To = (Join-Path $bak $_.Sub) } })))
        if ($bakLinks) { Save-Json (Join-Path $run "$safe\git-baglantilari.json") $bakLinks }
        foreach ($g in $links) { if ($g.Cut) { Add-Issue $it.Name ($L.pGitCut -f $g.Rel) } }
        # git kimliği tanımlı değilse son commit'in yazarı, yalnızca bu devriyenin ortamında (git ayarı değişmez; yoksa her commit düşüyor)
        if ((Test-Path -LiteralPath "$work\.git") -and (Get-Command git -ErrorAction SilentlyContinue) -and -not (git -C $work config user.email)) {
            $enc = [Console]::OutputEncoding; try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
            $au = @(git -C $work log -1 '--format=%an%n%ae' 2>$null); try { [Console]::OutputEncoding = $enc } catch { }
            if ($au.Count -eq 2) { foreach ($r in 'AUTHOR', 'COMMITTER') { Set-Item "env:GIT_${r}_NAME" $au[0]; Set-Item "env:GIT_${r}_EMAIL" $au[1]; $gitEnv += "GIT_${r}_NAME", "GIT_${r}_EMAIL" } } }
        # kanca: orijinal proje ve ek klasörleri komut satırında geçemez (devriye klasörünü de kapsayan üst klasörler hariç)
        $env:CLAUNCHPAD_GUARD_DENY = (@($it.Dir) + @($extras | ForEach-Object Src) | Where-Object { -not "$patrolRoot\".StartsWith("$($_.TrimEnd('\'))\", 'OrdinalIgnoreCase') }) -join '|'
        $pr = Get-Prio $it.Name
        $prev = @(Get-PrevPatrols $it.Name $safe $run)
        $prompt = ($L.pPrompt -f $it.Dir, $patrolRoot, $safe) + ' ' + $L["p_$pr"] + ' ' + $L.pRules + ' ' + $L.pApply + ' ' +
            $(if ($prev) { $L.pPrev -f ($prev -join '; ') } else { $L.pNoPrev }) +
            $(if ($extras) { ' ' + ($L.pExtra -f $extraDir, (($extras | ForEach-Object { "$($_.Sub) = $($_.Src)" }) -join '; ')) }) +
            $(if ($it.Self) { ' ' + ($L.pSelf -f (Join-Path $patrolRoot 'SORUNLAR.md')) }) +
            $(if ($jobState) { ' ' + ($L.pPar -f $jobState.Port, ($jobState.Port + 19)) })
        $model = $(if ($it.Self) { 'opus' } else { $patrolModel[$pr] })
        $script:usedAcc = -1; $err = Invoke-PatrolStep $it $work $prompt "$log-1.txt" $patrolTime[$pr] $model $L.pWrap
        $who = $model + $(if ($usedAcc -ge 0) { " · $(Get-AccLabel $usedAcc)" })
        # onayı yalnız kontrol adımı verebilir: rapordaki önceki VERDICT satırları (işi yapanın yazdığı ya da eskiden kalan) sayılmasın
        $rf = Join-Path $work 'DEVRIYE-RAPOR.md'
        if (-not $err -and (Test-Path -LiteralPath $rf)) { $txt = [IO.File]::ReadAllText($rf); $new = $txt -replace '(?m)^(\W*)VERDICT:', "`$1($($L.pOldV)) VERDICT:"; if ($new -cne $txt) { [IO.File]::WriteAllText($rf, $new, (New-Object Text.UTF8Encoding $false)) } }
        if (-not $err) { $err = Invoke-PatrolStep $it $work ($L.pVerify -f $it.Dir, $bak) "$log-2.txt" 60 'sonnet' }
        $report = [string](Get-Content -LiteralPath (Join-Path $work 'DEVRIYE-RAPOR.md') -Raw -Encoding UTF8 -ErrorAction SilentlyContinue)
        $issues = [string](Get-Content -LiteralPath (Join-Path $work 'DEVRIYE-SORUNLAR.md') -Raw -Encoding UTF8 -ErrorAction SilentlyContinue)
        if ($err) { $L.pFail -f "$err · $($L.pNotApplied -f $work)" }
        elseif (-not (Test-Verdict $report)) { $kind = 'held'; $L.pHeld -f $work }
        elseif ($clash = @(Get-PatrolClash $it.Dir $bak $work) + @($extras | ForEach-Object { Get-PatrolClash $_.Src (Join-Path $bak $_.Sub) (Join-Path $work $_.Sub) })) {
            $kind = 'held'; $L.pClash -f (($clash | Select-Object -First 3) -join ', '), $work }
        else {
            # yolu kopyaya çevrilmiş git config'leri eski haline döner: projeye kopyanın yolu yazılmasın (.git/gitdir dosyalarını Sync-Tree zaten atlar)
            Restore-GitLinks $work @($links | Where-Object { (Split-Path $_.Rel -Leaf) -notin $gitLinks })
            if (Test-PatrolOrphan) { throw "$($L.pOrphan) · $($L.pNotApplied -f $work)" }
            $free = $(try { (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($it.Dir))).AvailableFreeSpace } catch { $null })   # ağ yolunda okunamaz
            if ($null -ne $free -and $free -lt 1GB) { throw ($L.pNoSpace -f [math]::Round($sz / 1GB, 1), [math]::Round($free / 1GB, 1)) }
            if ($jobState) { $jobState.Writing = $true; Save-Json $jobStateFile $jobState }; $writing = $true
            $rc = Sync-Tree $work $it.Dir @((Join-Path $work $extraDir))
            foreach ($x in $extras) { $rc = [Math]::Max($rc, (Sync-Tree (Join-Path $work $x.Sub) $x.Src @())) }
            if ($rc -ge 8) { throw "robocopy $rc" } else {
                $writing = $false; $kind = 'done'; if ($jobState) { $jobState.Wrote = $true; try { Save-Json $jobStateFile $jobState } catch { } }
                # işlendi: calisma artık projenin aynısı, ikinci kopya tutulmaz; raporlar proje klasörüne alınır (yedek onceki'de kalır)
                foreach ($o in $patrolOut) { $s = Join-Path $work $o; if (Test-Path -LiteralPath $s) { Copy-Item -LiteralPath $s (Join-Path $run $safe) -ErrorAction SilentlyContinue } }
                cmd /c rmdir /s /q "$work"
                $L.pDone -f $bak }
        } }
    } catch { if ($writing) { $kind = 'partial'; $L.pPart -f $_.Exception.Message, $bak, $work } else { $kind = 'error'; $L.pFail -f $_.Exception.Message } }
    Exit-PatrolDisk $mx
    try { Restore-GitLinks $bak $bakLinks } catch { Add-Issue $it.Name "git: $($_.Exception.Message) ($run\$safe\git-baglantilari.json)" }
    foreach ($n in @('CLAUNCHPAD_GUARD_DENY') + $gitEnv) { Remove-Item "env:$n" -ErrorAction SilentlyContinue }
    # Claude'un arka planda bıraktığı sunucu/tarayıcılar (04.12: astro, workerd, chrome saatlerce açık kaldı) bu projenin klasöründen çalışıyorsa kapatılır
    $mine = "$run\$safe\"
    Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { "$($_.CommandLine) $($_.ExecutablePath)".IndexOf($mine, [StringComparison]::OrdinalIgnoreCase) -ge 0 } |
        ForEach-Object { & taskkill.exe /T /F /PID $_.ProcessId *> $null }
    # devriyenin kendi geçici klasörü (testler, indirilenler): projeyle ilgisi yok, gece gece GB'larca birikiyordu
    $tmp = Join-Path $run "$safe\tmp"; if (Test-Path -LiteralPath $tmp) { cmd /c rmdir /s /q "$tmp" 2>$null }
    Write-Host "  $status  ($who)"
    if ($issues -match '\S') { Add-Issue $it.Name $issues }
    if ($kind -in 'error', 'partial') { Add-Issue $it.Name $status }
    [pscustomobject]@{ Kind = $kind; Status = [string]$status; Who = $who; Report = $report; Issues = $issues }
}
# briefing'e bir projenin bölümü ("## ad" + kalın durum satırını Get-PrevPatrols okur)
function Add-Brief([string]$brief, [string]$name, $r) {
    Add-Text $brief ("`r`n---`r`n## $name`r`n**$($r.Status)**  ·  $($r.Who)`r`n`r`n$($r.Report)`r`n" + $(if ($r.Issues -match '\S') { "`r`n### $($L.pIssues)`r`n$($r.Issues)`r`n" }))
}
# ---------- paralel devriye (kapalı ayar) ----------
# PatrolParallel (2-5) verilirse projeler aynı anda çalışır; ayar yoksa eskisi gibi sırayla. PatrolPerAcc: hesap başına en çok iş (2).
# PatrolUntil ("07:30"): bu saatten sonra yeni proje başlatılmaz (sabah kullanımı kalsın).
# her proje ayrı süreç: CLAUDE_CONFIG_DIR, TEMP ve kanca değişkenleri süreç geneli. Proje kendi hesabında kalır, dolunca sıfırlanmayı bekler
function Get-PatrolMax { [Math]::Max(1, [Math]::Min(5, [int]([string](Get-Pref PatrolParallel) -replace '\D'))) }
# başlatılacak işler. State: wait | run | başka (bitti); $busy: limiti dolu hesaplar; Last: ötekilerin hepsi bitince (Claunchpad'in kendisi)
function Select-PatrolJobs($jobs, [int]$max, [int]$perAcc, [int[]]$busy) {
    $on = [Collections.ArrayList]@($jobs | Where-Object State -eq 'run')
    $nest = { param($a, $b) $a = "$($a.TrimEnd('\'))\"; $b = "$($b.TrimEnd('\'))\"; $a.StartsWith($b, 'OrdinalIgnoreCase') -or $b.StartsWith($a, 'OrdinalIgnoreCase') }
    foreach ($j in $jobs) {
        if ($on.Count -ge $max) { break }
        if ($j.State -ne 'wait' -or $busy -contains $j.Acc -or @($on | Where-Object Acc -eq $j.Acc).Count -ge $perAcc) { continue }
        if ($j.Last -and @($jobs | Where-Object { -not $_.Last -and $_.State -in 'wait', 'run' })) { continue }
        # aynı klasöre iki geri yazma çakışır (ek klasörler de geri yazılır)
        $mine = @($j.Dir) + @($j.Extras | Where-Object { $_ })
        if (@($on | Where-Object { foreach ($a in @($_.Dir) + @($_.Extras | Where-Object { $_ })) { foreach ($b in $mine) { if (& $nest $a $b) { $true } } } })) { continue }
        $null = $on.Add($j); $j
    }
}
function ConvertTo-PatrolHtml([string]$md) {
    $o = New-Object Text.StringBuilder; $ul = $pre = $false
    foreach ($l in $md -split '\r?\n') {
        $e = [Net.WebUtility]::HtmlEncode($l)
        if ($e -match '^\s*```') { if ($ul) { [void]$o.Append('</ul>'); $ul = $false }; [void]$o.Append($(if ($pre) { '</pre>' } else { '<pre>' })); $pre = -not $pre; continue }
        if ($pre) { [void]$o.Append("$e`n"); continue }
        $e = $e -replace '`([^`]+)`', '<code>$1</code>' -replace '\*\*(.+?)\*\*', '<b>$1</b>' -replace '\[([^\]]+)\]\((https?://[^)\s]+)\)', '<a href="$2">$1</a>'
        if ($e -match '^\s*(?:[-*]|\d+[.)])\s+(.*)') { if (-not $ul) { [void]$o.Append('<ul>'); $ul = $true }; [void]$o.Append("<li>$($Matches[1])</li>"); continue }
        if ($ul) { [void]$o.Append('</ul>'); $ul = $false }
        if ($e -match '^#{1,6}\s+(.*)') { [void]$o.Append("<h3>$($Matches[1])</h3>") } elseif ($e.Trim()) { [void]$o.Append("<p>$e</p>") }
    }
    if ($ul) { [void]$o.Append('</ul>') }; if ($pre) { [void]$o.Append('</pre>') }; $o.ToString()
}
# canlı briefing: bütün projeler tek sayfada; devriye sürerken dakikada bir kendini yeniler
function Write-PatrolHtml($jobs, [string]$path, [bool]$live) {
    $names = $L.pStates -split '\|'; $keys = 'wait', 'run', 'done', 'held', 'error', 'empty', 'skip', 'partial'; $enc = { param($s) [Net.WebUtility]::HtmlEncode([string]$s) }; $c = $L.pCols -split '\|'
    $rowsH = foreach ($j in $jobs) { "<tr><td>$(if ($j.Report) { "<a href='#p$($j.Id)'>$(& $enc $j.Name)</a>" } else { & $enc $j.Name })</td><td class='$($j.State)'>$($names[$keys.IndexOf($j.State)])</td><td>$(& $enc $(if ($j.State -eq 'run') { $j.Phase } else { $j.Status }))</td></tr>" }
    $secs = foreach ($j in $jobs) { if ($j.State -in 'wait', 'run', 'skip', 'empty') { continue }
        "<section id='p$($j.Id)'><h2>$(& $enc $j.Name)</h2><p><b class='$($j.State)'>$($names[$keys.IndexOf($j.State)])</b> · $(& $enc $j.Who)</p>$(if ($j.Report) { ConvertTo-PatrolHtml $j.Report } else { "<p>$($L.pNoRep)</p>" })$(if ($j.Issues -match '\S') { "<h3>$($L.pIssues)</h3>$(ConvertTo-PatrolHtml $j.Issues)" })</section>" }
    $sum = (@(foreach ($k in $keys) { $n = @($jobs | Where-Object State -eq $k).Count; if ($n) { "$($names[$keys.IndexOf($k)]): $n" } }) -join ' · ')
    $css = "body{font:16px/1.55 'Segoe UI',sans-serif;background:#161619;color:#ececf0;max-width:980px;margin:32px auto;padding:0 20px}a{color:#f0906a}table{border-collapse:collapse;width:100%;font-size:14px}td,th{text-align:left;padding:7px 10px;border-bottom:1px solid #2a2a30;vertical-align:top;overflow-wrap:anywhere}td:first-child,td:nth-child(2){min-width:110px}section{border-top:1px solid #45454e;margin-top:34px}p,li{overflow-wrap:anywhere}code,pre{background:#25252a;padding:1px 5px;border-radius:4px;word-break:break-all}pre{padding:12px;white-space:pre-wrap}.done{color:#8fcf9b}.held{color:#e8c268}.error,.partial{color:#ee8d80}.run{color:#8bbcf0}.wait,.skip,.empty{color:#a5a5b0}"
    $h = "<!DOCTYPE html><html lang='$lang'><meta charset='utf-8'><meta name='viewport' content='width=device-width'>$(if ($live) { "<meta http-equiv='refresh' content='60'>" })<title>$($L.pBrief)</title><style>$css</style><h1>$($L.pBrief)</h1><p>$($L.pUpd -f (Get-Date -Format 'yyyy-MM-dd HH:mm')) · $sum</p><table><tr>$(-join ($c | ForEach-Object { "<th scope='col'>$_</th>" }))</tr>$(-join $rowsH)</table>$(-join $secs)</html>"
    try { [IO.File]::WriteAllText($path, $h, (New-Object Text.UTF8Encoding $false)) } catch { }   # tarayıcı o an okuyorsa sonraki turda yazılır
}
# tek projenin süreci (panel.ps1 -PatrolJob <dosya>)
function Invoke-PatrolJob([string]$file) {
    $job = Read-Json $file; $script:patrolRoot = $job.Root; $script:guardSet = $job.Guard; $script:onlyAcc = [int]$job.Item.Acc; $script:jobParent = $job.Parent
    $script:spent = @{}; $script:accNoted = @{}; $script:allSpent = $false; $script:jobStateFile = $job.StateFile
    $script:jobState = [ordered]@{ Phase = $L.pStates.Split('|')[1]; Limited = $false; Dead = $false; Done = $false; Port = [int]$job.Port }
    Save-Json $jobStateFile $jobState
    $r = Invoke-PatrolProject $job.Item $job.Run
    foreach ($k in 'Kind', 'Status', 'Who', 'Report', 'Issues') { $jobState[$k] = [string]$r.$k }
    $jobState.Limited = $false; $jobState.Dead = [bool]$allSpent; $jobState.Done = $true; Save-Json $jobStateFile $jobState
}
# süreci biten işin sonucunu alır, briefing'e yazar; hesabı tümden dolduysa $true döner
function Complete-PatrolJob($j, [string]$run) {
    $d = Read-Json $j.StateFile; $sd = Join-Path $run (Get-PatrolSafe $(if ($j.Item) { $j.Item } else { $j }))
    if ($d.Done) { $j.State = $d.Kind; foreach ($k in 'Status', 'Who', 'Report', 'Issues') { $j.$k = [string]$d.$k } }
    elseif ($d.Wrote) { $j.State = 'done'; $j.Status = $L.pDone -f "$sd\onceki" }   # yazma bitmişti, temizlikte kapandı
    else {
        if ($d.Writing) { $j.State = 'partial'; $j.Status = $L.pPart -f $L.pDied, "$sd\onceki", "$sd\calisma" } else { $j.State = 'error'; $j.Status = $L.pDied }
        Add-Issue $j.Name $j.Status }
    Add-Brief (Join-Path $run 'SABAH-BRIEFING.md') $j.Name $j
    [bool]$d.Dead
}
$stopWait = 60   # sn
# zamanlayıcı: bitenleri toplar, sınırlar içinde yenilerini başlatır, briefing'i günceller; briefing sayfasının yolunu döndürür
function Start-ParallelPatrol($items, [string]$run, [int]$max, [int]$perAcc, $until) {
    $dir = Join-Path $run '_isler'; $null = New-Item -ItemType Directory -Force $dir; $html = Join-Path $run 'SABAH-BRIEFING.html'; $md = Join-Path $run 'SABAH-BRIEFING.md'
    $n = 0; $jobs = @(foreach ($it in $items) { $n++
        [pscustomobject]@{ Id = $n; Name = $it.Name; Dir = $it.Dir; Extras = @(Get-Extras $it.Name $it.Dir); Acc = [int]$it.Acc; Last = [bool]$it.Self; State = 'wait'; Item = $it; Proc = $null; Slot = -1; StateFile = "$dir\$n.durum.json"; Limited = $false; Phase = ''; Status = ''; Who = ''; Report = ''; Issues = '' } })
    $dead = @(); $wrote = [datetime]::MinValue; $lastStart = [datetime]::MinValue
    $me = @{ Id = $PID; Start = "$((Get-Process -Id $PID).StartTime.Ticks)" }   # iş süreci bunu izler: zamanlayıcı kapanırsa o da durur
    $clean = $false
    try { while ($true) {
        $new = $false
        foreach ($j in $jobs) { if ($j.State -ne 'run') { continue }
            $gone = $j.Proc.HasExited; $d = Read-Json $j.StateFile   # önce çıkışa bak: arada yazılan son durum kaçmasın
            if ($d) { $j.Phase = [string]$d.Phase; $j.Limited = [bool]$d.Limited }
            if (-not $gone) { continue }
            if (Complete-PatrolJob $j $run) { $dead += $j.Acc }; $new = $true }
        foreach ($j in $jobs) { if ($j.State -eq 'wait' -and $dead -contains $j.Acc) { $j.State = 'skip'; $j.Status = $L.pAccFull -f (Get-AccLabel $j.Acc); $new = $true } }
        $on = @($jobs | Where-Object State -eq 'run')
        $halt = $(if (Get-Pref PatrolStop) { $L.pStopped } elseif ($until -and (Get-Date) -ge $until) { $L.pLate -f $until.ToString('HH:mm') })
        if (-not $on -and ($halt -or -not @($jobs | Where-Object State -eq 'wait'))) { break }
        # aralıklı başlat (hepsi birden başlayınca sunucu yeni oturumları reddedebiliyor); bellek azsa çalışanların bitmesini bekle
        if (-not $halt -and ((Get-Date) - $lastStart).TotalSeconds -ge 4) {
            $j = Select-PatrolJobs $jobs $max $perAcc @($dead + @($on | Where-Object Limited | ForEach-Object Acc)) | Select-Object -First 1
            if ($j -and (-not $on -or (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory -gt 3MB)) {   # KB cinsinden: 3 GB
                $j.Slot = 0..($max - 1) | Where-Object { $s = $_; -not @($on | Where-Object Slot -eq $s) } | Select-Object -First 1
                $lastStart = Get-Date; $new = $true
                try {
                Save-Json "$dir\$($j.Id).json" @{ Item = $j.Item; Run = $run; Root = $patrolRoot; Guard = $guardSet; StateFile = $j.StateFile; Port = 4100 + 20 * $j.Slot; Parent = $me }
                $j.Proc = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'panel.ps1')`" -PatrolJob `"$dir\$($j.Id).json`""
                $null = $j.Proc.Handle; $j.State = 'run'; $j.Phase = '…'; $on += $j
                } catch { $j.State = 'error'; $j.Status = $L.pFail -f $_.Exception.Message; Add-Issue $j.Name $j.Status; Add-Brief $md $j.Name $j } } }
        Set-Pref PatrolNow "$(@($jobs | Where-Object State -notin 'wait', 'run').Count)/$($jobs.Count) · $(($on | ForEach-Object Name) -join ', ')"
        if ($new -or ((Get-Date) - $wrote).TotalSeconds -ge 30) { Write-PatrolHtml $jobs $html $true; $wrote = Get-Date }
        Start-Sleep -Seconds 1
    }; $clean = $true } finally {
        # buraya çalışan iş varken gelindiyse zamanlayıcı düşmüştür (ya da Ctrl+C): işlere dur denir, projeye yazan bitirsin diye beklenir, kalan kapatılır
        $live = @($jobs | Where-Object { $_.Proc -and -not $_.Proc.HasExited })
        if ($live) { Set-Pref PatrolStop 1; $t0 = Get-Date
            foreach ($j in $live) {
                while (-not $j.Proc.WaitForExit(500)) { $s = ((Get-Date) - $t0).TotalSeconds; if ($s -gt 600 -or ($s -gt $stopWait -and -not (Read-Json $j.StateFile).Writing)) { & taskkill.exe /T /F /PID $j.Proc.Id *> $null; $null = $j.Proc.WaitForExit(5000); break } } } }
        # düşse de sayfa "çalışıyor"da kalmasın: bitenler toplanır, son hali yazılır
        if (-not $clean) { $halt = $L.pOrphan; foreach ($j in $jobs) { if ($j.State -eq 'run') { try { $null = Complete-PatrolJob $j $run } catch { } } } }
        foreach ($j in $jobs) { if ($j.State -eq 'wait') { $j.State = 'skip'; $j.Status = $halt } }
        if ($halt) { try { Add-Text $md "`r`n---`r`n**$halt**`r`n" } catch { } }
        Write-PatrolHtml $jobs $html $false
    }
    $html
}
function Get-PatrolUntil([string]$v, [datetime]$now = (Get-Date)) { if ($v -match '^\s*([01]?\d|2[0-3])[:.]([0-5]\d)\s*$') { $d = $now.Date.AddHours([int]$Matches[1]).AddMinutes([int]$Matches[2]); if ($d -le $now) { $d.AddDays(1) } else { $d } } }
# başlatmadan önce gösterilen özet: kaç proje, aynı anda kaç, hangi hesaplar
function Get-PatrolPlanText($items) {
    $m = Get-PatrolMax; $a = @($(if ($m -gt 1) { $items | ForEach-Object { [int]$_.Acc } | Sort-Object -Unique } else { Get-PatrolAccs }) | ForEach-Object { Get-AccLabel $_ })
    $L.patrolPlan -f @($items).Count, $m, ($a -join ', ')
}
# devriyeye girecek projeler, sırayla
function Get-PatrolItems {
    # sıra: önce yüksek öncelik; aynı öncelikte PatrolFirst listesindekiler (satır başına proje adı) listedeki sırayla
    $first = [Collections.Generic.List[string]]@([string](Get-Pref PatrolFirst) -split '\r?\n' | Where-Object { $_ })
    # Claunchpad'in kendisi en sona: o gecenin sorun listesini görüp V3 için kendini geliştirsin
    $all = @(Get-Items | Where-Object Exists | Sort-Object Dir -Unique)
    $items = @($all | Where-Object { $_.Dir.TrimEnd('\') -ne $PSScriptRoot -and (Get-Prio $_.Name) -ne 'x' } |
        Sort-Object @{ Expression = { [array]::IndexOf($prioKeys, (Get-Prio $_.Name)) } }, @{ Expression = { $k = $first.IndexOf($_.Name); if ($k -lt 0) { 9999 } else { $k } } }, Name)
    # Claunchpad'in kendi satırı "çalıştırma" ise kendini geliştirme adımı da atlanır
    if (-not ($all | Where-Object { $_.Dir.TrimEnd('\') -eq $PSScriptRoot -and (Get-Prio $_.Name) -eq 'x' })) {
        $items += [pscustomobject]@{ Name = 'Claunchpad'; Dir = $PSScriptRoot; Acc = 0; Tab = 0; Self = $true } }
    # aynı adlı projeler (kısayolun biri masaüstünde, biri alt klasörde olabilir) aynı kopyayı paylaşıp karışmasın: ada klasör yolundan sabit bir ek
    foreach ($g in $items | Group-Object { Get-PatrolSafe $_ } | Where-Object Count -gt 1) { foreach ($i in $g.Group | Where-Object { -not $_.Self }) {
        $h = [Security.Cryptography.SHA1]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($i.Dir.TrimEnd('\').ToLowerInvariant()))
        $i | Add-Member -Force Safe "$(Get-PatrolSafe $i)-$(-join ($h[0..2] | ForEach-Object { $_.ToString('x2') }))" } }
    $items
}
function Start-Patrol {
    if (Test-PatrolOn) { Write-Host 'already running'; return }
    $run = Join-Path $patrolRoot (Get-Date -Format 'yyyy-MM-dd_HHmm'); $null = New-Item -ItemType Directory -Force $run
    $brief = Join-Path $run 'SABAH-BRIEFING.md'; $utf8 = New-Object Text.UTF8Encoding $false
    [IO.File]::WriteAllText($brief, "# $($L.pBrief)  ·  $(Get-Date -Format 'yyyy-MM-dd HH:mm')`r`n", $utf8)
    # izin atlansa da kancalar çalışır: silme ve klasör dışına yazma her araç çağrısında engellenir
    $script:guardSet = Join-Path $run 'guard.json'
    $hook = 'powershell -NoProfile -ExecutionPolicy Bypass -File "{0}" -Guard' -f ((Join-Path $PSScriptRoot 'panel.ps1') -replace '\\', '/')
    [IO.File]::WriteAllText($guardSet, (@{ hooks = @{ PreToolUse = @(@{ matcher = 'Bash|PowerShell|Write|Edit|MultiEdit|NotebookEdit|mcp__.*'; hooks = @(@{ type = 'command'; command = $hook }) }) } } | ConvertTo-Json -Depth 6), $utf8)
    Set-Pref PatrolPid $PID; Remove-Pref PatrolStop; $script:spent = @{}; $script:accNoted = @{}; $script:allSpent = $false
    $items = @(Get-PatrolItems)
    $null = [N]::SetThreadExecutionState(2147483649)   # ES_CONTINUOUS | ES_SYSTEM_REQUIRED: bitene kadar uyuma
    try {
        $i = 0; $max = Get-PatrolMax
        if ($max -gt 1) {
            $pa = [int]([string](Get-Pref PatrolPerAcc) -replace '\D')
            $brief = Start-ParallelPatrol $items $run $max $(if ($pa) { $pa } else { 2 }) (Get-PatrolUntil (Get-Pref PatrolUntil))
        } else { foreach ($it in $items) {
            $i++; if ((Get-Pref PatrolStop) -or $allSpent) { break }
            Set-Pref PatrolNow "$($it.Name) ($i/$($items.Count))"
            Add-Brief $brief $it.Name (Invoke-PatrolProject $it $run)
        } }
        if ($max -eq 1 -and ($i -lt $items.Count -or (Get-Pref PatrolStop))) { [IO.File]::AppendAllText($brief, "`r`n---`r`n**$(if ($allSpent) { $L.pAllSpent } else { $L.pStopped })**`r`n", $utf8) }
    } finally { $userStop = [bool](Get-Pref PatrolStop); $null = [N]::SetThreadExecutionState(2147483648); Remove-Pref PatrolPid; Remove-Pref PatrolNow; Remove-Pref PatrolStop }
    Start-Process $brief
    # kendi bitince bilgisayar uyusun; panelden durdurulduysa kullanıcı başındadır, uyutma
    if (-not $userStop) { $null = [Windows.Forms.Application]::SetSuspendState('Suspend', $false, $false) }
}

# ---------- oynatıcı ----------
# projelerde (ve masaüstü/indirilenler) üretilen görsel, video, ses ve PDF'ler tek pencerede, en yenisi üstte.
# Ayrı gizli süreç (-ViewHost) yerel bir http sunucusu açar, Edge uygulama penceresi (--app) arayüzü gösterir:
# WinForms'ta video/PDF gösterecek tarayıcı yok, Edge her Windows 11'de var. 10 dk istek gelmezse süreç kapanır.
# Adresteki rastgele anahtar başka sayfaların yerel dosyalara ulaşmasını engeller; yalnızca tanınan klasörler sunulur.
# Dışarıdan dosya göstermek için: panel.ps1 -View -Open "<yol>"  (ör. Claude'a "çıktıyı oynatıcıda aç" dersen)
$viewerCs = @'
using System; using System.Collections.Generic; using System.Diagnostics; using System.IO; using System.Linq; using System.Net; using System.Text; using System.Threading;
public static class ClViewer {
  public static string Token = "", Page = "";
  public static DateTime Last = DateTime.Now;
  static string[][] roots = new string[0][];   // {etiket, klasör, derinlik}
  static readonly List<string> sent = new List<string>();
  static string show = "", proj = ""; static int seq = 0;
  static string cache; static DateTime cacheAt;
  static readonly object lk = new object();
  static readonly Dictionary<string, string> kind = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase) {
    {".png","img"},{".jpg","img"},{".jpeg","img"},{".gif","img"},{".webp","img"},{".bmp","img"},{".svg","img"},{".avif","img"},
    {".mp4","vid"},{".webm","vid"},{".mov","vid"},{".m4v","vid"},{".mkv","vid"},{".ogv","vid"},
    {".mp3","aud"},{".wav","aud"},{".m4a","aud"},{".ogg","aud"},{".flac","aud"},{".aac","aud"},{".pdf","pdf"} };
  static readonly Dictionary<string, string> mime = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase) {
    {".png","image/png"},{".jpg","image/jpeg"},{".jpeg","image/jpeg"},{".gif","image/gif"},{".webp","image/webp"},{".bmp","image/bmp"},
    {".svg","image/svg+xml"},{".avif","image/avif"},{".mp4","video/mp4"},{".m4v","video/mp4"},{".mov","video/mp4"},{".webm","video/webm"},
    {".mkv","video/webm"},{".ogv","video/ogg"},{".mp3","audio/mpeg"},{".wav","audio/wav"},{".m4a","audio/mp4"},{".aac","audio/aac"},
    {".ogg","audio/ogg"},{".flac","audio/flac"},{".pdf","application/pdf"},{".html","text/html; charset=utf-8"},{".htm","text/html; charset=utf-8"},
    {".css","text/css"},{".js","text/javascript"},{".json","application/json"},{".woff2","font/woff2"},{".woff","font/woff"},{".ttf","font/ttf"} };
  static readonly HashSet<string> skip = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "node_modules", "__pycache__", "venv", "site-packages", "bower_components" };

  public static void SetRoots(string[] lines) {
    roots = lines.Select(l => l.Split('\t')).Where(a => a.Length == 3 && Directory.Exists(a[1])).ToArray();
    lock (lk) cache = null;
  }
  // dosyayı öne çıkar ve/veya proje süzgecini değiştir; sayfa bir sonraki yoklamada uygular
  public static void Send(string p, string pj) {
    lock (lk) {
      if (!string.IsNullOrEmpty(p)) { sent.RemoveAll(x => string.Equals(x, p, StringComparison.OrdinalIgnoreCase)); sent.Insert(0, p); }
      show = p ?? ""; proj = pj ?? ""; seq++; cache = null;
    }
  }
  public static void Start(int port) {
    var l = new HttpListener(); l.Prefixes.Add("http://localhost:" + port + "/"); l.Start();
    new Thread(() => { while (true) { HttpListenerContext c; try { c = l.GetContext(); } catch { return; } ThreadPool.QueueUserWorkItem(_ => Handle(c)); } }) { IsBackground = true }.Start();
  }

  static bool Under(string full, string dir) { return full.StartsWith(dir.TrimEnd('\\') + "\\", StringComparison.OrdinalIgnoreCase); }
  public static bool Allowed(string p) {
    string full; try { full = Path.GetFullPath(p); } catch { return false; }
    if (roots.Any(r => Under(full, r[1]))) return true;
    lock (lk) return sent.Any(s => Under(full, Path.GetDirectoryName(s)));   // gönderilen .html yanındaki css/js'i de yükleyebilsin
  }
  static void Scan(string dir, int depth, string label, List<KeyValuePair<FileInfo, string>> o, HashSet<string> seen, ref int dirs) {
    if (++dirs > 3000) return;   // dev klasörlerde yoklama yavaşlamasın
    try {
      foreach (var f in new DirectoryInfo(dir).EnumerateFiles()) {
        if (kind.ContainsKey(f.Extension) && f.Length >= 1024 && seen.Add(f.FullName)) o.Add(new KeyValuePair<FileInfo, string>(f, label));
      }
      if (depth <= 0) return;
      foreach (var d in new DirectoryInfo(dir).EnumerateDirectories()) {
        if (d.Name.StartsWith(".") || d.Name.StartsWith("$") || skip.Contains(d.Name) || (d.Attributes & FileAttributes.ReparsePoint) != 0) continue;
        Scan(d.FullName, depth - 1, label, o, seen, ref dirs);
      }
    } catch { }
  }
  static string Esc(string s) {
    var b = new StringBuilder("\"");
    foreach (char ch in s) { if (ch == '"' || ch == '\\') b.Append('\\').Append(ch); else if (ch < 32) b.Append("\\u").Append(((int)ch).ToString("x4")); else b.Append(ch); }
    return b.Append('"').ToString();
  }
  public static string List() {
    string[] snd; string sh, pj; int sq;
    lock (lk) { if (cache != null && (DateTime.Now - cacheAt).TotalSeconds < 4) return cache; snd = sent.ToArray(); sh = show; pj = proj; sq = seq; }
    var o = new List<KeyValuePair<FileInfo, string>>(); var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    var rs = roots;
    foreach (var p in snd) {
      var f = new FileInfo(p); if (!f.Exists || !seen.Add(f.FullName)) continue;
      var r = rs.FirstOrDefault(x => Under(f.FullName, x[1])); o.Add(new KeyValuePair<FileInfo, string>(f, r != null ? r[0] : "*"));
    }
    foreach (var r in rs) { int dirs = 0; Scan(r[1], int.Parse(r[2]), r[0], o, seen, ref dirs); }
    var b = new StringBuilder("{\"seq\":" + sq + ",\"show\":" + Esc(sh) + ",\"proj\":" + Esc(pj) + ",\"items\":[");
    var epoch = new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc); bool first = true;
    int ns = o.Count(x => snd.Contains(x.Key.FullName, StringComparer.OrdinalIgnoreCase));
    foreach (var kv in o.Take(ns).Concat(o.Skip(ns).OrderByDescending(x => x.Key.LastWriteTimeUtc).Take(500))) {
      var f = kv.Key; if (!first) b.Append(','); first = false;
      b.Append("{\"p\":").Append(Esc(f.FullName)).Append(",\"n\":").Append(Esc(f.Name)).Append(",\"g\":").Append(Esc(kv.Value))
       .Append(",\"t\":").Append((long)(f.LastWriteTimeUtc - epoch).TotalMilliseconds).Append(",\"s\":").Append(f.Length)
       .Append(",\"k\":\"").Append(kind[f.Extension]).Append("\"}");
    }
    var s = b.Append("]}").ToString();
    lock (lk) { cache = s; cacheAt = DateTime.Now; }
    return s;
  }
  static string Q(string raw, string name) {
    int i = raw.IndexOf('?'); if (i < 0) return "";
    foreach (var kv in raw.Substring(i + 1).Split('&')) { int e = kv.IndexOf('='); if (e > 0 && kv.Substring(0, e) == name) return Uri.UnescapeDataString(kv.Substring(e + 1).Replace('+', ' ')); }
    return "";
  }
  static void Text(HttpListenerResponse r, string s, string type) {
    var b = Encoding.UTF8.GetBytes(s); r.ContentType = type; r.AddHeader("Cache-Control", "no-store"); r.ContentLength64 = b.Length; r.OutputStream.Write(b, 0, b.Length);
  }
  // video ileri sarma için Range şart; dosyanın tamamı belleğe alınmaz
  static void SendFile(HttpListenerContext c, string p) {
    var r = c.Response; string ext = Path.GetExtension(p), m;
    using (var fs = new FileStream(p, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) {
      long len = fs.Length, start = 0, end = len - 1;
      r.ContentType = mime.TryGetValue(ext, out m) ? m : "application/octet-stream"; r.AddHeader("Accept-Ranges", "bytes"); r.AddHeader("Cache-Control", "max-age=3600");
      string range = c.Request.Headers["Range"];
      if (range != null && range.StartsWith("bytes=")) {
        var a = range.Substring(6).Split(',')[0].Split('-');
        if (a[0] == "") start = Math.Max(0, len - long.Parse(a[1]));
        else { start = long.Parse(a[0]); if (a.Length > 1 && a[1] != "") end = Math.Min(long.Parse(a[1]), len - 1); }
        if (start >= len || start > end) { r.StatusCode = 416; r.AddHeader("Content-Range", "bytes */" + len); return; }
        r.StatusCode = 206; r.AddHeader("Content-Range", "bytes " + start + "-" + end + "/" + len);
      }
      r.ContentLength64 = end - start + 1; if (c.Request.HttpMethod == "HEAD") return;
      fs.Seek(start, SeekOrigin.Begin); var buf = new byte[65536]; long left = end - start + 1;
      while (left > 0) { int n = fs.Read(buf, 0, (int)Math.Min(buf.Length, left)); if (n <= 0) break; r.OutputStream.Write(buf, 0, n); left -= n; }
    }
  }
  static void Handle(HttpListenerContext c) {
    var r = c.Response;
    try {
      Last = DateTime.Now;
      string raw = c.Request.RawUrl, path = Uri.UnescapeDataString(raw.Split('?')[0]), pre = "/" + Token + "/";
      if (Token.Length < 16 || !path.StartsWith(pre)) { r.StatusCode = 404; return; }
      string rest = path.Substring(pre.Length);
      if (rest == "") Text(r, Page, "text/html; charset=utf-8");
      else if (rest == "ping") Text(r, "ok", "text/plain");
      else if (rest == "list") Text(r, List(), "application/json; charset=utf-8");
      else if (rest == "show") { Send(Q(raw, "p"), Q(raw, "proj")); Text(r, "ok", "text/plain"); }
      else if (rest == "open") { string p = Q(raw, "p"); if (Allowed(p) && File.Exists(p) && kind.ContainsKey(Path.GetExtension(p))) Process.Start(Path.GetFullPath(p)); Text(r, "ok", "text/plain"); }
      else if (rest == "reveal") { string p = Q(raw, "p"); if (Allowed(p) && File.Exists(p)) Process.Start("explorer.exe", "/select,\"" + Path.GetFullPath(p) + "\""); Text(r, "ok", "text/plain"); }
      else if (rest.StartsWith("f/")) { string p = rest.Substring(2).Replace('/', '\\'); if (Allowed(p) && File.Exists(p)) SendFile(c, p); else r.StatusCode = 404; }
      else r.StatusCode = 404;
    } catch { try { r.StatusCode = 500; } catch { } }
    finally { try { r.Close(); } catch { } }
  }
}
'@

$viewerHtml = @'
<!DOCTYPE html><html lang="__LANG__"><head><meta charset="utf-8"><title>__TITLE__</title><link rel="icon" href="__ICON__">
<style>
:root{--bg:#1b1b1a;--side:#232322;--line:#323230;--fg:#eceae4;--mut:#9d9b94;--acc:#d97757;--sel:#33302c}
*{box-sizing:border-box}html,body{margin:0;height:100%;background:var(--bg);color:var(--fg);font:14px "Segoe UI",system-ui,sans-serif}
body{display:flex;overflow:hidden}
aside{width:330px;flex:none;background:var(--side);border-right:1px solid var(--line);display:flex;flex-direction:column}
header{padding:14px 14px 12px;display:flex;flex-direction:column;gap:10px;border-bottom:1px solid var(--line)}
h1{font-size:15px;margin:0;font-weight:600}
input,select{background:var(--bg);color:var(--fg);border:1px solid var(--line);border-radius:6px;padding:6px 8px;font:inherit}
.chips{display:flex;gap:6px;flex-wrap:wrap}
button{font:inherit;color:var(--fg);cursor:pointer}
.chips button{background:none;border:1px solid var(--line);color:var(--mut);border-radius:999px;padding:3px 11px;font-size:12px}
.chips button.on{border-color:var(--acc);color:var(--fg);background:#d9775722}
#list{flex:1;overflow:auto;padding:6px}
.it{display:flex;gap:10px;align-items:center;padding:6px;border-radius:8px;cursor:pointer}
.it:hover{background:#ffffff0b}.it.sel{background:var(--sel);box-shadow:inset 0 0 0 1px #d9775777}
.th{width:76px;height:50px;flex:none;border-radius:5px;background:#111;overflow:hidden;display:grid;place-items:center;color:var(--mut);font-size:12px;font-weight:600;position:relative}
.th img,.th video{width:100%;height:100%;object-fit:cover}
.th i{position:absolute;right:4px;bottom:3px;font-style:normal;font-size:10px;background:#000b;color:#fff;border-radius:3px;padding:0 4px}
.meta{min-width:0;flex:1}.nm{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-size:13px}
.sub{color:var(--mut);font-size:11.5px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;margin-top:2px}
.new{background:var(--acc);color:#fff;font-size:9.5px;font-weight:700;padding:1px 5px;border-radius:4px;margin-right:6px;vertical-align:1px}
main{flex:1;display:flex;flex-direction:column;min-width:0}
.bar{display:flex;align-items:center;gap:12px;padding:10px 16px;border-bottom:1px solid var(--line);min-height:54px}
.bar .t{flex:1;min-width:0}.bar .nm{font-size:14px;font-weight:600}
.bar button{background:none;border:1px solid var(--line);border-radius:6px;padding:6px 12px;font-size:13px}
.bar button:hover{border-color:var(--acc)}
#stage{flex:1;position:relative;min-height:0;overflow:hidden}
#zoom{display:flex;gap:4px}#zoom[hidden]{display:none}#zr{min-width:62px;font-variant-numeric:tabular-nums}
#stage>img,#stage>video{position:absolute;inset:16px;margin:auto;max-width:calc(100% - 32px);max-height:calc(100% - 32px)}
#stage>audio{position:absolute;inset:0;margin:auto;width:min(560px,80%)}
#stage>iframe{position:absolute;inset:0;width:100%;height:100%;border:0}
.play{position:absolute;inset:0;margin:auto;width:88px;height:88px;border-radius:50%;border:0;background:#000000a8;font-size:32px;padding-left:6px}
.play:hover{background:var(--acc)}
.empty{position:absolute;inset:0;margin:auto;height:fit-content;color:var(--mut);text-align:center;max-width:420px;line-height:1.55;padding:0 20px}
#lost{background:#7a2e1f;color:#fff;padding:8px 14px;font-size:13px}
:focus-visible{outline:2px solid var(--acc);outline-offset:2px}
</style></head><body>
<aside><header><h1>__TITLE__</h1><input id="q" type="search" autocomplete="off"><select id="proj" aria-label="Project"></select><div class="chips" id="chips"></div></header>
<div id="list" role="listbox"></div></aside>
<main><div id="lost" hidden></div><div class="bar"><div class="t"><div class="nm" id="nm"></div><div class="sub" id="sub"></div></div><div id="zoom" hidden><button id="zo" aria-label="-">−</button><button id="zr"></button><button id="zi" aria-label="+">+</button></div><button id="open" hidden></button><button id="reveal" hidden></button></div>
<div id="stage"></div></main>
<script>
const T=__TEXT__,base=location.pathname,$=s=>document.querySelector(s),t0=Date.now();
let items=[],vis=[],sel=null,kind='',proj='',seq=-1,sig='',want=null,first=true;
const seen=new Set(JSON.parse(sessionStorage.seen||'[]'));
const url=it=>base+'f/'+it.p.split('\\').map(encodeURIComponent).join('/')+'?v='+it.t;
const rtf=new Intl.RelativeTimeFormat(document.documentElement.lang,{numeric:'auto'});
function ago(t){let s=(t-Date.now())/1000;for(const[u,n]of[['second',60],['minute',60],['hour',24],['day',30],['month',12]]){if(Math.abs(s)<n)return rtf.format(Math.round(s),u);s/=n}return rtf.format(Math.round(s),'year')}
const short=p=>T.home&&p.toLowerCase().startsWith(T.home.toLowerCase()+'\\')?'~'+p.slice(T.home.length):p;   // ekran görüntüsünde kullanıcı adı görünmesin
const size=b=>b<1e6?Math.round(b/1e3)+' KB':(b/1e6).toFixed(1)+' MB';
const gname=g=>({'*':T.sent,'*desk':T.desk,'*dl':T.dl})[g]||g;
const isNew=it=>!seen.has(it.p+it.t)&&it.t>t0-15*60e3;
const io=new IntersectionObserver(es=>es.forEach(e=>{if(e.isIntersecting){e.target.src=e.target.dataset.src;io.unobserve(e.target)}}),{root:$('#list')});
$('#open').textContent=T.open;$('#open').onclick=()=>sel&&fetch(base+'open?p='+encodeURIComponent(sel.p));$('#q').placeholder=T.search+'   (Ctrl+F)';$('#q').setAttribute('aria-label',T.search);$('#q').oninput=()=>render();
$('#reveal').textContent=T.reveal;$('#reveal').onclick=()=>sel&&fetch(base+'reveal?p='+encodeURIComponent(sel.p));
$('#lost').textContent=T.lost;
const chips=[['',T.all],['img',T.img],['vid',T.vid],['pdf','PDF'],['aud',T.aud]];
for(const[k,n]of chips){const b=document.createElement('button');b.textContent=n;b.dataset.k=k;b.onclick=()=>{kind=k;render()};$('#chips').append(b)}
$('#proj').onchange=e=>{proj=e.target.value;render()};
function stageMsg(t){const d=document.createElement('div');d.className='empty';d.textContent=t;$('#stage').replaceChildren(d)}
function render(){
  const groups=[...new Set(items.map(i=>i.g))];if(proj&&!groups.includes(proj))groups.push(proj);
  const ps=$('#proj'),k=groups.join('\n');
  if(ps.dataset.k!==k){ps.replaceChildren(new Option(T.allProj,''),...groups.map(g=>new Option(gname(g),g)));ps.dataset.k=k}
  ps.value=proj;document.querySelectorAll('#chips button').forEach(b=>b.classList.toggle('on',b.dataset.k===kind));
  const q=$('#q').value.trim().toLowerCase();vis=items.filter(i=>(!kind||i.k===kind)&&(!proj||i.g===proj)&&(!q||i.n.toLowerCase().includes(q)));
  const s=kind+'|'+proj+'|'+q+'|'+vis.map(i=>i.p+i.t+isNew(i)).join('|');
  if(s!==sig){sig=s;$('#list').replaceChildren(...vis.map(row))}
  if(want){const w=items.find(i=>i.p.toLowerCase()===want.toLowerCase());if(w){want=null;if(!vis.includes(w)){kind='';proj='';$('#q').value='';return render()}pick(w)}}
  if(first&&vis.length){first=false;if(!sel)pick(vis[0])}
  if(!sel)stageMsg(vis.length?T.pick:items.length?T.noMatch:T.empty);
  mark();
}
function row(it){
  const d=document.createElement('div');d.className='it';d.dataset.p=it.p;d.setAttribute('role','option');
  d.innerHTML='<div class="th"></div><div class="meta"><div class="nm"></div><div class="sub"></div></div>';
  const th=d.firstChild,nm=d.querySelector('.nm');
  if(it.k==='img'){const m=new Image();m.loading='lazy';m.alt='';m.src=url(it);th.append(m)}
  else if(it.k==='vid'){const v=document.createElement('video');v.muted=true;v.preload='metadata';v.dataset.src=url(it)+'#t=0.5';io.observe(v);th.append(v);th.insertAdjacentHTML('beforeend','<i>▶</i>')}
  else th.textContent=it.k==='pdf'?'PDF':'♪';
  if(isNew(it))nm.innerHTML='<span class="new">'+T.newB+'</span>';nm.append(it.n);
  d.querySelector('.sub').textContent=gname(it.g)+' · '+ago(it.t);
  d.onclick=()=>pick(it);return d;
}
function mark(){document.querySelectorAll('.it').forEach(e=>{const on=!!sel&&e.dataset.p===sel.p;e.classList.toggle('sel',on);e.setAttribute('aria-selected',on)})}
function pick(it){
  sel=it;seen.add(it.p+it.t);sessionStorage.seen=JSON.stringify([...seen]);mark();
  const e=[...document.querySelectorAll('.it')].find(e=>e.dataset.p===it.p);if(e){e.querySelector('.new')?.remove();e.scrollIntoView({block:'nearest'})}
  $('#nm').textContent=it.n;$('#sub').textContent=gname(it.g)+' · '+ago(it.t)+' · '+size(it.s)+' · '+short(it.p);$('#sub').title=it.p;$('#reveal').hidden=$('#open').hidden=false;
  const st=$('#stage'),u=url(it);st.replaceChildren();zm=null;z=1;zx=zy=0;
  if(it.k==='img'){const m=new Image();m.src=u;m.alt=it.n;m.draggable=false;m.onload=()=>zset(1);st.append(m);zm=m;
    m.ondblclick=e=>{const r=st.getBoundingClientRect(),n=m.naturalWidth/m.offsetWidth;zset(z!==1?1:(n>1.05?n:2),e.clientX-r.left-r.width/2,e.clientY-r.top-r.height/2)}}
  else if(it.k==='pdf'){const f=document.createElement('iframe');f.src=u;f.title=it.n;st.append(f)}   // PDF'in kendi yakınlaştırması var
  else{const v=document.createElement(it.k==='vid'?'video':'audio');v.controls=true;v.preload='metadata';v.src=u;st.append(v);   // otomatik oynatma yok
    const b=document.createElement('button');b.className='play';b.textContent='▶';b.setAttribute('aria-label',T.play);b.onclick=()=>v.play();
    v.onplay=()=>b.hidden=true;v.onpause=()=>b.hidden=false;st.append(b);if(it.k==='vid'){zm=v;v.onloadedmetadata=()=>zset(1)}}
  $('#zoom').hidden=!zm;zset(1);
}
// yakınlaştırma: tekerlek imlecin olduğu noktaya, sürükle = kaydır, çift tık = sığdır / gerçek boyut, + - 0 tuşları
let zm=null,z=1,zx=0,zy=0,drag=null;
function zset(nz,px=0,py=0){
  if(!zm)return;nz=Math.min(20,Math.max(.2,nz));const lx=(px-zx)/z,ly=(py-zy)/z;zx=px-lx*nz;zy=py-ly*nz;z=nz;if(Math.abs(z-1)<.01){z=1;zx=zy=0}
  zm.style.transform=z===1?'':`translate(${zx}px,${zy}px) scale(${z})`;zm.style.cursor=z>1?'grab':zm.tagName==='IMG'?'zoom-in':'';
  const nw=zm.naturalWidth||zm.videoWidth;$('#zr').textContent=nw&&zm.offsetWidth?Math.round(z*zm.offsetWidth/nw*100)+'%':Math.round(z*100)+'%';
}
$('#zi').onclick=()=>zset(z*1.25);$('#zo').onclick=()=>zset(z/1.25);$('#zr').onclick=()=>zset(1);
$('#zi').title=T.zin+'  (+)';$('#zo').title=T.zout+'  (−)';$('#zr').title=T.fit+'  (0)';
$('#stage').addEventListener('wheel',e=>{if(!zm)return;e.preventDefault();const r=$('#stage').getBoundingClientRect();
  zset(z*Math.pow(1.0018,-e.deltaY),e.clientX-r.left-r.width/2,e.clientY-r.top-r.height/2)},{passive:false});
$('#stage').addEventListener('pointerdown',e=>{if(zm&&z>1&&e.target===zm&&e.button===0){drag={x:e.clientX-zx,y:e.clientY-zy};zm.style.cursor='grabbing'}});
addEventListener('pointermove',e=>{if(drag){zx=e.clientX-drag.x;zy=e.clientY-drag.y;zm.style.transform=`translate(${zx}px,${zy}px) scale(${z})`}});
addEventListener('pointerup',()=>{if(drag){drag=null;zm&&(zm.style.cursor='grab')}});
addEventListener('resize',()=>zset(z));
document.addEventListener('keydown',e=>{
  if((e.ctrlKey&&e.key==='f')||(e.key==='/'&&e.target===document.body)){e.preventDefault();$('#q').focus();$('#q').select();return}
  if(e.key==='Escape'&&e.target.id==='q'){e.target.value='';render();e.target.blur();return}
  if(e.key==='Enter'&&sel&&e.target===document.body){fetch(base+'open?p='+encodeURIComponent(sel.p));return}
  if(e.target.tagName==='SELECT'||e.target.tagName==='INPUT'&&e.key!=='ArrowDown'&&e.key!=='ArrowUp'||!vis.length)return;
  if(e.key==='ArrowDown'||e.key==='ArrowUp'){e.preventDefault();const i=vis.indexOf(sel);pick(vis[Math.max(0,Math.min(vis.length-1,i+(e.key==='ArrowDown'?1:-1)))])}
  else if(e.key===' '&&e.target===document.body){const v=$('#stage video,#stage audio');if(v){e.preventDefault();v.paused?v.play():v.pause()}}
  else if(zm&&(e.key==='+'||e.key==='=')){e.preventDefault();zset(z*1.25)}
  else if(zm&&e.key==='-'){e.preventDefault();zset(z/1.25)}
  else if(zm&&e.key==='0'){e.preventDefault();zset(1)}
});
async function poll(){
  try{const d=await (await fetch(base+'list',{cache:'no-store'})).json();$('#lost').hidden=true;items=d.items;
    if(d.seq!==seq){const ap=seq!==-1||d.seq>0;seq=d.seq;if(ap){proj=d.proj;if(d.show){kind='';want=d.show}}}
    if(sel&&!items.some(i=>i.p===sel.p)){sel=null}
    render();
  }catch(e){$('#lost').hidden=false}
}
const bc=new BroadcastChannel('claunchpad-viewer');bc.onmessage=()=>window.close();bc.postMessage(1);   // tek pencere: yeni açılan eskisini kapatır
poll();setInterval(poll,4000);
document.addEventListener('visibilitychange',()=>{if(!document.hidden)poll()});   // küçültülmüşken zamanlayıcı yavaşlar
</script></body></html>
'@

function Get-ViewerRoots {
    $dl = $shellApp.NameSpace('shell:Downloads').Self.Path
    @(Get-Items | Where-Object Exists | ForEach-Object { "$($_.Name)`t$($_.Dir)`t6" }) + "*desk`t$desk`t2" + $(if ($dl) { "*dl`t$dl`t1" })
}
function Open-ViewerWindow([string]$url, [string]$size = '--window-size=1320,860') {
    # Edge ya da Chrome: ikisi de adres çubuksuz uygulama penceresi (--app) açar; yoksa varsayılan tarayıcı
    $br = foreach ($exe in 'msedge.exe', 'chrome.exe') { foreach ($k in 'HKLM:\SOFTWARE', 'HKLM:\SOFTWARE\WOW6432Node', 'HKCU:\SOFTWARE') {
        (Get-ItemProperty "$k\Microsoft\Windows\CurrentVersion\App Paths\$exe" -ErrorAction SilentlyContinue).'(default)' } }
    $br = @($br) + "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe" | Where-Object { $_ -and (Test-Path -LiteralPath $_.Trim('"')) } | Select-Object -First 1
    if ($br) { Start-Process $br.Trim('"') "--app=$url $size" } else { Start-Process $url }
}
# çalışan oynatıcı varsa ona gönderir ve öne getirir, yoksa gizli bir oynatıcı süreci başlatır
function Open-Viewer([string]$open, [string]$proj) {
    $files = @($open -split '\|' | Where-Object { $_ } | ForEach-Object { (Resolve-Path -LiteralPath $_ -ErrorAction Stop).ProviderPath }); $open = $files -join '|'
    $base = "http://localhost:$(Get-Pref ViewPort)/$(Get-Pref ViewToken)/"
    try {
        foreach ($x in @($files) + $(if (-not $files) { '' })) {
            $w = [Net.WebRequest]::Create($base + "show?p=$([uri]::EscapeDataString($x))&proj=$([uri]::EscapeDataString($proj))"); $w.Timeout = 2000; $w.GetResponse().Close() }
        # AppActivate küçültülmüş pencereyi geri açmıyor
        $h = [N]::FindViewer($L.viewTitle)
        if ($h -eq [IntPtr]::Zero) { Open-ViewerWindow $base } else { [N]::Front($h) }
        return
    } catch {}
    $a = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'panel.ps1')`" -ViewHost" + $(if ($open) { " -Open `"$open`"" }) + $(if ($proj) { " -Proj `"$proj`"" })
    $si = New-Object Diagnostics.ProcessStartInfo 'powershell.exe', $a -Property @{ UseShellExecute = $false; CreateNoWindow = $true }
    [void][Diagnostics.Process]::Start($si)
}
# pencere/görev çubuğu simgesi sayfanın favicon'u: Claude simgesi + köşede ▶ (panelden ayırt edilsin); claude.exe yoksa SVG
function Get-ViewerIcon {
    if ($claudeIco) {
        $b = Get-IconBitmap $claudeIco 64; $g = [Drawing.Graphics]::FromImage($b); $g.SmoothingMode = 'AntiAlias'
        $g.FillEllipse((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 27, 27, 26))), 34, 34, 30, 30)
        $g.FillEllipse((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 217, 119, 87))), 37, 37, 24, 24)
        $g.FillPolygon([Drawing.Brushes]::White, [Drawing.PointF[]]@((New-Object Drawing.PointF 45, 43), (New-Object Drawing.PointF 45, 55), (New-Object Drawing.PointF 55, 49))); $g.Dispose()
        $ms = New-Object IO.MemoryStream; $b.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
        return 'data:image/png;base64,' + [Convert]::ToBase64String($ms.ToArray())
    }
    'data:image/svg+xml,' + [uri]::EscapeDataString('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="14" fill="#d97757"/><path d="M24 18v28l22-14z" fill="#fff"/></svg>')
}
function Start-ViewerHost([string]$open, [string]$proj) {
    if (-not ('ClViewer' -as [type])) { Add-Type -TypeDefinition $viewerCs }
    $tl = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback), 0; $tl.Start(); $port = $tl.LocalEndpoint.Port; $tl.Stop()
    $txt = @{}; foreach ($k in 'all', 'img', 'vid', 'aud', 'allProj', 'reveal', 'empty', 'pick', 'lost', 'desk', 'dl', 'sent', 'newB', 'play', 'zin', 'zout', 'fit', 'open', 'search', 'noMatch') { $txt[$k] = $L["v_$k"] }; $txt.home = $HOME
    [ClViewer]::Token = [guid]::NewGuid().ToString('N')
    [ClViewer]::Page = $viewerHtml.Replace('__TEXT__', ($txt | ConvertTo-Json -Compress)).Replace('__TITLE__', $L.viewTitle).Replace('__LANG__', $lang).Replace('__ICON__', (Get-ViewerIcon))
    [ClViewer]::SetRoots([string[]](Get-ViewerRoots)); foreach ($x in @($open -split '\|')) { [ClViewer]::Send($x, $proj) }; [ClViewer]::Start($port)
    Set-Pref ViewPort $port; Set-Pref ViewToken ([ClViewer]::Token); [N]::CloseAll($L.viewTitle)
    for ($i = 0; $i -lt 20 -and [N]::FindViewer($L.viewTitle) -ne [IntPtr]::Zero; $i++) { Start-Sleep -Milliseconds 100 }   # eskiler kapanmadan yenisi aranmasın
    Open-ViewerWindow "http://localhost:$port/$([ClViewer]::Token)/"
    for ($i = 0; $i -lt 30; $i++) { Start-Sleep -Milliseconds 300; $h = [N]::FindViewer($L.viewTitle); if ($h -ne [IntPtr]::Zero) { [N]::Front($h); break } }   # yeni pencere arkada açılabiliyor
    while (([DateTime]::Now - [ClViewer]::Last).TotalMinutes -lt 10) { Start-Sleep -Seconds 30; [ClViewer]::SetRoots([string[]](Get-ViewerRoots)) }
}

# ---------- Fikirler: geniş ekran fikir defteri ----------
# Oynatıcı gibi: gizli süreç (-IdeasHost) yerel http sunucusu, Edge/Chrome uygulama penceresi arayüz. Sunucu PowerShell'de
# (tek iş parçacığı): gönderme/durum işleri Send-Idea ve Set-IdeaStatus ile, panelle aynı kod. 10 dk istek gelmezse kapanır
$ideasHtml = @'
<!DOCTYPE html><html lang="__LANG__"><head><meta charset="utf-8"><title>__WIN__</title><link rel="icon" href="__ICON__">
<style>
:root{--bg:#1b1b1a;--side:#222221;--line:#353532;--fg:#eceae4;--mut:#9d9b94;--acc:#d97757;--sel:#34302b}
*{box-sizing:border-box}html,body{margin:0;height:100%;background:var(--bg);color:var(--fg);font:14px "Segoe UI",system-ui,sans-serif}
body{display:grid;grid-template:auto auto 1fr/250px minmax(400px,1fr) minmax(480px,1.2fr);height:100vh;overflow:hidden}
header{grid-column:1/-1;display:flex;align-items:center;gap:12px;padding:10px 16px;border-bottom:1px solid var(--line);background:var(--side)}
h1{font-size:16px;margin:0 6px 0 0;font-weight:600;white-space:nowrap}
#q{flex:1;max-width:560px}.cnt{color:var(--mut);font-size:12.5px;white-space:nowrap}.sp{flex:1}
input,select{background:var(--bg);color:var(--fg);border:1px solid var(--line);border-radius:6px;padding:7px 10px;font:inherit}
button{font:inherit;color:var(--fg);cursor:pointer;background:none;border:1px solid var(--line);border-radius:6px;padding:6px 12px;display:inline-flex;align-items:center;gap:6px}
button:hover{border-color:var(--acc)}button.pri{background:var(--acc);border-color:var(--acc);color:#fff}button:disabled{opacity:.45;cursor:default}
#lost{grid-column:1/-1;background:#7a2e1f;color:#fff;padding:8px 16px;font-size:13px}
aside{overflow:auto;border-right:1px solid var(--line);padding:6px 12px 24px;background:var(--side)}
aside h2{font-size:11px;letter-spacing:.06em;text-transform:uppercase;color:var(--mut);margin:16px 4px 6px;font-weight:600}
.f{width:100%;border:0;border-radius:6px;padding:4px 8px;text-align:left;font-size:13px}
.f:hover{background:#ffffff0d}.f.on{background:var(--sel);box-shadow:inset 0 0 0 1px #d9775799}.f.zero{opacity:.4}
.f .n,.tag .n{margin-left:auto;color:var(--mut);font-size:11.5px;font-variant-numeric:tabular-nums}
.dot{width:9px;height:9px;border-radius:50%;flex:none}
.tags{display:flex;flex-wrap:wrap;gap:5px;padding:0 4px}
.tag{border-radius:999px;padding:2px 9px;font-size:12px;color:#c9c7c0}.tag .n{margin-left:2px}
.tag.on{border-color:var(--acc);color:var(--fg);background:#d9775726}
#clear{margin:12px 4px 0;font-size:12px;color:var(--mut)}
#list{overflow:auto;padding:8px 10px}
.row{display:flex;gap:12px;padding:10px;border-radius:10px;cursor:pointer;border:1px solid transparent}
.row:hover{background:#ffffff08}.row.sel{background:var(--sel);border-color:#d9775788}
.th{width:116px;height:78px;flex:none;border-radius:7px;background:#111;position:relative;overflow:hidden;display:grid;place-items:center}
.th img{width:100%;height:100%;object-fit:cover}.th .pl{position:absolute;left:5px;top:5px}
.mt{min-width:0;flex:1;display:flex;flex-direction:column;gap:4px}
.tt{font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.sm{color:#c9c7c0;font-size:12.5px;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;line-height:1.4}
.ln{display:flex;gap:6px;align-items:center;flex-wrap:wrap;font-size:11.5px;color:var(--mut)}
.chip{border-radius:4px;padding:1px 7px;font-size:11px;font-weight:600;white-space:nowrap;border:1px solid}
.pi{width:18px;height:18px;border-radius:4px;flex:none}
.pl{width:20px;height:20px;border-radius:5px;display:inline-grid;place-items:center;font-size:12px;font-weight:700;color:#fff;flex:none}
.pl.x{background:#000;border:1px solid #555}.pl.instagram{background:linear-gradient(45deg,#f9a825,#e91e63 55%,#7b1fa2)}
.old{color:#e0a96d}.ok{color:#34d399}
.msg{color:var(--mut);text-align:center;padding:60px 20px;line-height:1.6}
#det{overflow:auto;border-left:1px solid var(--line)}
.gal{background:#111;border-bottom:1px solid var(--line)}
.big{height:min(46vh,520px);display:flex;justify-content:center;align-items:center;overflow:hidden;cursor:zoom-in}.big img{max-width:100%;max-height:min(46vh,520px);object-fit:contain}
.strip{display:flex;gap:6px;padding:8px;overflow-x:auto}.strip img{height:54px;border-radius:4px;cursor:pointer;opacity:.55;border:2px solid transparent}
.strip img.on{opacity:1;border-color:var(--acc)}
.db{padding:18px 24px 40px;max-width:900px}
.db h2{font-size:22px;margin:8px 0 6px;line-height:1.3}.db .sum{font-size:15px;color:#d6d4cd;margin:0 0 12px;line-height:1.5}
.dates{display:grid;grid-template-columns:repeat(3,1fr);gap:10px;margin:16px 0}
.dates div{border:1px solid var(--line);border-radius:8px;padding:10px 12px}.dates b{display:block;font-size:11px;letter-spacing:.05em;text-transform:uppercase;color:var(--mut);font-weight:600;margin-bottom:4px}
.dates span{font-size:15px}.dates small{display:block;color:var(--mut);font-size:12px;margin-top:2px}
.box{border:1px solid var(--line);border-radius:8px;padding:12px;margin:12px 0;display:flex;flex-wrap:wrap;gap:8px;align-items:center}
.box>b{width:100%;font-size:11px;letter-spacing:.05em;text-transform:uppercase;color:var(--mut);font-weight:600}
.seg button{border-radius:0;margin-left:-1px}.seg button:first-child{border-radius:6px 0 0 6px}.seg button:last-child{border-radius:0 6px 6px 0}
.seg button.on{background:var(--sel);border-color:var(--acc)}.seg{display:flex}
.md{line-height:1.6;color:#dcdad3}.md h3{font-size:15px;margin:22px 0 6px;color:var(--fg);border-bottom:1px solid var(--line);padding-bottom:4px}
.md code{background:#2d2d2b;border-radius:4px;padding:1px 5px;font:12.5px Consolas,monospace}.md pre{background:#141413;border:1px solid var(--line);border-radius:6px;padding:10px;overflow:auto}
.md pre code{background:none;padding:0}.md a,.db a{color:#e8a283}.md ul,.md ol{padding-left:22px}
[hidden]{display:none!important}#lb{position:fixed;inset:0;background:#000e;display:grid;place-items:center;cursor:zoom-out;z-index:9}#lb img{max-width:96vw;max-height:96vh}
#toast{position:fixed;bottom:18px;left:50%;transform:translateX(-50%);background:#2e2c29;border:1px solid var(--acc);border-radius:8px;padding:10px 16px;max-width:80vw;z-index:10}
.keys{color:var(--mut);font-size:11.5px}
:focus-visible{outline:2px solid var(--acc);outline-offset:2px}
</style></head><body>
<header><h1>__TITLE__</h1><input id="q" type="search" autocomplete="off"><select id="sort"></select><span class="cnt" id="cnt"></span><span class="sp"></span>
<span class="keys" id="keys"></span><button id="folder"></button><button class="pri" id="collect"></button></header>
<div id="lost" hidden></div>
<aside id="facets"></aside><div id="list" role="listbox"><div class="msg">…</div></div><div id="det"></div>
<div id="lb" hidden><img alt=""></div><div id="toast" hidden></div>
<script>
const T=__TEXT__,base=location.pathname,$=s=>document.querySelector(s),lang=document.documentElement.lang;
const G=['status','pl','verdict','topic','kind','proj','tags'],GN={status:T.gStatus,pl:T.gPl,verdict:T.gVerdict,topic:T.gTopic,kind:T.gKind,proj:T.gProj,tags:T.gTags};
const ST=['yeni','gonderildi','yapildi','vazgecildi'],SN=T.sNames.split('|'),VK=['uygula','dene','izle','atla'],VN=T.vNames.split('|');
const COL={topic:{'ai-video':'#b48cf5','kodla-video':'#60a5fa','icerik':'#f472b6','cekim':'#fbbf24','uygulama':'#34d399','tasarim':'#fb923c','claude':'#d97757','diger':'#9ca3af'},
  verdict:{uygula:'#34d399',dene:'#60a5fa',izle:'#fbbf24',atla:'#6b7280'},status:{yeni:'#d97757',gonderildi:'#60a5fa',yapildi:'#34d399',vazgecildi:'#6b7280'}};
const hue=s=>{let h=0;for(const c of s)h=h*31+c.charCodeAt(0)|0;return`hsl(${Math.abs(h)%360} 50% 66%)`};
const col=(g,v)=>(COL[g]||{})[v]||hue(v);
const label=(g,v)=>g==='status'?SN[ST.indexOf(v)]??v:g==='verdict'?VN[VK.indexOf(v)]??v:g==='pl'?(v==='x'?'X':'Instagram'):String(v).replace(/-/g,' ');
const vals=(x,g)=>g==='proj'?[...new Set([...x.fit,...(x.target?[x.target]:[])])]:g==='tags'?x.tags:[x[g]].filter(Boolean);
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';');
const pi=n=>`<img class="pi" src="${base}pi/${encodeURIComponent(n)}" alt="" title="${esc(n)}">`;
const plI=p=>p==='x'?'<span class="pl x" title="X">𝕏</span>':'<span class="pl instagram" title="Instagram"><svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.4"><rect x="3" y="3" width="18" height="18" rx="5"/><circle cx="12" cy="12" r="4"/></svg></span>';
const chip=(g,v)=>`<span class="chip" style="color:${col(g,v)};border-color:${col(g,v)}55;background:${col(g,v)}14">${esc(label(g,v))}</span>`;
const day=t=>new Date(t).toLocaleDateString(lang,{day:'numeric',month:'short',year:'numeric'});
const rtf=new Intl.RelativeTimeFormat(lang,{numeric:'auto'});
function ago(t){let s=(t-Date.now())/1000;for(const[u,n]of[['second',60],['minute',60],['hour',24],['day',30],['month',12]]){if(Math.abs(s)<n)return rtf.format(Math.round(s),u);s/=n}return rtf.format(Math.round(s),'year')}
const OLD=365*864e5,mu=(x,f)=>`${base}m/${encodeURIComponent(x.id)}/${encodeURIComponent(f)}`;
let D={ideas:[],projects:[],wait:0},vis=[],sel=null,img=0,detKey='';
const S={};{const o=JSON.parse(localStorage.ideaF||'{}');for(const g of G)S[g]=new Set(o[g]||[])}
let sort=localStorage.ideaSort||'saved';
const save=()=>{localStorage.ideaF=JSON.stringify(Object.fromEntries(G.map(g=>[g,[...S[g]]])));localStorage.ideaSort=sort};
const vr=x=>{const i=VK.indexOf(x.verdict);return i<0?2.5:i};
const CMP={saved:(a,b)=>b.bm-a.bm,new:(a,b)=>(b.posted||0)-(a.posted||0),old:(a,b)=>(a.posted||9e15)-(b.posted||9e15),verdict:(a,b)=>vr(a)-vr(b)||b.bm-a.bm};
function match(x,skip){
  const q=$('#q').value.trim().toLocaleLowerCase(lang);
  if(q&&![x.title,x.summary,x.body,x.author,x.tags.join(' '),x.fit.join(' ')].join('\n').toLocaleLowerCase(lang).includes(q))return false;
  for(const g of G){if(g===skip||!S[g].size)continue;const v=vals(x,g);
    if(g==='tags'?![...S.tags].every(t=>v.includes(t)):!v.some(t=>S[g].has(t)))return false}
  return true;
}
function facets(){
  const a=$('#facets');a.replaceChildren();
  for(const g of G){
    const n=new Map(),all=new Map();
    for(const x of D.ideas)for(const v of vals(x,g)){all.set(v,(all.get(v)||0)+1);if(match(x,g))n.set(v,(n.get(v)||0)+1)}
    for(const v of S[g])if(!all.has(v))all.set(v,0);
    let ks=[...all.keys()];
    if(g==='status')ks.sort((p,q)=>ST.indexOf(p)-ST.indexOf(q));else if(g==='verdict')ks.sort((p,q)=>(VK.indexOf(p)+5)%5-(VK.indexOf(q)+5)%5);
    else ks.sort((p,q)=>all.get(q)-all.get(p)||p.localeCompare(q));
    if(g==='tags')ks=ks.filter((k,i)=>i<40||S.tags.has(k));
    if(!ks.length)continue;
    const h=document.createElement('h2');h.textContent=GN[g];a.append(h);
    const box=g==='tags'?Object.assign(document.createElement('div'),{className:'tags'}):a;if(g==='tags')a.append(box);
    for(const k of ks){const b=document.createElement('button'),c=n.get(k)||0;
      b.className=(g==='tags'?'tag':'f')+(S[g].has(k)?' on':'')+(c?'':' zero');b.setAttribute('aria-pressed',S[g].has(k));
      b.innerHTML=(g==='tags'?'':g==='proj'?pi(k):g==='pl'?plI(k):`<span class="dot" style="background:${col(g,k)}"></span>`)+esc(label(g,k))+`<span class="n">${c}</span>`;
      b.onclick=()=>{S[g].has(k)?S[g].delete(k):S[g].add(k);save();render()};box.append(b)}
  }
  if(G.some(g=>S[g].size)){const b=document.createElement('button');b.id='clear';b.textContent='✕ '+T.clear;b.onclick=()=>{G.forEach(g=>S[g].clear());save();render()};a.append(b)}
}
function savedTxt(x){return x.after?T.after.replace('{0}',day(x.after)):x.collected?day(x.collected):'—'}
function row(x){
  const d=document.createElement('div');d.className='row';d.dataset.id=x.id;d.setAttribute('role','option');
  const pj=vals(x,'proj').slice(0,4).map(p=>p===x.target?`<span class="ok" title="${esc(T.target)}">✓</span>${pi(p)}`:pi(p)).join('');
  const old=x.posted&&Date.now()-x.posted>OLD;
  d.innerHTML=`<div class="th">${x.media[0]?`<img loading="lazy" alt="" src="${mu(x,x.media[0])}">`:''}${plI(x.pl)}</div>
   <div class="mt"><div class="tt">${esc(x.title)}</div><div class="sm">${esc(x.summary)}</div>
   <div class="ln">${x.verdict?chip('verdict',x.verdict):''}${x.topic?chip('topic',x.topic):''}${x.kind?chip('kind',x.kind):''}${x.status!=='yeni'?chip('status',x.status):''}
   <span title="${esc(T.saved+' · '+T.savedTip)}">🔖 ${esc(savedTxt(x))}</span>${x.posted?`<span class="${old?'old':''}" title="${esc(T.posted+': '+day(x.posted))}">· ${esc(ago(x.posted))}${old?' ('+T.old+')':''}</span>`:''}
   <span class="sp"></span>${pj}</div></div>`;
  d.onclick=()=>pick(x);return d;
}
function md(s){
  const inl=t=>esc(t).replace(/`([^`]+)`/g,'<code>$1</code>').replace(/\*\*([^*]+)\*\*/g,'<b>$1</b>')
    .replace(/\[([^\]]+)\]\((https?:[^)\s]+)\)/g,'<a href="$2">$1</a>').replace(/(^|[\s(])(https?:\/\/[^\s<)]+)/g,'$1<a href="$2">$2</a>');
  let o='',list='',code=false,para=[];
  const flush=()=>{if(para.length){o+='<p>'+para.join(' ')+'</p>';para=[]}if(list){o+=`</${list}>`;list=''}};
  for(const l of s.split(/\r?\n/)){
    if(/^```/.test(l)){if(code){o+='</code></pre>';code=false}else{flush();o+='<pre><code>';code=true}continue}
    if(code){o+=esc(l)+'\n';continue}
    let m;
    if(m=l.match(/^#{1,6}\s+(.*)/)){flush();o+='<h3>'+inl(m[1])+'</h3>'}
    else if(m=l.match(/^\s*(?:([-*])|\d+[.)])\s+(.*)/)){const t=m[1]?'ul':'ol';if(para.length||list!==t){flush();o+=`<${t}>`;list=t}o+='<li>'+inl(m[2])+'</li>'}
    else if(!l.trim())flush();else{if(list)flush();para.push(inl(l))}
  }
  flush();return o+(code?'</code></pre>':'');
}
function detail(x){
  const k=JSON.stringify(x);if(k===detKey)return;const same=detKey&&sel&&JSON.parse(detKey).id===x.id;detKey=k;if(!same)img=0;
  const el=$('#det'),old=x.posted&&Date.now()-x.posted>OLD,others=D.projects.filter(p=>!x.fit.includes(p));
  el.innerHTML=(x.media.length?`<div class="gal"><div class="big"><img alt="" src="${mu(x,x.media[img]||x.media[0])}"></div>${x.media.length>1?`<div class="strip">${x.media.map((f,i)=>`<img alt="" data-i="${i}" class="${i===img?'on':''}" src="${mu(x,f)}">`).join('')}</div>`:''}</div>`:'')+
   `<div class="db"><div class="ln">${plI(x.pl)} ${x.pl==='x'?'X':'Instagram'} ${x.author?'· '+esc(x.author):''}</div>
   <h2>${esc(x.title)}</h2><p class="sum">${esc(x.summary)}</p>
   <div class="ln">${x.verdict?chip('verdict',x.verdict):''}${x.topic?chip('topic',x.topic):''}${x.kind?chip('kind',x.kind):''}${x.tags.map(t=>`<span class="chip" style="color:var(--mut);border-color:var(--line)">#${esc(t)}</span>`).join('')}</div>
   <div class="dates"><div title="${esc(T.savedTip)}"><b>🔖 ${esc(T.saved)}</b><span>${esc(savedTxt(x))}</span><small>${x.collected?esc(T.savedHow.replace('{0}',x.sira+1).replace('{1}',day(x.collected))):''}</small></div>
    <div><b>${esc(T.posted)}</b><span class="${old?'old':''}">${x.posted?esc(day(x.posted)):'—'}</span><small>${x.posted?esc(ago(x.posted))+(old?' · '+T.old:''):''}</small></div>
    <div><b>${esc(T.noted)}</b><span>${x.noted?esc(day(x.noted)):'—'}</span><small></small></div></div>
   <div class="box"><b>${esc(T.fit)}</b>${x.fit.map(p=>`<button data-send="${esc(p)}">${pi(p)}${esc(p)}${p===x.target?' <span class="ok">✓</span>':''}</button>`).join('')}
    <select id="other"><option value="">${esc(T.other)}</option>${others.map(p=>`<option${p===x.target?' selected':''}>${esc(p)}</option>`).join('')}</select><button id="sendO" disabled>${esc(T.send)}</button>
    ${x.target?`<span class="ok" style="margin-left:auto">✓ ${esc(T.target)}: ${esc(x.target)}</span>`:''}</div>
   <div class="box"><b>${esc(T.gStatus)}</b><div class="seg">${ST.map((s,i)=>`<button data-st="${s}" class="${x.status===s?'on':''}"><span class="dot" style="background:${col('status',s)}"></span>${esc(SN[i])}</button>`).join('')}</div>
    <span class="sp"></span>${x.src?`<button id="post">↗ ${esc(T.post)}</button>`:''}<button id="reveal">${esc(T.reveal)}</button></div>
   <div class="md">${md(x.body)}</div></div>`;
  el.scrollTop=same?el.scrollTop:0;
  el.querySelectorAll('.strip img').forEach(m=>m.onclick=()=>{img=+m.dataset.i;detKey='';detail(x)});
  const bg=el.querySelector('.big');if(bg)bg.onclick=()=>lb(x.media[img]?mu(x,x.media[img]):'');
  el.querySelectorAll('[data-send]').forEach(b=>b.onclick=()=>send(x,b.dataset.send));
  const o=el.querySelector('#other');o.onchange=()=>el.querySelector('#sendO').disabled=!o.value;el.querySelector('#sendO').onclick=()=>o.value&&send(x,o.value);
  el.querySelectorAll('[data-st]').forEach(b=>b.onclick=()=>run('status',{id:x.id,s:b.dataset.st}));
  if(x.src)el.querySelector('#post').onclick=()=>run('url',{u:x.src});
  el.querySelector('#reveal').onclick=()=>run('reveal',{id:x.id});
}
function lb(u){if(!u)return;$('#lb img').src=u;$('#lb').hidden=false}
$('#lb').onclick=()=>$('#lb').hidden=true;
function toast(t){const e=$('#toast');e.textContent=t;e.hidden=false;clearTimeout(toast.h);toast.h=setTimeout(()=>e.hidden=true,4500)}
async function run(p,q){
  try{const r=await fetch(base+p+'?'+new URLSearchParams(q),{method:'POST'});const j=await r.json().catch(()=>({}));if(!r.ok)throw new Error(j.error||r.status);
    if(q.id)await load();return j}catch(e){toast(T.err.replace('{0}',e.message))}
}
async function send(x,p){const j=await run('send',{id:x.id,proj:p});if(j&&j.path)toast(T.sent.replace('{0}',j.path))}
function render(){
  facets();
  vis=D.ideas.filter(x=>match(x)).sort(CMP[sort]||CMP.saved);
  $('#cnt').textContent=T.count.replace('{0}',vis.length).replace('{1}',D.ideas.length)+(D.wait?'  ·  '+T.wait.replace('{0}',D.wait):'');
  const l=$('#list');l.replaceChildren(...vis.map(row));
  if(!vis.length)l.innerHTML=`<div class="msg">${esc(D.ideas.length?T.none:T.empty)}</div>`;
  if(sel&&!vis.some(x=>x.id===sel.id))sel=null;
  if(!sel&&vis.length)sel=vis[0];
  if(sel)pick(sel,true);else{$('#det').innerHTML='';detKey=''}
}
function pick(x,keep){
  sel=x;document.querySelectorAll('.row').forEach(e=>{const on=e.dataset.id===x.id;e.classList.toggle('sel',on);e.setAttribute('aria-selected',on);if(on&&!keep)e.scrollIntoView({block:'nearest'})});
  detail(x);
}
async function load(){
  try{const d=await(await fetch(base+'data',{cache:'no-store'})).json();$('#lost').hidden=true;D=d;D.projects=[].concat(D.projects||[]);
    if(sel)sel=D.ideas.find(x=>x.id===sel.id)||null;render()}catch(e){console.error(e);$("#lost").hidden=false}
}
$('#q').placeholder=T.search;$('#q').setAttribute('aria-label',T.search);$('#q').oninput=()=>render();
T.sorts.split('|').forEach((n,i)=>$('#sort').append(new Option(n,['saved','new','old','verdict'][i])));$('#sort').value=sort;
$('#sort').onchange=e=>{sort=e.target.value;save();render()};
$('#keys').textContent=T.keys;$('#lost').textContent=T.lost;
$('#collect').textContent=T.collect;$('#collect').onclick=()=>run('collect',{});
$('#folder').textContent=T.folder;$('#folder').onclick=()=>run('folder',{});
document.addEventListener('click',e=>{const a=e.target.closest('a[href^="http"]');if(a){e.preventDefault();run('url',{u:a.href})}});   // varsayılan tarayıcıda (oturumların olduğu)
document.addEventListener('keydown',e=>{
  if(!$('#lb').hidden){if(e.key==='Escape')$('#lb').hidden=true;return}
  if(e.key==='/'&&e.target.tagName!=='INPUT'){e.preventDefault();$('#q').focus();$('#q').select();return}
  if(e.key==='Escape'&&e.target.id==='q'){e.target.value='';render();e.target.blur();return}
  if(e.target.tagName==='SELECT'||(e.target.tagName==='INPUT'&&!/Arrow(Up|Down)/.test(e.key))||!vis.length)return;
  const i=vis.findIndex(x=>x.id===sel?.id);
  if(/^(ArrowDown|ArrowUp|j|k)$/.test(e.key)){e.preventDefault();pick(vis[Math.max(0,Math.min(vis.length-1,i+(/ArrowDown|j/.test(e.key)?1:-1)))])}
  else if(e.key==='Enter'&&sel?.src&&e.target.tagName!=='BUTTON')run('url',{u:sel.src});
  else if(/^Arrow(Left|Right)$/.test(e.key)&&sel?.media.length>1){img=(img+(e.key==='ArrowRight'?1:sel.media.length-1))%sel.media.length;detKey='';detail(sel)}
});
const bc=new BroadcastChannel('claunchpad-ideas');bc.onmessage=()=>window.close();bc.postMessage(1);   // tek pencere: yeni açılan eskisini kapatır
load();addEventListener('focus',load);setInterval(()=>fetch(base+'ping').then(()=>$('#lost').hidden=true,()=>$('#lost').hidden=false),30000);
</script></body></html>
'@
function Start-IdeasHost {
    $tl = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback), 0; $tl.Start(); $port = $tl.LocalEndpoint.Port; $tl.Stop()
    $tok = [guid]::NewGuid().ToString('N'); $pre = "/$tok/"   # adres bilinmeden başka site istek atamaz
    $hl = New-Object Net.HttpListener; $hl.Prefixes.Add("http://localhost:$port/"); $hl.Start()
    $txt = @{}; foreach ($k in @($L.PSBase.Keys) -like 'i_*') { $txt[$k.Substring(2)] = $L[$k] }   # $L.Keys değil: tabloda 'Keys' adlı bir metin var
    $page = [Text.Encoding]::UTF8.GetBytes($ideasHtml.Replace('__TEXT__', ($txt | ConvertTo-Json -Compress)).Replace('__TITLE__', $L.ideasTitle).Replace('__WIN__', (Get-IdeasWin)).Replace('__LANG__', $lang).Replace('__ICON__', (Get-ViewerIcon)))
    Set-Pref IdeasPort $port; Set-Pref IdeasToken $tok
    Open-ViewerWindow "http://localhost:$port$pre" '--start-maximized'
    for ($i = 0; $i -lt 30; $i++) { Start-Sleep -Milliseconds 300; $h = [N]::FindViewer((Get-IdeasWin)); if ($h -ne [IntPtr]::Zero) { [N]::Front($h); break } }   # arka plandaki süreç: pencere arkada açılabiliyor
    $icons = @{}; $its = $null; $last = [DateTime]::Now
    while ($true) {
        $t = $hl.GetContextAsync(); while (-not $t.Wait(1000)) { if (([DateTime]::Now - $last).TotalMinutes -ge 10) { $hl.Stop(); return } }
        $last = [DateTime]::Now; $c = $t.Result; $q = $c.Request.QueryString; $r = $c.Response; $body = $null; $type = 'application/json; charset=utf-8'
        try {
            $path = [Uri]::UnescapeDataString($c.Request.Url.AbsolutePath); $rest = $(if ($path.StartsWith($pre)) { $path.Substring($pre.Length) })
            $post = $c.Request.HttpMethod -eq 'POST'; $idea = $(if ($post -and $q['id']) { Get-Ideas | Where-Object Id -eq $q['id'] | Select-Object -First 1 })
            if ($null -eq $rest) { $r.StatusCode = 404 }
            elseif ($rest -eq '') { $body = $page; $type = 'text/html; charset=utf-8' }
            elseif ($rest -eq 'ping') { $body = '1' }
            elseif ($rest -eq 'data') { $body = Get-IdeaData }
            elseif ($rest -match '^m/([\w-]+)/([\w-]+\.(jpe?g|png|webp|gif))$') {   # kimlik ve ad yalnız harf/rakam/-/_: klasör dışına çıkılamaz
                $f = Join-Path $ideaDir "medya\$($Matches[1])\$($Matches[2])"; $type = "image/$($Matches[3] -replace '^jpg$', 'jpeg')"
                if (Test-Path -LiteralPath $f) { $body = [IO.File]::ReadAllBytes($f); $r.AddHeader('Cache-Control', 'max-age=3600') } else { $r.StatusCode = 404 } }
            elseif ($rest -match '^pi/(.+)$') { $n = $Matches[1]
                if (-not $icons.ContainsKey($n)) { if (-not $its) { $its = @(Get-Items) }; $it = $its | Where-Object Name -eq $n | Select-Object -First 1
                    $icons[$n] = $(if ($it) { $b = Get-IconBitmap $it.Icon 256; $o = New-Object Drawing.Bitmap 64, 64; $g = [Drawing.Graphics]::FromImage($o); $g.InterpolationMode = 'HighQualityBicubic'
                        $g.DrawImage($b, (New-Object Drawing.Rectangle 0, 0, 64, 64), (New-Object Drawing.Rectangle 112, 112, 140, 140), 'Pixel'); $g.Dispose(); $b.Dispose()   # yalnız proje rozeti (Get-RowIcon gibi)
                        $ms = New-Object IO.MemoryStream; $o.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $o.Dispose(); $ms.ToArray() }) }
                if ($icons[$n]) { $body = $icons[$n]; $type = 'image/png'; $r.AddHeader('Cache-Control', 'max-age=3600') } else { $r.StatusCode = 404 } }
            elseif (-not $post) { $r.StatusCode = 405 }
            elseif ($rest -eq 'collect') { Start-Claude $ideaDir $L.ideasTitle "--chrome '$($L.ideasPrompt)'" 0 0 $null; $body = '{}' }
            elseif ($rest -eq 'folder') { $null = New-Item -ItemType Directory -Force (Join-Path $ideaDir 'notlar'); Start-Process explorer.exe (Join-Path $ideaDir 'notlar'); $body = '{}' }
            elseif ($rest -eq 'url') { if ($q['u'] -match '^https?://[^\s"]+$') { Start-Process $q['u'] }; $body = '{}' }
            elseif (-not $idea) { throw "? $($q['id'])" }
            elseif ($rest -eq 'send') { $it = Get-Items | Where-Object { $_.Exists -and $_.Name -eq $q['proj'] } | Select-Object -First 1; if (-not $it) { throw ($L.noDir -f $q['proj']) }
                $body = ConvertTo-Json -Compress @{ path = (Send-Idea $idea $it) } }
            elseif ($rest -eq 'status') { Set-IdeaStatus $idea $q['s']; $body = '{}' }
            elseif ($rest -eq 'reveal') { Start-Process explorer.exe "/select,`"$($idea.Path)`""; $body = '{}' }
            else { $r.StatusCode = 404 }
        } catch { $r.StatusCode = 500; $body = ConvertTo-Json -Compress @{ error = "$_" } }
        try {
            if ($null -ne $body) { if ($body -is [string]) { $body = [Text.Encoding]::UTF8.GetBytes($body) }
                $r.ContentType = $type; if ($type -notlike 'image/*') { $r.AddHeader('Cache-Control', 'no-store') }; $r.ContentLength64 = $body.Length; $r.OutputStream.Write($body, 0, $body.Length) }
            $r.Close()
        } catch {}
    }
}
# pencere başlığı benzersiz olsun: "Fikir Defteri" adlı proje sekmesi/terminali de olabilir
function Get-IdeasWin { "Claunchpad $($L.ideasTitle)" }
# açık pencere varsa öne getirir; sunucu açıksa yeni pencere (sayfa eskisini kapatır), değilse gizli sunucu süreci
function Open-Ideas {
    $u = "http://localhost:$(Get-Pref IdeasPort)/$(Get-Pref IdeasToken)/"
    try { $w = [Net.WebRequest]::Create($u + 'ping'); $w.Timeout = 1500; $w.GetResponse().Close()
        $h = [N]::FindViewer((Get-IdeasWin)); if ($h -eq [IntPtr]::Zero) { Open-ViewerWindow $u '--start-maximized' } else { [N]::Front($h) }; return } catch {}
    $si = New-Object Diagnostics.ProcessStartInfo 'powershell.exe', "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'panel.ps1')`" -IdeasHost" -Property @{ UseShellExecute = $false; CreateNoWindow = $true }
    [void][Diagnostics.Process]::Start($si)
}

# kancayı her Claude hesabının settings.json'una ekler (zaten varsa dokunmaz); önce .claunchpad-bak yedeği alınır
function Install-ViewerHook {
    $cmd = "powershell -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'panel.ps1')`" -ViewHook"
    $entry = @{ hooks = @(@{ type = 'command'; command = $cmd; timeout = 30 }) }
    foreach ($a in Get-Accs) { $s = Join-Path (Get-AccDir $a) 'settings.json'
        if (-not (Test-Path -LiteralPath (Split-Path $s))) { continue }
        $txt = $(if (Test-Path -LiteralPath $s) { [IO.File]::ReadAllText($s, [Text.Encoding]::UTF8) } else { '{}' })
        if ($txt -match '-ViewHook') { continue }
        if ($txt -match '"hooks"\s*:') {   # başka kancalar var: JSON olarak birleştir
            $o = $txt | ConvertFrom-Json
            if ($o.hooks.Stop) { $o.hooks.Stop = @($o.hooks.Stop) + $entry } else { $o.hooks | Add-Member Stop @($entry) }
            $txt = $o | ConvertTo-Json -Depth 50
        } else {   # metne ekle: dosyanın geri kalanı (biçim, kodlama) aynen kalır
            $hk = '"hooks": { "Stop": [ ' + (ConvertTo-Json $entry -Depth 5 -Compress) + ' ] }'
            $txt = [regex]::new('^\s*\{').Replace($txt, "{`n  $hk" + $(if ($txt -match '"\w') { ',' }), 1)
        }
        if (Test-Path -LiteralPath $s) { Copy-Item -LiteralPath $s "$s.claunchpad-bak" -Force }
        [IO.File]::WriteAllText($s, $txt, (New-Object Text.UTF8Encoding $false))
    }
}

if ($Install) {
    Install-ViewerHook
    Remove-Item -LiteralPath (Join-Path $desk 'Claude Kisayol Paneli.lnk') -ErrorAction SilentlyContinue   # eski adı
    Set-PanelLnk (Join-Path $desk 'Claunchpad.lnk')
    Write-Host $L.installed
    if (-not $claudeExe) { Write-Host $L.noClaude -ForegroundColor Yellow }
    return
}

if ($Patrol) { Start-Patrol; return }
if ($PatrolJob) { Invoke-PatrolJob $PatrolJob; return }
if ($Sync) { Sync-Repos $Proj; return }
if ($ViewHost) { Start-ViewerHost $Open $Proj; return }
if ($IdeasHost) { Start-IdeasHost; return }
if ($View) { Open-Viewer $Open $Proj; return }
if ($ViewHook) { Open-Viewer ($hookFiles -join '|') ''; exit 0 }
if ($NoUI) { return }

# ---------- arayüz (V2) ----------
# tek örnek: ikinci açılış ilkini öne getirir (Ctrl+Alt+Space ve tepsi için)
$instName = 'Claunchpad-' + ($regKey -replace '\W', '')
$mutex = New-Object Threading.Mutex $false, $instName
$showEvt = New-Object Threading.EventWaitHandle $false, 'AutoReset', "$instName-show"
$quitEvt = New-Object Threading.EventWaitHandle $false, 'AutoReset', "$instName-quit"   # yeniden başlatma: yeni pencere açılınca eskisi kapanır
try { $own = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $own = $true }
if (-not $own) { [void]$showEvt.Set(); return }
# görev çubuğunda PowerShell grubuna değil kendi düğmesine düşsün
[void][N]::SetCurrentProcessExplicitAppUserModelID('Claunchpad.Panel')

# çizim yardımcıları + kontroller C#'ta: her karede PowerShell'de çizmek yavaş kalırdı
if (-not ('ClButton' -as [type])) {
    Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Drawing2D; using System.Windows.Forms; using System.Runtime.InteropServices;
public static class ClUI {
  public static GraphicsPath Round(RectangleF r, float rad) {
    var p = new GraphicsPath(); float d = Math.Min(rad * 2, Math.Min(r.Width, r.Height));
    if (d <= 0) { p.AddRectangle(r); return p; }
    p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
    p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90); p.CloseFigure(); return p;
  }
  public static Color Mix(Color a, Color b, float t) { return Color.FromArgb(255, (int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t)); }
  public static Color Alpha(Color c, int a) { return Color.FromArgb(Math.Max(0, Math.Min(255, a)), c.R, c.G, c.B); }
  public static void Fill(Graphics g, RectangleF r, float rad, Color c) {
    if (c.IsEmpty || c.A == 0 || r.Width <= 0 || r.Height <= 0) return;
    using (var p = Round(r, rad)) using (var b = new SolidBrush(c)) g.FillPath(b, p);
  }
  public static void Line(Graphics g, RectangleF r, float rad, Color c, float w) {
    if (c.IsEmpty || c.A == 0 || r.Width <= 0 || r.Height <= 0) return;
    using (var p = Round(r, rad)) using (var pen = new Pen(c, w)) g.DrawPath(pen, p);
  }
  public static void Text(Graphics g, string s, Font f, RectangleF r, Color c, TextFormatFlags extra) {
    TextRenderer.DrawText(g, s, f, Rectangle.Round(r), c, TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | extra);
  }
  public static int Width(string s, Font f) { return TextRenderer.MeasureText(s, f, Size.Empty, TextFormatFlags.NoPrefix | TextFormatFlags.SingleLine | TextFormatFlags.NoPadding).Width; }
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, string l);
  [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] static extern int SetWindowTheme(IntPtr h, string app, string id);
  [DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int pid);   // yeniden başlatılan panel öne gelebilsin
  public static void DarkScroll(Control c) { SetWindowTheme(c.Handle, "DarkMode_Explorer", null); }   // koyu kaydırma çubuğu
  public static void Cue(TextBox t, string s) { SendMessage(t.Handle, 0x1501, (IntPtr)1, s); }   // boşken soluk ipucu metni
  // ikonun bir parçasını kare, yumuşak köşeli küçük görsele çevir
  public static Bitmap Tile(Bitmap src, Rectangle part, int size, float rad) {
    var tmp = new Bitmap(size, size);
    using (var g = Graphics.FromImage(tmp)) { g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.HighQuality; g.DrawImage(src, new Rectangle(0, 0, size, size), part, GraphicsUnit.Pixel); }
    var o = new Bitmap(size, size);
    using (var g = Graphics.FromImage(o)) using (var tb = new TextureBrush(tmp)) using (var p = Round(new RectangleF(0, 0, size, size), rad)) { g.SmoothingMode = SmoothingMode.AntiAlias; g.FillPath(tb, p); }
    tmp.Dispose(); return o;
  }
  public static Bitmap Dot(Color c, int s) {
    var b = new Bitmap(s, s); using (var g = Graphics.FromImage(b)) using (var br = new SolidBrush(c)) { g.SmoothingMode = SmoothingMode.AntiAlias; g.FillEllipse(br, 1, 1, s - 2, s - 2); } return b;
  }
}
// düz düğme: Bg dolgu, BgHover üstüne gelince, Line kenar, Glyph = Segoe MDL2 simgesi (metnin solunda)
public class ClButton : Button {
  public static Font GlyphFont = new Font("Segoe MDL2 Assets", 9f);
  public Color Bg { get; set; } public Color BgHover { get; set; } public Color Line { get; set; } public Color Ring { get; set; }
  public float LineWidth { get; set; } public string Glyph { get; set; } public int Radius { get; set; }
  bool hover, down;
  public ClButton() {
    SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
    FlatStyle = FlatStyle.Flat; FlatAppearance.BorderSize = 0; Cursor = Cursors.Hand; Radius = 8; LineWidth = 1; Glyph = "";
    Bg = BgHover = Line = Ring = Color.Empty;
  }
  protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
  protected override void OnMouseLeave(EventArgs e) { hover = false; down = false; Invalidate(); base.OnMouseLeave(e); }
  protected override void OnMouseDown(MouseEventArgs e) { if (e.Button == MouseButtons.Left) { down = true; Invalidate(); } base.OnMouseDown(e); }
  protected override void OnMouseUp(MouseEventArgs e) { down = false; Invalidate(); base.OnMouseUp(e); }
  protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
  protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
  protected override void OnPaintBackground(PaintEventArgs e) { e.Graphics.Clear(Parent != null ? Parent.BackColor : BackColor); }
  protected override void OnPaint(PaintEventArgs e) {
    var g = e.Graphics; g.Clear(Parent != null ? Parent.BackColor : BackColor); g.SmoothingMode = SmoothingMode.AntiAlias;
    Color b = hover && !BgHover.IsEmpty ? BgHover : Bg;
    if (down && !b.IsEmpty) b = ClUI.Mix(b, Color.Black, 0.12f);
    ClUI.Fill(g, new RectangleF(0, 0, Width - 1, Height - 1), Radius, b);
    if (!Line.IsEmpty) { float w = LineWidth; ClUI.Line(g, new RectangleF(w / 2, w / 2, Width - 1 - w, Height - 1 - w), Radius, Line, w); }
    if (Focused && ShowFocusCues && !Ring.IsEmpty) ClUI.Line(g, new RectangleF(1, 1, Width - 3, Height - 3), Radius - 1, Ring, 1.5f);
    var fc = Enabled ? ForeColor : ClUI.Mix(ForeColor, Parent != null ? Parent.BackColor : BackColor, 0.6f);   // GDI metni saydamlık tanımıyor
    var fl = TextFormatFlags.NoPrefix | TextFormatFlags.SingleLine | TextFormatFlags.NoPadding | TextFormatFlags.VerticalCenter;
    int gw = Glyph.Length > 0 ? ClUI.Width(Glyph, GlyphFont) : 0, tw = Text.Length > 0 ? ClUI.Width(Text, Font) : 0;
    int gap = gw > 0 && tw > 0 ? 8 : 0; tw = Math.Min(tw, Width - gw - gap - 12); int x = (Width - gw - gap - tw) / 2;
    if (gw > 0) TextRenderer.DrawText(g, Glyph, GlyphFont, new Rectangle(x, 1, gw, Height), fc, fl);
    if (tw > 0) TextRenderer.DrawText(g, Text, Font, new Rectangle(x + gw + gap, 0, tw, Height), fc, fl | TextFormatFlags.EndEllipsis);
  }
}
// kendi çizdiğimiz alanlar (kenar çubuğu, liste): çift tampon, ok tuşları KeyDown'a gelir
public class ClCanvas : Control {
  public ClCanvas() {
    SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.Selectable, true);
    TabStop = true;
  }
  protected override void OnPaintBackground(PaintEventArgs e) { e.Graphics.Clear(BackColor); }
  protected override bool IsInputKey(Keys k) {
    Keys c = k & Keys.KeyCode;
    if (c == Keys.Up || c == Keys.Down || c == Keys.Left || c == Keys.Right || c == Keys.Home || c == Keys.End || c == Keys.PageUp || c == Keys.PageDown || c == Keys.Enter || c == Keys.Escape) return true;
    if (c == Keys.Tab && (k & Keys.Control) == Keys.Control) return true;
    return base.IsInputKey(k);
  }
  protected override void OnMouseDown(MouseEventArgs e) { Focus(); base.OnMouseDown(e); }
  protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
  protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
}
// menü renkleri temadan
public class ClColors : ProfessionalColorTable {
  public static Color B = Color.FromArgb(31, 31, 35), H = Color.FromArgb(48, 48, 54), L = Color.FromArgb(52, 52, 58), Fg = Color.White, Muted = Color.Gray;
  public override Color ToolStripDropDownBackground { get { return B; } }
  public override Color ImageMarginGradientBegin { get { return B; } }
  public override Color ImageMarginGradientMiddle { get { return B; } }
  public override Color ImageMarginGradientEnd { get { return B; } }
  public override Color MenuBorder { get { return L; } }
  public override Color MenuItemBorder { get { return H; } }
  public override Color MenuItemSelected { get { return H; } }
  public override Color MenuItemSelectedGradientBegin { get { return H; } }
  public override Color MenuItemSelectedGradientEnd { get { return H; } }
  public override Color MenuItemPressedGradientBegin { get { return H; } }
  public override Color MenuItemPressedGradientEnd { get { return H; } }
  public override Color CheckBackground { get { return H; } }
  public override Color CheckSelectedBackground { get { return H; } }
  public override Color CheckPressedBackground { get { return H; } }
  public override Color SeparatorDark { get { return L; } }
  public override Color SeparatorLight { get { return B; } }
}
public class ClRenderer : ToolStripProfessionalRenderer {
  public ClRenderer() : base(new ClColors()) { RoundedEdges = false; }
  protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e) { e.TextColor = e.Item.Enabled ? ClColors.Fg : ClColors.Muted; base.OnRenderItemText(e); }
  protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e) { e.ArrowColor = ClColors.Muted; base.OnRenderArrow(e); }
}
// genel kısayol (Ctrl+Alt+Space): pencere gizliyken de çalışır
public class ClHotkey : NativeWindow {
  [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk);
  [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
  public event EventHandler Pressed; public bool Ok;
  public ClHotkey(uint mod, uint vk) { CreateHandle(new CreateParams()); Ok = RegisterHotKey(Handle, 1, mod, vk); }
  protected override void WndProc(ref Message m) { if (m.Msg == 0x0312 && Pressed != null) Pressed(this, EventArgs.Empty); base.WndProc(ref m); }
  public void Release() { UnregisterHotKey(Handle, 1); DestroyHandle(); }
}
'@
}
[Windows.Forms.Application]::EnableVisualStyles()

# ---------- tema ----------
# düz: koyu / grafit / açık zemin + tek vurgu rengi. Tema, renk, yoğunluk, yazı boyutu değişince panel yeniden başlar
$themes = @{
    dark     = @{ bg = 22, 22, 25;    side = 17, 17, 19;    hover = 31, 31, 35;    sel = 37, 37, 42;    line = 42, 42, 48;    field = 30, 30, 34;    fg = 236, 236, 240; muted = 134, 134, 145; dark = 1 }
    graphite = @{ bg = 40, 41, 45;    side = 33, 34, 38;    hover = 49, 50, 55;    sel = 56, 57, 63;    line = 60, 61, 68;    field = 48, 49, 54;    fg = 236, 236, 240; muted = 156, 157, 166; dark = 1 }
    light    = @{ bg = 252, 252, 252; side = 244, 244, 246; hover = 238, 238, 241; sel = 230, 230, 235; line = 226, 226, 231; field = 245, 245, 247; fg = 28, 28, 32;    muted = 110, 110, 120; dark = 0 }
}
$accents = @(@(236, 120, 70), @(217, 119, 87), @(232, 165, 50), @(60, 175, 120), @(70, 140, 230), @(150, 110, 235), @(225, 90, 150)) | ForEach-Object { [Drawing.Color]::FromArgb($_[0], $_[1], $_[2]) }
$themeName = [string](Get-Pref Theme); if (-not $themes[$themeName]) { $themeName = 'dark' }
$pal = @{}; foreach ($k in $themes[$themeName].Keys) { $v = $themes[$themeName][$k]; $pal[$k] = $(if ($v -is [array]) { [Drawing.Color]::FromArgb($v[0], $v[1], $v[2]) } else { $v }) }
$accent = ConvertFrom-Hex (Get-Pref Accent); if (-not $accent) { $accent = $accents[0] }
$white = [Drawing.Color]::White; $none = [Drawing.Color]::Empty
$fsKey = [string](Get-Pref FontSize); $scale = $(switch ($fsKey) { 's' { 0.92 } 'l' { 1.12 } default { 1.0 } })
$compact = (Get-Pref Density) -eq 'compact'
$showBranch = (Get-Pref ShowBranch) -ne '0'   # satırda git dalı, varsayılan açık
# satırda hesap rozeti: ayarlanmadıysa birden çok hesap varsa açık
$showAcc = $(if ($null -ne (Get-Pref ShowAcc)) { (Get-Pref ShowAcc) -eq '1' } else { @(Get-Accs).Count -gt 1 })
function New-Font([float]$size, [string]$face = 'Segoe UI') { New-Object Drawing.Font $face, ($size * $scale) }
$fTitle = New-Font 15 'Segoe UI Semibold'; $fBig = New-Font 24 'Segoe UI Semibold'; $fBrand = New-Font 11.5 'Segoe UI Semibold'
$fName  = New-Font 10 'Segoe UI Semibold'; $fSub = New-Font 8.5; $fSide = New-Font 9.5; $fSideB = New-Font 9.5 'Segoe UI Semibold'
$fCap   = New-Font 7.5 'Segoe UI Semibold'; $fBtn = New-Font 9 'Segoe UI Semibold'; $fMenu = New-Object Drawing.Font 'Segoe UI', 9.5
$fIco   = New-Font 9.5 'Segoe MDL2 Assets'; $fIcoS = New-Font 8 'Segoe MDL2 Assets'; $fIcoB = New-Font 14 'Segoe MDL2 Assets'
[ClButton]::GlyphFont = New-Font 9 'Segoe MDL2 Assets'
$glyph = @{ add = [string][char]0xE710; more = [string][char]0xE712; gear = [string][char]0xE713; search = [string][char]0xE721; play = [string][char]0xE768; video = [string][char]0xE714
            pin = [string][char]0xE840; sort = [string][char]0xE8CB; branch = [string][char]0xE8AB; hist = [string][char]0xE81C; key = [string][char]0xE765; folder = [string][char]0xE8B7; web = [string][char]0xE774 }
$tfL = [Windows.Forms.TextFormatFlags]'EndEllipsis, NoPadding'; $tfR = [Windows.Forms.TextFormatFlags]'Right, NoPadding'; $tfC = [Windows.Forms.TextFormatFlags]'HorizontalCenter, EndEllipsis'
$tfP = [Windows.Forms.TextFormatFlags]'PathEllipsis, NoPadding'
$hand = [Windows.Forms.Cursors]::Hand; $arrow = [Windows.Forms.Cursors]::Default
$rowH = [int]($(if ($compact) { 44 } else { 58 }) * $scale); $sideW = [int](228 * $scale); $mx = 28   # ana alan kenar boşluğu
[ClColors]::B = $(if ($pal.dark) { $pal.field } else { $white }); [ClColors]::H = $pal.sel; [ClColors]::L = $pal.line; [ClColors]::Fg = $pal.fg; [ClColors]::Muted = $pal.muted
[Windows.Forms.ToolStripManager]::Renderer = New-Object ClRenderer
function RF([float]$x, [float]$y, [float]$w, [float]$h) { New-Object Drawing.RectangleF $x, $y, $w, $h }
function Get-Cref($c) { $c.R + $c.G * 256 + $c.B * 65536 }
# başlık çubuğu temayla aynı renkte (Windows 11)
function Set-Title([IntPtr]$h) {
    $v = [int]$pal.dark; [void][N]::DwmSetWindowAttribute($h, 20, [ref]$v, 4)
    $c = Get-Cref $pal.side; [void][N]::DwmSetWindowAttribute($h, 35, [ref]$c, 4); $c = Get-Cref $pal.fg; [void][N]::DwmSetWindowAttribute($h, 36, [ref]$c, 4)
}
function Set-DoubleBuffer($c) { $c.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance').SetValue($c, $true, $null) }

# ---------- pencere ----------
$f = New-Object Windows.Forms.Form -Property @{ Text = 'Claunchpad'; ClientSize = '960,640'; StartPosition = 'CenterScreen'; BackColor = $pal.bg; ForeColor = $pal.fg
    Font = $fSub; AllowDrop = $true; MinimumSize = '760,500'; KeyPreview = $true }
Set-DoubleBuffer $f
$app = Get-ClaudeBitmap; $f.Icon = [Drawing.Icon]::FromHandle($app.GetHicon())
$f.Add_HandleCreated({ param($s) Set-Title $s.Handle })
$b = [string](Get-Pref Bounds) -split ','   # son pencere yeri/boyutu; ekran dışındaysa ortala
if ($b.Count -eq 4) { $r = New-Object Drawing.Rectangle ([int]$b[0]), ([int]$b[1]), ([int]$b[2]), ([int]$b[3])
    if ([Windows.Forms.Screen]::AllScreens | Where-Object { $_.WorkingArea.IntersectsWith($r) }) { $f.StartPosition = 'Manual'; $f.Bounds = $r } }
$tip = New-Object Windows.Forms.ToolTip

function New-Btn($text, [int]$x, [int]$y, [int]$w, [int]$h = 34, $anchor = 'Top,Left', [string]$kind = 'default', [string]$gl = '') {
    $b = New-Object ClButton -Property @{ Text = $text; Left = $x; Top = $y; Width = $w; Height = $h; Anchor = $anchor; Font = $fBtn; Glyph = $gl }
    Set-BtnKind $b $kind; $b
}
function Set-BtnKind($b, [string]$kind) {
    switch ($kind) {
        'primary' { $b.Bg = $accent; $b.BgHover = [ClUI]::Mix($accent, $white, 0.12); $b.ForeColor = $white; $b.Line = $none; $b.Ring = $pal.fg }
        'ghost'   { $b.Bg = $none; $b.BgHover = $pal.hover; $b.ForeColor = $pal.muted; $b.Line = $none; $b.Ring = $accent }
        default   { $b.Bg = $pal.field; $b.BgHover = $pal.hover; $b.ForeColor = $pal.fg; $b.Line = $pal.line; $b.Ring = $accent }
    }
    $b.Invalidate()
}
function New-Text($text, $x, $y, $font = $fSide, $color = $pal.fg) {
    New-Object Windows.Forms.Label -Property @{ Text = $text; Left = $x; Top = $y; AutoSize = $true; Font = $font; ForeColor = $color; BackColor = 'Transparent'; UseMnemonic = $false }
}
# yuvarlak köşeli giriş kutusu: çerçevesiz TextBox + kendi çizdiğimiz zemin (odaklanınca vurgu renginde kenar)
function New-Input($parent, [int]$x, [int]$y, [int]$w, [int]$h, $anchor = 'Top,Left', [int]$pad = 12, [switch]$Multi) {
    $p = New-Object Windows.Forms.Panel -Property @{ Left = $x; Top = $y; Width = $w; Height = $h; Anchor = $anchor; BackColor = $parent.BackColor }
    Set-DoubleBuffer $p
    $tb = New-Object Windows.Forms.TextBox -Property @{ BorderStyle = 'None'; BackColor = $pal.field; ForeColor = $pal.fg; Font = $fSide; Multiline = [bool]$Multi; Anchor = 'Top,Left,Right' }
    if ($Multi) { $tb.SetBounds($pad, 9, $w - $pad - 10, $h - 18); $tb.ScrollBars = 'Vertical'; $tb.AcceptsReturn = $true } else { $tb.SetBounds($pad, [int](($h - $tb.PreferredHeight) / 2) + 1, $w - $pad - 12, 0) }
    $p.Add_Paint({ param($s, $e) $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $t = $s.Controls[0]
        [ClUI]::Fill($g, (RF 0 0 ($s.Width - 1) ($s.Height - 1)), 8, $pal.field)
        [ClUI]::Line($g, (RF 0.5 0.5 ($s.Width - 2) ($s.Height - 2)), 8, $(if ($t.Focused) { $accent } else { $pal.line }), 1)
        if ($s.Tag) { [ClUI]::Text($g, $s.Tag, $fIco, (RF 13 0 20 $s.Height), $pal.muted, 0) } })   # Tag: soldaki simge
    $tb.Add_GotFocus({ param($s) $s.Parent.Invalidate() }); $tb.Add_LostFocus({ param($s) $s.Parent.Invalidate() })
    $tb.Add_KeyDown({ param($s, $e) if ($e.Control -and $e.KeyCode -eq 'A') { $s.SelectAll(); $e.SuppressKeyPress = $true } })
    $p.Controls.Add($tb); $parent.Controls.Add($p); $tb
}
# seçeneklerden biri seçili (vurgu renginde) düğme grubu
function New-Choice($parent, [int]$x, [int]$y, [int]$w, $opts, $cur, [scriptblock]$pick) {
    $grp = New-Object Collections.ArrayList; $bw = [int](($w - 4 * ($opts.Count - 1)) / $opts.Count)
    foreach ($o in $opts) {
        $b = New-Btn $o[1] $x $y $bw 32 'Top,Left' $(if ([string]$o[0] -eq [string]$cur) { 'primary' } else { 'default' })
        $b.Tag = @{ v = $o[0]; grp = $grp; pick = $pick }
        $b.Add_Click({ param($s) foreach ($m in $s.Tag.grp) { Set-BtnKind $m $(if ($m -eq $s) { 'primary' } else { 'default' }) }; & $s.Tag.pick $s.Tag.v })
        [void]$grp.Add($b); $parent.Controls.Add($b); $x += $bw + 4
    }
}

# ---------- durum ----------
$rows = @(); $allRows = @(); $tabCounts = @{}; $sel = -1; $scroll = 0; $query = ''
$hover = @{ i = -1; part = '' }; $press = $null; $sbDrag = $null; $dropRow = -1; $dropTab = -1
$drag = @{ on = $false; i = -1; x = 0; y = 0; off = 0; ins = -1; tab = 0 }      # proje sürükleme: sıra ya da sekme
$tdrag = @{ on = $false; id = -1; ins = -1; y0 = 0 }; $tpress = $null           # sekme sürükleme: sıra
$sideHover = -2; $menuTab = 0; $icons = @{}; $launched = @{}; $lastRefresh = [DateTime]::MinValue; $quitting = $false
$trayOn = (Get-Pref Tray) -eq '1' -or $Tray; $hotkeyOn = (Get-Pref Hotkey) -ne '0'
$sortMode = [string](Get-Pref Sort); if ($sortMode -notin 'manual', 'recent', 'name') { $sortMode = 'manual' }
$order0 = @(([string](Get-Pref TabOrder)) -split ',' | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ } | Where-Object { $_ -lt $tabCount } | Select-Object -Unique)
$tabOrder = New-Object Collections.ArrayList; foreach ($i in $(if ($order0.Count) { $order0 } else { 0..($tabCount - 1) })) { [void]$tabOrder.Add($i) }
if ($curTab -notin $tabOrder) { $curTab = $tabOrder[0] }
function Sel { if ($sel -ge 0 -and $sel -lt $rows.Count) { $rows[$sel] } }
function Get-TabName([int]$id) { if ($id -lt $tabNames.Count -and $tabNames[$id]) { $tabNames[$id] } else { $L.acc -f ($id + 1) } }

# ---------- yerleşim ----------
$side = New-Object ClCanvas -Property @{ Dock = 'Left'; Width = $sideW; BackColor = $pal.side; AccessibleName = $L.tabsCap }
$x0 = $sideW + $mx; $W = $f.ClientSize.Width; $H = $f.ClientSize.Height
$bAll  = New-Btn $L.openAll ($W - $mx - 122) 20 122 32 'Top,Right' 'default' $glyph.play
$bSort = New-Btn '' ($W - $mx - 122 - 8 - 124) 20 124 32 'Top,Right' 'ghost' $glyph.sort
$search = New-Input $f $x0 70 ($W - $x0 - $mx) 40 'Top,Left,Right' 38
$search.Parent.Tag = $glyph.search; $search.Font = $fSide; $search.AccessibleName = $L.search
$list = New-Object ClCanvas -Property @{ Left = $x0 - 10; Top = 122; Width = $W - $x0 - $mx + 20; Height = $H - 122 - 66; Anchor = 'Top,Bottom,Left,Right'
    BackColor = $pal.bg; AllowDrop = $true; AccessibleName = 'Projects' }
$bAdd = New-Btn $L.add $x0 ($H - 52) 140 34 'Bottom,Left' 'primary' $glyph.add
$bNew = New-Btn $L.new ($x0 + 148) ($H - 52) 128 34 'Bottom,Left' 'default'
$bView = New-Btn $L.viewer ($x0 + 284) ($H - 52) 128 34 'Bottom,Left' 'default' $glyph.video; $tip.SetToolTip($bView, $L.viewTip); $bView.Add_Click({ Open-Viewer '' '' })
$bIdeas = New-Btn $L.ideas ($x0 + 420) ($H - 52) 128 34 'Bottom,Left' 'default' ([string][char]0xEA80); $tip.SetToolTip($bIdeas, $L.ideasTip); $bIdeas.Add_Click({ Open-Ideas })
$bPatrol = New-Btn $L.patrolOff ($W - $mx - 250) ($H - 52) 250 34 'Bottom,Right' 'default'; $tip.SetToolTip($bPatrol, $L.patrolDesc)
# dar pencerede Fikirler düğmesinin üstüne binmesin: sağ kenar sabit, genişlik kalan yere göre
$patrolW = $bPatrol.Width
$fitPatrol = { $r = $bPatrol.Right; $w = [Math]::Max(110, [Math]::Min($patrolW, $r - $bIdeas.Right - 8)); if ($w -ne $bPatrol.Width) { $bPatrol.SetBounds($r - $w, $bPatrol.Top, $w, $bPatrol.Height) } }; $f.Add_Resize($fitPatrol); $f.Add_Shown($fitPatrol)
$tip.SetToolTip($bAdd, "$($L.pickAdd)  (Ctrl+O)"); $tip.SetToolTip($bNew, "$($L.new)  (Ctrl+N)"); $tip.SetToolTip($bAll, "$($L.openAll)  (Ctrl+Shift+Enter)")
$edit = New-Object Windows.Forms.TextBox -Property @{ BorderStyle = 'None'; Visible = $false; BackColor = $pal.field; ForeColor = $pal.fg }   # satır içi yeniden adlandırma
$editCtx = @{ kind = ''; obj = $null }
function Update-SortBtn { $bSort.Text = ($L.sortNames -split '\|')[@('manual', 'recent', 'name').IndexOf($sortMode)]; $tip.SetToolTip($bSort, $L.sortLbl) }
Update-SortBtn

# başlık ve alt bilgi zemine çizilir
$f.Add_Paint({ param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $x = $x0
    $title = $(if ($query) { $L.results } else { Get-TabName $curTab })
    if (-not $query) { $c = Get-TabCol $curTab; $b = New-Object Drawing.SolidBrush $c; $g.FillEllipse($b, $x, 33, 10, 10); $b.Dispose(); $x += 20 }
    $tw = [Math]::Min([ClUI]::Width($title, $fTitle), $bSort.Left - $x - 60)
    [ClUI]::Text($g, $title, $fTitle, (RF $x 18 ($tw + 4) 40), $pal.fg, $tfL)
    [ClUI]::Text($g, [string]$rows.Count, $fSide, (RF ($x + $tw + 10) 21 50 40), $pal.muted, $tfL)
    $hy = $f.ClientSize.Height - 52; $hx = $bView.Right + 16
    $hw = $bPatrol.Left - 16 - $hx   # sığmıyorsa hiç çizilmez ("..." kalıntısı kalmasın)
    if ([ClUI]::Width($L.hint, $fSub) -le $hw) { [ClUI]::Text($g, $L.hint, $fSub, (RF $hx $hy $hw 34), $pal.muted, $tfR) }
})

# ---------- kenar çubuğu: sekmeler ----------
function Get-SideLayout {
    $out = New-Object Collections.ArrayList; $h = [int](34 * $scale); $y = 84; $w = $sideW - 20
    foreach ($id in $tabOrder) { [void]$out.Add(@{ id = $id; r = (RF 10 $y $w $h) }); $y += $h + 2 }
    [void]$out.Add(@{ id = -1; r = (RF 10 $y $w $h) })
    [void]$out.Add(@{ id = -3; r = (RF 10 ($side.Height - $h - 14) $w $h) })
    [void]$out.Add(@{ id = -4; r = (RF ($sideW - 62) 58 44 20) })   # SEKMELER satırında: tüm sekmelerin hesabı
    $out
}
function Hit-Side($pt) { foreach ($t in Get-SideLayout) { if ($t.r.Contains([float]$pt.X, [float]$pt.Y)) { return $t.id } }; -2 }   # id, -1 = yeni, -3 = ayarlar, -4 = tüm hesaplar, -2 = boş
# tüm sekmeler aynı hesaptaysa o hesap, değilse -1 (karışık)
function Get-AllAcc { $a = @($tabOrder | ForEach-Object { Get-TabAcc $_ } | Sort-Object -Unique); if ($a.Count -eq 1) { $a[0] } else { -1 } }
# hesap listesi Add-AccItems'tan; menü öğesinin açılır listesi tek başına gösterilir (iki tık olmasın)
$allAccItem = New-Object Windows.Forms.ToolStripMenuItem; $allAccItem.DropDown.Font = $fMenu
function Show-AllAcc($pt) {
    Add-AccItems $allAccItem (Get-AllAcc) $false { param($a) Try-Do { if ($a) { Initialize-AccDir $a }; foreach ($t in @($tabOrder)) { if ((Get-TabAcc $t) -ne $a) { Set-TabAcc $t $a } } }; $side.Invalidate() }
    $allAccItem.DropDown.Show($side, $pt)
}
function Get-TabIns([int]$y) { $h = [int](34 * $scale) + 2; [Math]::Max(0, [Math]::Min($tabOrder.Count, [int][Math]::Floor(($y - 84) / $h + 0.5))) }
$side.Add_Paint({ param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'
    $g.DrawImage($app, (RF 20 22 24 24))
    $bw = [ClUI]::Width('Claunchpad', $fBrand)
    [ClUI]::Text($g, 'Claunchpad', $fBrand, (RF 52 20 ($bw + 4) 28), $pal.fg, $tfL)
    [ClUI]::Fill($g, (RF (56 + $bw) 27 24 15), 4, [ClUI]::Alpha($accent, 48)); [ClUI]::Text($g, 'V2', $fCap, (RF (56 + $bw) 27 24 15), $accent, $tfC)
    [ClUI]::Text($g, $L.tabsCap, $fCap, (RF 22 60 150 18), $pal.muted, $tfL)
    foreach ($t in Get-SideLayout) {
        $r = $t.r; $hov = $t.id -eq $sideHover -and -not $tdrag.on
        $on = $(if ($t.id -eq -3) { $pSet.Visible } else { $t.id -eq $curTab -and -not $pSet.Visible -and -not $query })
        if ($tdrag.on -and $t.id -eq $tdrag.id) { [ClUI]::Fill($g, $r, 6, $pal.hover) }
        elseif ($on) { [ClUI]::Fill($g, $r, 6, $pal.sel) } elseif ($hov -or ($dropTab -ge 0 -and $t.id -eq $dropTab)) { [ClUI]::Fill($g, $r, 6, $pal.hover) }
        if ($dropTab -ge 0 -and $t.id -eq $dropTab) { [ClUI]::Line($g, $r, 6, $accent, 1.5) }
        if ($t.id -eq -4) {   # C1 ▾ (karışıksa C* ▾); satır rozetiyle aynı renk
            $a = Get-AllAcc; [ClUI]::Fill($g, $r, $r.Height / 2, $(if ($a -ge 0) { $tabCols[$a % $tabCols.Count] } else { $pal.hover }))
            [ClUI]::Text($g, "C$(if ($a -ge 0) { $a + 1 } else { '*' }) $([char]0x25BE)", $fSub, $r, $(if ($a -ge 0) { $white } else { $pal.fg }), $tfC)
        } elseif ($t.id -ge 0) {
            $b = New-Object Drawing.SolidBrush (Get-TabCol $t.id); $g.FillEllipse($b, $r.X + 13, $r.Y + $r.Height / 2 - 4, 8, 8); $b.Dispose()
            [ClUI]::Text($g, (Get-TabName $t.id), $(if ($on) { $fSideB } else { $fSide }), (RF ($r.X + 31) $r.Y ($r.Width - 70) $r.Height), $(if ($on) { $pal.fg } else { [ClUI]::Mix($pal.fg, $pal.side, 0.18) }), $tfL)
            [ClUI]::Text($g, [string][int]$tabCounts[$t.id], $fSub, (RF ($r.Right - 44) $r.Y 32 $r.Height), $pal.muted, $tfR)
            if ($on -and $side.Focused) { [ClUI]::Line($g, $r, 6, [ClUI]::Alpha($accent, 200), 1.2) }
        } else {
            $gl = $(if ($t.id -eq -1) { $glyph.add } else { $glyph.gear }); $tx = $(if ($t.id -eq -1) { $L.newTabS } else { $L.settings })
            $c = $(if ($on -or $hov) { $pal.fg } else { $pal.muted })
            [ClUI]::Text($g, $gl, $fIcoS, (RF ($r.X + 12) ($r.Y + 1) 16 $r.Height), $c, 0)
            [ClUI]::Text($g, $tx, $fSide, (RF ($r.X + 31) $r.Y ($r.Width - 40) $r.Height), $c, $tfL)
        }
    }
    if ($tdrag.on) { $y = 84 + $tdrag.ins * ([int](34 * $scale) + 2) - 1; [ClUI]::Fill($g, (RF 12 ($y - 1) ($sideW - 24) 2), 1, $accent) }
    $pen = New-Object Drawing.Pen $pal.line; $g.DrawLine($pen, $sideW - 1, 0, $sideW - 1, $side.Height); $pen.Dispose()
})
$side.Add_MouseDown({ param($s, $e) $h = Hit-Side $e.Location; $script:tpress = $(if ($e.Button -eq 'Left' -and $h -ge 0) { @{ id = $h; pt = $e.Location } }) })
$side.Add_MouseMove({ param($s, $e)
    $d = [Windows.Forms.SystemInformation]::DragSize
    if ($tpress -and -not $tdrag.on -and [Math]::Abs($e.Y - $tpress.pt.Y) -gt $d.Height) { $tdrag.on = $true; $tdrag.id = $tpress.id }
    if ($tdrag.on) { $tdrag.ins = Get-TabIns $e.Y; $side.Invalidate(); return }
    $h = Hit-Side $e.Location
    if ($h -ne $sideHover) { $script:sideHover = $h; $side.Invalidate()
        $tip.SetToolTip($side, $(if ($h -ge 0) { $L.tabTip } elseif ($h -eq -1) { "$($L.newTabS)  (Ctrl+T)" } elseif ($h -eq -4) { $L.allAccTip } else { '' })) }
    $side.Cursor = $(if ($h -ge -4 -and $h -ne -2) { $hand } else { $arrow }) })
$side.Add_MouseLeave({ $script:sideHover = -2; $side.Invalidate() })
$side.Add_MouseUp({ param($s, $e)
    $p = $tpress; $script:tpress = $null
    if ($tdrag.on) { $tdrag.on = $false
        $from = $tabOrder.IndexOf($tdrag.id); $to = $tdrag.ins; if ($to -gt $from) { $to-- }
        if ($to -ne $from) { $tabOrder.RemoveAt($from); $tabOrder.Insert($to, $tdrag.id); Set-Pref TabOrder ($tabOrder -join ',') }
        $side.Invalidate(); return }
    $h = Hit-Side $e.Location
    if ($e.Button -eq 'Right' -and $h -ge 0) { $script:menuTab = $h; $tabMenu.Show($side, $e.Location); return }
    if ($e.Button -ne 'Left') { return }
    if ($h -ge 0) { Switch-Tab $h } elseif ($h -eq -1) { New-Tab } elseif ($h -eq -3) { Show-Settings } elseif ($h -eq -4) { Show-AllAcc $e.Location } })
$side.Add_DoubleClick({ $h = Hit-Side $side.PointToClient([Windows.Forms.Cursor]::Position); if ($h -ge 0) { Start-TabEdit $h } })

function Switch-Tab([int]$id) {
    Hide-Settings; $script:curTab = $id; Set-Pref TabAlt $id; $script:sel = 0; $script:scroll = 0
    if ($search.Text) { $search.Text = '' } else { Apply-Filter }
}
function Step-Tab([int]$d) { $i = $tabOrder.IndexOf($curTab); Switch-Tab $tabOrder[(($i + $d) % $tabOrder.Count + $tabOrder.Count) % $tabOrder.Count] }
function New-Tab {
    $i = $script:tabCount; $script:tabCount++; $script:tabNames += ($L.acc -f ($i + 1)); [void]$tabOrder.Add($i)
    Set-Pref TabCount $tabCount; Set-Pref "Acc$($i + 1)" $tabNames[$i]; Set-Pref TabOrder ($tabOrder -join ',')
    Switch-Tab $i; Start-TabEdit $i
}
function Start-TabEdit([int]$id) { $r = (Get-SideLayout | Where-Object { $_.id -eq $id }).r; Start-Edit $side (RF ($r.X + 26) $r.Y ($r.Width - 64) $r.Height) (Get-TabName $id) $fSideB 'tab' $id }

# satır içi düzenleme (sekme ve proje adı): Enter kaydeder, Esc vazgeçer, başka yere tıklamak kaydeder
function Start-Edit($parent, $r, [string]$text, $font, [string]$kind, $obj) {
    End-Edit $true
    $edit.Parent = $parent; $edit.Font = $font; $edit.Text = $text; $editCtx.kind = $kind; $editCtx.obj = $obj
    $box = RF ($r.X - 6) ($r.Y + ($r.Height - $edit.PreferredHeight) / 2 - 4) ($r.Width + 6) ($edit.PreferredHeight + 8); $editCtx.box = $box
    $edit.SetBounds([int]$r.X, [int]($box.Y + 4), [int]$r.Width - 4, 0)
    $parent.Invalidate(); $edit.Visible = $true; $edit.BringToFront(); [void]$edit.Focus(); $edit.SelectAll()
}
function End-Edit([bool]$ok) {
    if (-not $edit.Visible) { return }
    $k = $editCtx.kind; $o = $editCtx.obj; $v = $edit.Text.Trim(); $edit.Visible = $false   # önce gizle: Leave ikinci kez çağırmasın
    $back = $edit.Parent; $editCtx.kind = ''; [void]$back.Focus(); $back.Invalidate()
    if (-not $ok -or -not $v) { return }
    if ($k -eq 'tab') { Set-Pref "Acc$($o + 1)" $v; $script:tabNames[$o] = $v; $side.Invalidate(); $f.Invalidate() }
    elseif ($v -cne $o.Name) { Try-Do { Rename-Project $o $v } }
}
$edit.Add_KeyDown({ param($s, $e)
    if ($e.KeyCode -eq 'Enter') { End-Edit $true; $e.SuppressKeyPress = $true } elseif ($e.KeyCode -eq 'Escape') { End-Edit $false; $e.SuppressKeyPress = $true }
    elseif ($e.Control -and $e.KeyCode -eq 'A') { $s.SelectAll(); $e.SuppressKeyPress = $true } })
$edit.Add_Leave({ End-Edit $true })
# düzenleme kutusunun çerçevesi, üzerinde olduğu alana çizilir
function Draw-EditBox($g, $canvas) { if ($edit.Visible -and $edit.Parent -eq $canvas) { [ClUI]::Fill($g, $editCtx.box, 6, $pal.field); [ClUI]::Line($g, $editCtx.box, 6, $accent, 1.2) } }
$side.Add_Paint({ param($s, $e) $e.Graphics.SmoothingMode = 'AntiAlias'; Draw-EditBox $e.Graphics $side })

# sekmeye sağ tık: ad, renk, Claude hesabı, hepsini aç, sil
$tabMenu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin = $false; Font = $fMenu }
$tRen = $tabMenu.Items.Add($L.mRen); $tRen.ShortcutKeyDisplayString = 'F2'; $tRen.Add_Click({ Start-TabEdit $menuTab })
$tCol = $tabMenu.Items.Add($L.mColor)
$tAcc = $tabMenu.Items.Add($L.tabAcc)
$tOpen = $tabMenu.Items.Add($L.tOpen); $tOpen.Add_Click({ Open-Many @($allRows | Where-Object { $_.Tab -eq $menuTab }) })
[void]$tabMenu.Items.Add('-')
$tDel = $tabMenu.Items.Add($L.tDel)
$tDel.Add_Click({ $id = $menuTab; $tabOrder.Remove($id); Set-Pref TabOrder ($tabOrder -join ','); if ($curTab -eq $id) { Switch-Tab $tabOrder[0] } else { $side.Invalidate() } })
$tabMenu.Add_Opening({
    $tDel.Enabled = -not $tabCounts[$menuTab] -and $tabOrder.Count -gt 1; $tOpen.Enabled = [bool]$tabCounts[$menuTab]
    Add-ColorItems $tCol (Get-TabCol $menuTab) $false { param($c) $id = $menuTab
        if ($c) { Set-Pref "TabColor$($id + 1)" (ConvertTo-Hex $c) } else { Remove-Pref "TabColor$($id + 1)" }
        $colCache.Remove($id)
        # masaüstü ikonlarının çerçevesi sekme rengini taşır
        Try-Do { foreach ($it in @($allRows | Where-Object { $_.Tab -eq $id -and $_.Exists })) { Set-Shortcut $it.Dir $it.Name $it.Tab } } }
    Add-AccItems $tAcc (Get-TabAcc $menuTab) $false { param($a) if ($a -ne (Get-TabAcc $menuTab)) { $tab = $menuTab; Try-Do { if ($a) { Initialize-AccDir $a }; Set-TabAcc $tab $a } } } })
# hesap alt menüsü: mevcut hesaplar + yeni ayrı hesap; $useTab = "sekmenin hesabı" seçeneği (-1, projeler için)
function Add-AccItems($item, [int]$cur, [bool]$useTab, [scriptblock]$pick) {
    $item.DropDownItems.Clear(); $script:accPick = $pick
    if ($useTab) { $m = $item.DropDownItems.Add($L.accTab); $m.Tag = -1; $m.Checked = $cur -lt 0; $m.Add_Click({ param($s) & $accPick $s.Tag }); [void]$item.DropDownItems.Add('-') }
    $accs = @(@(Get-Accs) + [Math]::Max(0, $cur) | Sort-Object -Unique)
    foreach ($a in @($accs) + ($accs[-1] + 1)) {   # son: yeni ayrı hesap
        $t = $(if ($a -eq 0) { $L.accMain } elseif ($a -in $accs) { $L.accSep -f ($a + 1) } else { $L.accNew })
        if ($a -in $accs) { $em = Get-AccEmail $a; if ($em) { $t += "   ·   $em" } }   # e-posta yalnızca burada görünür
        $m = $item.DropDownItems.Add($t); $m.Tag = $a; $m.Checked = $a -eq $cur
        $m.Add_Click({ param($s) & $accPick $s.Tag })
    }
}
# renk alt menüsü: palet + özel renk; $useTab = "sekmenin rengi" seçeneği (projeler için)
function Add-ColorItems($item, $cur, [bool]$useTab, [scriptblock]$pick) {
    $item.DropDownItems.Clear(); $names = $L.colNames -split '\|'; $script:colorPick = $pick
    if ($useTab) { $m = $item.DropDownItems.Add($L.colTab); $m.Tag = 'tab'; $m.Add_Click({ & $colorPick $null }); [void]$item.DropDownItems.Add('-') }
    for ($i = 0; $i -lt $tabCols.Count; $i++) {
        $c = $tabCols[$i]; $m = $item.DropDownItems.Add($names[$i], [ClUI]::Dot($c, 14)); $m.Tag = $c
        $m.Checked = $cur -and $c.ToArgb() -eq $cur.ToArgb(); $m.Add_Click({ param($s) & $colorPick $s.Tag })
    }
    [void]$item.DropDownItems.Add('-')
    $m = $item.DropDownItems.Add($L.colCustom); $m.Tag = $cur
    $m.Add_Click({ param($s) $d = New-Object Windows.Forms.ColorDialog -Property @{ FullOpen = $true; AnyColor = $true }; if ($s.Tag) { $d.Color = $s.Tag }
        if ($d.ShowDialog($f) -eq 'OK') { & $colorPick ([Drawing.Color]::FromArgb(255, $d.Color.R, $d.Color.G, $d.Color.B)) } })
}

# ---------- proje listesi ----------
function Get-ListHeight { $rows.Count * $rowH }
function Set-Scroll([double]$v) {
    if ($edit.Visible -and $edit.Parent -eq $list) { End-Edit $true }
    $script:scroll = [int][Math]::Max(0, [Math]::Min([Math]::Max(0, (Get-ListHeight) - $list.Height), $v)); $list.Invalidate()
}
function Select-Row([int]$j) {
    if (-not $rows.Count) { return }
    $script:sel = [Math]::Max(0, [Math]::Min($rows.Count - 1, $j)); $top = $sel * $rowH
    if ($top -lt $scroll) { Set-Scroll $top } elseif ($top + $rowH -gt $scroll + $list.Height) { Set-Scroll ($top + $rowH - $list.Height) } else { $list.Invalidate() }
    $list.AccessibleDescription = "$((Sel).Name), $((Sel).Dir)"
}
# satırın parçaları; çizim ve tıklama aynı yerleşimi kullanır
function Get-RowLayout([float]$top) {
    $w = $list.ClientSize.Width - 8; $cy = $top + $rowH / 2; $is = [int]($(if ($compact) { 24 } else { 34 }) * $scale); $bs = [int](30 * $scale)
    $lay = @{ Row = (RF 0 ($top + 2) $w ($rowH - 4)); Icon = (RF 12 ($cy - $is / 2) $is $is); Cy = $cy; TextX = 12 + $is + 14 }
    # düğmeler hep görünür: Öncelik, Test, Klasör, Claude ▶, ⋯
    $lay.More = RF ($w - 8 - $bs) ($cy - $bs / 2) $bs $bs
    $rw = [int](92 * $scale); $dw = [int](82 * $scale); $tw = [int](64 * $scale)
    $ax = $lay.More.X; if ($showAcc) { $aw = [int](28 * $scale); $ah = [int](18 * $scale); $ax -= 6 + $aw; $lay.Acc = RF $ax ($cy - $ah / 2) $aw $ah }   # hesap rozeti: ▶ ile ⋯ arasında, hep aynı sütunda
    $lay.Run = RF ($ax - 6 - $rw) ($cy - $bs / 2) $rw $bs
    $lay.Dir = RF ($lay.Run.X - 6 - $dw) ($cy - $bs / 2) $dw $bs
    $lay.Test = RF ($lay.Dir.X - 6 - $tw) ($cy - $bs / 2) $tw $bs
    $pw = [int](84 * $scale); $lay.Prio = RF ($lay.Test.X - 6 - $pw) ($cy - $bs / 2) $pw $bs
    $lay.MetaR = $lay.Prio.X - 14
    $lay
}
function Hit-List($pt) {   # @{ i; part = Run|More|Icon|Row } ya da $null
    $i = [int][Math]::Floor(($pt.Y + $scroll) / $rowH); if ($i -lt 0 -or $i -ge $rows.Count) { return }
    $lay = Get-RowLayout ($i * $rowH - $scroll); $x = [float]$pt.X; $y = [float]$pt.Y
    if (-not $lay.Row.Contains($x, $y)) { return }
    foreach ($k in 'Run', 'Dir', 'Test', 'Prio', 'More', 'Icon') { if ($lay[$k].Contains($x, $y)) { return @{ i = $i; part = $k } } }
    @{ i = $i; part = 'Row' }
}
$culture = [Globalization.CultureInfo]::GetCultureInfo($(if ($lang -eq 'tr') { 'tr-TR' } else { 'en-US' }))
function Format-Ago([DateTime]$t) {
    $m = ((Get-Date) - $t).TotalMinutes; $a = $L.ago -split '\|'
    if ($m -lt 1) { $a[0] } elseif ($m -lt 60) { $a[1] -f [int][Math]::Floor($m) } elseif ($m -lt 1440) { $a[2] -f [int][Math]::Floor($m / 60) }
    elseif ($m -lt 10080) { $a[3] -f [int][Math]::Floor($m / 1440) } elseif ($m -lt 40320) { $a[4] -f [int][Math]::Floor($m / 10080) } else { $t.ToString('d MMM', $culture) }
}
function Draw-Row($g, $it, [float]$top, [int]$i, [bool]$lifted) {
    $lay = Get-RowLayout $top; $r = $lay.Row; $cy = $lay.Cy
    $isSel = $i -eq $sel; $isHov = $i -eq $hover.i -and -not $drag.on -and -not $lifted
    if ($lifted) { if ($pal.dark) { [ClUI]::Fill($g, (RF ($r.X + 2) ($r.Y + 4) $r.Width $r.Height), 8, [ClUI]::Alpha([Drawing.Color]::Black, 90)) }
        [ClUI]::Fill($g, $r, 8, $pal.sel); [ClUI]::Line($g, $r, 8, $pal.line, 1) }
    elseif ($isSel) { [ClUI]::Fill($g, $r, 8, $pal.sel) } elseif ($isHov -or $i -eq $dropRow) { [ClUI]::Fill($g, $r, 8, $pal.hover) }
    if ($i -eq $dropRow) { [ClUI]::Line($g, $r, 8, $accent, 1.5) }
    if ($isSel -and $list.Focused -and -not $lifted) { [ClUI]::Line($g, (RF ($r.X + 0.5) ($r.Y + 0.5) ($r.Width - 1) ($r.Height - 1)), 8, [ClUI]::Alpha($accent, 150), 1) }
    if ($isSel -or $lifted) { [ClUI]::Fill($g, (RF ($r.X + 3) ($cy - 9) 3 18), 1.5, $it.Col) }   # projenin (Terminal sekmesinin) rengi
    $ic = $icons[$it.Icon]; if ($ic) { $g.DrawImage($ic, $lay.Icon) }
    foreach ($k in 'Test', 'Dir', 'Run') { Draw-RowBtn $g $lay[$k] $k ($isHov -and $hover.part -eq $k) $it.Exists }
    if ($showAcc) { [ClUI]::Fill($g, $lay.Acc, $lay.Acc.Height / 2, $tabCols[$it.Acc % $tabCols.Count]); [ClUI]::Text($g, "C$($it.Acc + 1)", $fSub, $lay.Acc, $white, $tfC) }   # C1 turuncu, C2 mor: ▶ hangi hesapla açılır
    Draw-PrioBtn $g $lay.Prio $it.Prio ($isHov -and $hover.part -eq 'Prio')
    if ($isHov -and $hover.part -eq 'More') { [ClUI]::Fill($g, $lay.More, 7, $pal.line) }
    [ClUI]::Text($g, $glyph.more, $fIco, (RF $lay.More.X ($lay.More.Y + 1) $lay.More.Width $lay.More.Height), $pal.fg, $tfC)
    # sağdaki bilgiler, sağdan sola: son kullanım, git dalı, (aramada) sekme
    $x = $lay.MetaR; $tx = $lay.TextX
    if ($it.Last -gt [DateTime]::MinValue) { $s = Format-Ago $it.Last; $mw = [ClUI]::Width($s, $fSub); [ClUI]::Text($g, $s, $fSub, (RF ($x - $mw) $top ($mw + 2) $rowH), $pal.muted, $tfL); $x -= $mw + 14 }
    if ($query -and $x - $tx -gt 240) {
        $tn = Get-TabName $it.Tab; $nw = [Math]::Min([ClUI]::Width($tn, $fSub), 110); $cr = RF ($x - $nw - 24) ($cy - 11) ($nw + 24) 22
        [ClUI]::Fill($g, $cr, 11, [ClUI]::Alpha((Get-TabCol $it.Tab), 40))
        $b = New-Object Drawing.SolidBrush (Get-TabCol $it.Tab); $g.FillEllipse($b, $cr.X + 9, $cy - 3, 6, 6); $b.Dispose()
        [ClUI]::Text($g, $tn, $fSub, (RF ($cr.X + 19) $cr.Y ($nw + 2) 22), $pal.fg, $tfL); $x -= $cr.Width + 10
    }
    # ad, sabitleme işareti, yol
    $avail = $x - $tx - 6; $editing = $edit.Visible -and $edit.Parent -eq $list -and $editCtx.obj -eq $it
    $nc = $(if ($it.Exists) { $pal.fg } else { $pal.muted }); $nw = [Math]::Min([ClUI]::Width($it.Name, $fName), $avail - $(if ($it.Pin) { 18 } else { 0 }))
    $sub = $(if ($it.Exists) { $it.Dir -replace [regex]::Escape($HOME), '~' } else { $L.missing }); $sc = $(if ($it.Exists) { $pal.muted } else { [Drawing.Color]::FromArgb(230, 100, 90) })
    $ny = $(if ($compact) { $cy - 10 } else { $cy - 19 })
    if (-not $editing) { [ClUI]::Text($g, $it.Name, $fName, (RF $tx $ny ($nw + 2) 20), $nc, $tfL) }
    $px = $tx + $nw + 6
    if ($it.Pin) { [ClUI]::Text($g, $glyph.pin, $fIcoS, (RF $px ($ny + 1) 14 20), $accent, 0); $px += 18 }
    if ($compact) { if ($avail - ($px - $tx) -gt 40) { [ClUI]::Text($g, $sub, $fSub, (RF ($px + 4) $ny ($avail - ($px - $tx) - 4) 20), $sc, $tfP) } }
    else { $sx = $tx; $g.SetClip((RF $tx $top $avail $rowH))   # alt satır sağdaki rozet/zamanın üstüne taşmasın
        if ($showBranch -and $it.Branch) {   # git dalı (+ kaydedilmemiş değişiklik noktası), yolun önünde
            $bw = [Math]::Min([ClUI]::Width($it.Branch, $fSub), 140)
            [ClUI]::Text($g, $glyph.branch, $fIcoS, (RF $sx ($cy + 2) 12 18), $pal.muted, 0); [ClUI]::Text($g, $it.Branch, $fSub, (RF ($sx + 15) ($cy + 1) ($bw + 2) 18), $pal.fg, $tfL); $sx += 15 + $bw + 4
            if ($gitDirty[$it.Dir] -eq $true) { $b = New-Object Drawing.SolidBrush $accent; $g.FillEllipse($b, $sx + 1, $cy + 8, 6, 6); $b.Dispose(); $sx += 10 }
            [ClUI]::Text($g, '·', $fSub, (RF ($sx + 2) ($cy + 1) 10 18), $pal.muted, 0); $sx += 14 }
        [ClUI]::Text($g, $sub, $fSub, (RF $sx ($cy + 1) ($avail - ($sx - $tx)) 18), $sc, $tfP); $g.ResetClip() }
}
# satırdaki düğme: Claude ▶ vurgu renginde, Test ve Klasör sade
function Draw-RowBtn($g, $r, [string]$k, [bool]$hot, [bool]$ok) {
    if ($k -eq 'Run') { $bg = $(if ($hot) { [ClUI]::Mix($accent, $white, 0.14) } else { $accent }); $fc = $white; $txt = 'Claude'; $gl = $glyph.play }
    else { $bg = $(if ($hot) { $pal.hover } else { $pal.field }); $fc = $pal.fg; $txt = $(if ($k -eq 'Dir') { $L.folder } else { $L.test }); $gl = $(if ($k -eq 'Dir') { $glyph.folder } else { $glyph.web }) }
    if (-not $ok) { $bg = [ClUI]::Mix($bg, $pal.bg, 0.6); $fc = $pal.muted }
    [ClUI]::Fill($g, $r, 7, $bg); if ($k -ne 'Run') { [ClUI]::Line($g, $r, 7, $pal.line, 1) }
    $w = 16 + [ClUI]::Width($txt, $fBtn); $x = $r.X + ($r.Width - $w) / 2
    [ClUI]::Text($g, $gl, $fIcoS, (RF $x ($r.Y + 1) 14 $r.Height), $fc, 0); [ClUI]::Text($g, $txt, $fBtn, (RF ($x + 16) $r.Y ($w - 14) $r.Height), $fc, $tfL)
}
# öncelik düğmesi: renkli nokta + ad (yüksek kırmızı, orta sarı, düşük gri)
$prioCol = @{ f = [Drawing.Color]::FromArgb(170, 90, 230); h = [Drawing.Color]::FromArgb(232, 92, 80); m = [Drawing.Color]::FromArgb(232, 172, 60); l = $pal.muted; x = $pal.line }
function Draw-PrioBtn($g, $r, [string]$v, [bool]$hot) {
    $txt = ($L.prioNames -split '\|')[[array]::IndexOf($prioKeys, $v)]
    [ClUI]::Fill($g, $r, 7, $(if ($hot) { $pal.hover } else { $pal.field })); [ClUI]::Line($g, $r, 7, $pal.line, 1)
    $w = 14 + [ClUI]::Width($txt, $fBtn); $x = $r.X + ($r.Width - $w) / 2; $cy = $r.Y + $r.Height / 2
    $b = New-Object Drawing.SolidBrush $prioCol[$v]; $g.FillEllipse($b, $x, $cy - 4, 8, 8); $b.Dispose()
    [ClUI]::Text($g, $txt, $fBtn, (RF ($x + 14) $r.Y ($w - 12) $r.Height), $pal.fg, $tfL)
}
function Draw-Empty($g) {
    $w = $list.Width; $cy = [int]($list.Height / 2) - $(if ($query) { 40 } else { 90 })
    if ($query) {
        [ClUI]::Text($g, $glyph.search, $fIcoB, (RF 0 ($cy - 40) $w 30), $pal.muted, $tfC)
        [ClUI]::Text($g, $L.noRes, $fName, (RF 0 $cy $w 26), $pal.fg, $tfC); [ClUI]::Text($g, $L.noResDesc, $fSub, (RF 0 ($cy + 26) $w 22), $pal.muted, $tfC); return
    }
    $g.DrawImage($app, (RF ($w / 2 - 24) ($cy - 60) 48 48))
    [ClUI]::Text($g, $L.emptyTitle, $fTitle, (RF 0 ($cy + 2) $w 32), $pal.fg, $tfC)
    $y = $cy + 38; foreach ($line in $L.emptyDesc -split "`n") { [ClUI]::Text($g, $line, $fSide, (RF 0 $y $w 20), $pal.muted, $tfC); $y += 20 }
}
$list.Add_Paint({ param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'
    if (-not $rows.Count) { Draw-Empty $g; return }
    $first = [Math]::Max(0, [int][Math]::Floor($scroll / $rowH)); $last = [Math]::Min($rows.Count - 1, [int][Math]::Floor(($scroll + $list.Height) / $rowH))
    for ($i = $first; $i -le $last; $i++) { if (-not ($drag.on -and $i -eq $drag.i)) { Draw-Row $g $rows[$i] ($i * $rowH - $scroll) $i $false } }
    if ($drag.on) {
        if ($drag.ins -ge 0) { $y = $drag.ins * $rowH - $scroll; [ClUI]::Fill($g, (RF 10 ($y - 1) ($list.Width - 28) 2), 1, $accent); $b = New-Object Drawing.SolidBrush $accent; $g.FillEllipse($b, 4, $y - 4, 8, 8); $b.Dispose() }
        Draw-Row $g $rows[$drag.i] ($drag.y - $drag.off) $drag.i $true
    }
    Draw-EditBox $g $list
    $H = $list.Height; $c = Get-ListHeight   # ince kaydırma çubuğu (sürüklenebilir)
    if ($c -gt $H) { $th = [Math]::Max(28, $H * $H / $c); $ty = ($H - $th) * $scroll / ($c - $H); [ClUI]::Fill($g, (RF ($list.Width - 5) $ty 4 $th), 2, $pal.line) }
})
# boş sekme: ilk projeyi eklemeye yönlendiren düğmeler (Anchor None = ortada kalır)
$eAdd = New-Btn $L.addFirst ([int]($list.Width / 2 - 120)) ([int]($list.Height / 2 + 14)) 240 38 'None' 'primary'
$eNew = New-Btn $L.createNew ([int]($list.Width / 2 - 120)) ([int]($list.Height / 2 + 60)) 240 36 'None' 'ghost'
$eAdd.Add_Click({ $bAdd.PerformClick() }); $eNew.Add_Click({ $bNew.PerformClick() })
$list.Controls.AddRange(@($eAdd, $eNew))

function Get-Flags($it) { $v = Get-Pref "Mode:$($it.Name)"; if ($null -ne $v) { [string]$v } else { $openFlags } }   # projeye özel, yoksa genel ayar
$askClaude = { param($m) [Windows.Forms.MessageBox]::Show($f, $m, 'Claunchpad', 'YesNo', 'Warning') -eq 'Yes' }
function Open-Claude($it, $flags) {
    if (-not $it -or -not $it.Exists -or -not (Test-ClaudeReady $askClaude)) { return }
    if ($null -eq $flags) { $flags = Get-Flags $it }
    Start-Claude $it.Dir $it.Name $flags $it.Acc $it.Tab $it.Col
    $launched[$it.Lnk] = Get-Date; $it.Last = Get-Date; $list.Invalidate()
}
function Open-Many($items) {
    $items = @($items | Where-Object Exists); if (-not $items -or -not (Test-ClaudeReady $askClaude)) { return }
    if ($items.Count -gt 6 -and [Windows.Forms.MessageBox]::Show($f, ($L.openAllAsk -f $items.Count), $L.openAll, 'YesNo') -ne 'Yes') { return }
    Start-Claudes @($items | ForEach-Object { [pscustomobject]@{ Dir = $_.Dir; Name = $_.Name; Flags = (Get-Flags $_); Acc = $_.Acc; Tab = $_.Tab; Col = $_.Col } })
    foreach ($it in $items) { $launched[$it.Lnk] = Get-Date; $it.Last = Get-Date }; $list.Invalidate()
}
function Open-Test($it) {
    $f.UseWaitCursor = $true; $t = Get-TestTarget $it.Dir; if ($t -and $t -notlike 'http*') { $t = Start-StaticServer $t }; $f.UseWaitCursor = $false
    if ($t) { Start-Process $t } else { [void][Windows.Forms.MessageBox]::Show($f, $L.noTest, $L.test, 'OK', 'Information') }
}
function Show-RowMenu { $lay = Get-RowLayout ($sel * $rowH - $scroll); $menu.Show($list, (New-Object Drawing.Point ([int]$lay.More.Right), ([int]$lay.More.Bottom))) }
function Start-RowEdit { $it = Sel; if (-not $it) { return }; Select-Row $sel; $lay = Get-RowLayout ($sel * $rowH - $scroll)
    $w = [Math]::Max(160, [Math]::Min(360, $lay.MetaR - $lay.TextX - 120)); Start-Edit $list (RF $lay.TextX ($(if ($compact) { $lay.Cy - 10 } else { $lay.Cy - 19 })) $w 20) $it.Name $fName 'proj' $it }
function Pick-Logo($it) {
    $d = New-Object Windows.Forms.OpenFileDialog -Property @{ Filter = "$($L.image)|*.png;*.jpg;*.jpeg;*.bmp;*.gif"; InitialDirectory = $it.Dir }
    if ($d.ShowDialog($f) -eq 'OK') { Try-Do { Set-Logo $it $d.FileName } }
}

# sıra: sekmenin projeleri yeni sırayla + diğer sekmeler olduğu gibi; sabitlenenler kendi grubunda kalır
function Save-Order($names) {
    $all = @($names) + @($allRows | Where-Object { $_.Name -notin $names } | ForEach-Object Name)
    Set-Pref Order ($all -join "`n"); foreach ($it in $allRows) { $it.Ord = [array]::IndexOf($all, $it.Name) }
}
function Get-PinCount { @($rows | Where-Object Pin).Count }
function Move-Row([int]$from, [int]$ins) {   # $ins: araya girilecek konum (0..n)
    $it = $rows[$from]; $p = Get-PinCount
    $ins = $(if ($it.Pin) { [Math]::Min($ins, $p) } else { [Math]::Max($ins, $p) })
    if ($ins -eq $from -or $ins -eq $from + 1) { return }
    $l2 = [Collections.ArrayList]@($rows); $l2.RemoveAt($from); if ($ins -gt $from) { $ins-- }; $l2.Insert($ins, $it)
    Save-Order @($l2 | ForEach-Object Name); if ($sortMode -ne 'manual') { $script:sortMode = 'manual'; Set-Pref Sort 'manual'; Update-SortBtn }; Resort; Apply-Filter $it.Lnk
}
function Set-Pin($it, [bool]$on) {
    $p = @(([string](Get-Pref Pins)) -split "`n" | Where-Object { $_ -and $_ -ne $it.Name }); if ($on) { $p += $it.Name }
    Set-Pref Pins ($p -join "`n"); $it.Pin = $on; Resort; Apply-Filter $it.Lnk
}
function Set-Sort([string]$m) { $script:sortMode = $m; Set-Pref Sort $m; Update-SortBtn; Resort; Apply-Filter }

function Update-Drag {   # imleç kenar çubuğunda bir sekmenin üstündeyse orası hedef, değilse listede araya giriş yeri
    $sp = $side.PointToClient($list.PointToScreen((New-Object Drawing.Point $drag.x, $drag.y)))
    $h = $(if ($side.ClientRectangle.Contains($sp)) { Hit-Side $sp } else { -2 })
    $script:dropTab = $(if ($h -ge 0 -and $h -ne $drag.tab) { $h } else { -1 })
    $drag.ins = $(if ($dropTab -lt 0 -and -not $query -and $list.ClientRectangle.Contains($drag.x, $drag.y)) {
        $n = [int][Math]::Floor(($drag.y + $scroll) / $rowH + 0.5); $p = Get-PinCount
        $n = [Math]::Max(0, [Math]::Min($rows.Count, $n)); if ($rows[$drag.i].Pin) { [Math]::Min($n, $p) } else { [Math]::Max($n, $p) } } else { -1 })
    if ($drag.y -lt 16) { Set-Scroll ($scroll - 12) } elseif ($drag.y -gt $list.Height - 16) { Set-Scroll ($scroll + 12) }
    $list.Invalidate(); $side.Invalidate()
}
$list.Add_MouseDown({ param($s, $e)
    if ($e.Button -eq 'Left' -and $e.X -ge $list.Width - 10 -and (Get-ListHeight) -gt $list.Height) { $script:sbDrag = @{ y = $e.Y; s = $scroll }; return }
    $h = Hit-List $e.Location; if ($h) { Select-Row $h.i }
    $script:press = $(if ($h -and $e.Button -eq 'Left') { @{ i = $h.i; pt = $e.Location; part = $h.part } }) })
$list.Add_MouseMove({ param($s, $e)
    if ($sbDrag) { $H = $list.Height; $c = Get-ListHeight; $th = [Math]::Max(28, $H * $H / $c); Set-Scroll ($sbDrag.s + ($e.Y - $sbDrag.y) * ($c - $H) / ($H - $th)); return }
    $d = [Windows.Forms.SystemInformation]::DragSize
    if ($press -and -not $drag.on -and $press.part -in 'Row', 'Icon' -and ([Math]::Abs($e.X - $press.pt.X) -gt $d.Width -or [Math]::Abs($e.Y - $press.pt.Y) -gt $d.Height)) {
        $drag.on = $true; $drag.i = $press.i; $drag.tab = $rows[$press.i].Tab; $drag.off = $press.pt.Y - ($press.i * $rowH - $scroll); $list.Cursor = [Windows.Forms.Cursors]::SizeAll }
    if ($drag.on) { $drag.x = $e.X; $drag.y = $e.Y; Update-Drag; return }
    $h = Hit-List $e.Location; $hi = $(if ($h) { $h.i } else { -1 }); $hp = $(if ($h) { $h.part } else { '' })
    if ($hi -ne $hover.i -or $hp -ne $hover.part) {
        $hover.i = $hi; $hover.part = $hp
        $tip.SetToolTip($list, $(switch ($hp) { 'Run' { "$($L.mOpen)  (Enter)" } 'Dir' { $L.mExp } 'Test' { $L.test } 'Prio' { $L.prio } 'More' { $L.more } 'Icon' { $L.logoTip } default { '' } }))
        $list.Cursor = $(if ($hp -in 'Run', 'Dir', 'Test', 'Prio', 'More', 'Icon') { $hand } else { $arrow }); $list.Invalidate()
    } })
$list.Add_MouseLeave({ if ($hover.i -ge 0) { $hover.i = -1; $hover.part = ''; $list.Invalidate() } })
$list.Add_MouseUp({ param($s, $e)
    $script:sbDrag = $null; $p = $press; $script:press = $null
    if ($drag.on) {
        $drag.on = $false; $t = $dropTab; $script:dropTab = -1; $it = $rows[$drag.i]; $list.Cursor = $arrow
        if ($t -ge 0) { Try-Do { Move-ToTab $it $t } } elseif ($drag.ins -ge 0) { Move-Row $drag.i $drag.ins } else { $list.Invalidate() }
        $side.Invalidate(); return
    }
    $h = Hit-List $e.Location
    if ($e.Button -eq 'Right') { if ($h) { $menu.Show($list, $e.Location) }; return }
    if (-not $p -or -not $h -or $h.i -ne $p.i -or $h.part -ne $p.part) { return }
    $it = $rows[$h.i]
    switch ($h.part) { 'Run' { Open-Claude $it $null } 'Dir' { if ($it.Exists) { Start-Process explorer.exe $it.Dir } } 'Test' { if ($it.Exists) { Open-Test $it } } 'Prio' { Show-PrioMenu $it $e.Location } 'More' { Show-RowMenu } 'Icon' { if ($it.Exists) { Pick-Logo $it } } } })
$list.Add_DoubleClick({ $h = Hit-List $list.PointToClient([Windows.Forms.Cursor]::Position); if ($h -and $h.part -eq 'Row') { Open-Claude $rows[$h.i] $null } })
$list.Add_MouseWheel({ param($s, $e) Set-Scroll ($scroll - [Math]::Sign($e.Delta) * $rowH) })
$list.Add_Resize({ Set-Scroll $scroll })

# ---------- arama ----------
[ClUI]::Cue($search, $L.search)
$search.Add_TextChanged({ $script:scroll = 0; Apply-Filter })

# ---------- klavye ----------
$f.Add_KeyDown({ param($s, $e)
    if ($pIntro.Visible) { return }
    $k = $e.KeyCode; $it = Sel; $done = $true; $ac = $f.ActiveControl
    if ($e.Control -and $k -in 'K', 'F') { Hide-Settings; [void]$search.Focus(); $search.SelectAll() }
    elseif ($e.Control -and $k -eq 'Oemcomma') { Show-Settings }
    elseif ($ac -is [Windows.Forms.TextBox] -and $ac -ne $search) { $done = $false }   # satır içi düzenleme, ayarlar
    elseif ($pSet.Visible) { if ($k -eq 'Escape') { Hide-Settings } else { $done = $false } }
    elseif ($drag.on) { if ($k -eq 'Escape') { $drag.on = $false; $script:dropTab = -1; $list.Cursor = $arrow; $list.Invalidate(); $side.Invalidate() } }
    elseif ($e.Control -and $k -eq 'Tab') { Step-Tab $(if ($e.Shift) { -1 } else { 1 }) }
    elseif ($e.Control -and $k -ge 'D1' -and $k -le 'D9') { $t = [int]$k - [int][Windows.Forms.Keys]::D1; if ($t -lt $tabOrder.Count) { Switch-Tab $tabOrder[$t] } }
    elseif ($e.Control -and $k -eq 'T') { New-Tab }
    elseif ($e.Control -and $k -eq 'N') { $bNew.PerformClick() }
    elseif ($e.Control -and $k -eq 'O') { $bAdd.PerformClick() }
    elseif ($e.Control -and $e.Shift -and $k -eq 'Enter') { Open-Many $rows }
    elseif ($e.Control -and $k -eq 'P' -and $it) { Set-Pin $it (-not $it.Pin) }
    elseif ($ac -eq $search) {
        if ($k -eq 'Escape') { if ($search.Text) { $search.Text = '' } else { [void]$list.Focus() } }
        elseif ($k -in 'Up', 'Down') { Select-Row ($sel + $(if ($k -eq 'Up') { -1 } else { 1 })) }
        elseif ($k -eq 'Enter') { Open-Claude $it $(if ($e.Shift) { '--continue' } else { $null }) }
        else { $done = $false } }
    elseif ($ac -eq $side) {
        if ($k -in 'Up', 'Down') { Step-Tab $(if ($k -eq 'Up') { -1 } else { 1 }) } elseif ($k -in 'Enter', 'Right') { [void]$list.Focus() }
        elseif ($k -eq 'F2') { Start-TabEdit $curTab } else { $done = $false } }
    elseif ($ac -ne $list) { $done = $false }
    elseif ($e.Alt -and $k -in 'Up', 'Down' -and $it -and -not $query) { Move-Row $sel $(if ($k -eq 'Up') { $sel - 1 } else { $sel + 2 }) }
    elseif ($k -in 'Up', 'Down', 'Home', 'End', 'PageUp', 'PageDown') {
        Select-Row $(switch ($k) { 'Up' { $sel - 1 } 'Down' { $sel + 1 } 'Home' { 0 } 'End' { $rows.Count - 1 } 'PageUp' { $sel - 5 } 'PageDown' { $sel + 5 } }) }
    elseif ($k -eq 'Left') { [void]$side.Focus() }
    elseif ($k -eq 'Enter' -and $it) { Open-Claude $it $(if ($e.Shift) { '--continue' } else { $null }) }
    elseif ($k -eq 'F2' -and $it) { Start-RowEdit }
    elseif ($k -eq 'Delete' -and $it) { $mDel.PerformClick() }
    elseif (($k -eq 'Apps' -or ($k -eq 'F10' -and $e.Shift)) -and $it) { Show-RowMenu }
    elseif ($k -eq 'Escape' -and $query) { $search.Text = '' }
    else { $done = $false }
    if ($done) { $e.Handled = $true; $e.SuppressKeyPress = $true } })
# listede yazmaya başlamak aramaya geçer
$f.Add_KeyPress({ param($s, $e)
    if ($f.ActiveControl -in $list, $side -and -not [char]::IsControl($e.KeyChar) -and $e.KeyChar -ne ' ') {
        [void]$search.Focus(); $search.Text += $e.KeyChar; $search.SelectionStart = $search.Text.Length; $e.Handled = $true } })

$f.Controls.AddRange(@($list, $bAll, $bSort, $bAdd, $bNew, $bView, $bIdeas, $bPatrol, $side))

# ---------- ayarlar ----------
$pSet = New-Object Windows.Forms.Panel -Property @{ Left = $sideW; Top = 0; Width = $W - $sideW; Height = $H; Anchor = 'Top,Bottom,Left,Right'; AutoScroll = $true; BackColor = $pal.bg; Visible = $false }
Set-DoubleBuffer $pSet; if ($pal.dark) { [ClUI]::DarkScroll($pSet) }
function Show-Settings { End-Edit $true; $pSet.Visible = $true; $pSet.BringToFront(); $side.Invalidate(); [void]$pSet.Focus() }
function Hide-Settings { if ($pSet.Visible) { $pSet.Visible = $false; $side.Invalidate(); [void]$list.Focus() } }
function Restart-Panel([string]$a) {
    # eski pencere, yenisi açılıp öne gelene kadar açık kalır (yoksa yeni pencere arkada açılıp "kapandı" gibi görünüyordu)
    Save-Bounds; Stop-Instance; [void][ClUI]::AllowSetForegroundWindow(-1); $f.UseWaitCursor = $true; $script:restartAt = Get-Date
    Start-Process (Get-Launcher) -ArgumentList $a
}
$sx = 36; $cx = [int](250 * $scale); $cw = 380; $sy = 24
$pSet.Controls.Add((New-Text $L.settings $sx $sy $fTitle)); $sy += 64
function Add-Section([string]$t) {
    if ($script:sy -gt 100) { $pSet.Controls.Add((New-Object Windows.Forms.Label -Property @{ Left = $sx; Top = $script:sy - 18; Width = $cx + $cw - $sx; Height = 1; BackColor = $pal.line })) }
    $pSet.Controls.Add((New-Text $t $sx $script:sy $fCap $pal.muted)); $script:sy += 30
}
function Add-Row([string]$label, [scriptblock]$make, [int]$h = 46) {
    $n = $pSet.Controls.Count; $pSet.Controls.Add((New-Text $label $sx ($script:sy + 7))); & $make $script:sy; $script:sy += $h
    # ekran okuyucu yalnız "Açık" değil "Tepsi: Açık" desin
    for ($n++; $n -lt $pSet.Controls.Count; $n++) { $c = $pSet.Controls[$n]; if ($c -is [ClButton]) { $c.AccessibleName = "${label}: $(if ($c.AccessibleName) { $c.AccessibleName } else { $c.Text })" } }
}
$restart = { Restart-Panel '-Settings' }

Add-Section $L.secLook
Add-Row $L.theme { param($y) New-Choice $pSet $cx $y $cw @(@('dark', $L.thDark), @('graphite', $L.thGraphite), @('light', $L.thLight)) $themeName { param($v) if ($v -ne $themeName) { Set-Pref Theme $v; & $restart } } }
Add-Row $L.accentLbl { param($y) $x = $cx
    foreach ($c in $accents) {
        $b = New-Btn '' $x $y 30 30 'Top,Left' 'default'; $b.Radius = 15; $b.Bg = $c; $b.BgHover = [ClUI]::Mix($c, $white, 0.15); $b.Tag = $c
        $b.Line = $(if ($c.ToArgb() -eq $accent.ToArgb()) { $pal.fg } else { $none }); $b.LineWidth = 2; $b.AccessibleName = ConvertTo-Hex $c
        $b.Add_Click({ param($s) if ($s.Tag.ToArgb() -ne $accent.ToArgb()) { Set-Pref Accent (ConvertTo-Hex $s.Tag); & $restart } }); $pSet.Controls.Add($b); $x += 40
    } }
Add-Row $L.density { param($y) New-Choice $pSet $cx $y $cw @(@('comfy', $L.dComfy), @('compact', $L.dCompact)) $(if ($compact) { 'compact' } else { 'comfy' }) { param($v) if (($v -eq 'compact') -ne $compact) { Set-Pref Density $v; & $restart } } }
Add-Row $L.showAcc { param($y) New-Choice $pSet $cx $y $cw @(@('1', $L.on), @('0', $L.off)) $(if ($showAcc) { '1' } else { '0' }) { param($v) Set-Pref ShowAcc $v; $script:showAcc = $v -eq '1'; $list.Invalidate() } }
Add-Row $L.showBranch { param($y) New-Choice $pSet $cx $y $cw @(@('1', $L.on), @('0', $L.off)) $(if ($showBranch) { '1' } else { '0' }) { param($v) Set-Pref ShowBranch $v; $script:showBranch = $v -eq '1'; $list.Invalidate() } }
Add-Row $L.fontSize { param($y) New-Choice $pSet $cx $y $cw @(@('s', $L.fsS), @('m', $L.fsM), @('l', $L.fsL)) $(if ($fsKey -in 's', 'l') { $fsKey } else { 'm' }) { param($v) if ($v -ne $(if ($fsKey -in 's', 'l') { $fsKey } else { 'm' })) { Set-Pref FontSize $v; & $restart } } }
$sy += 22
Add-Section $L.secBeh
Add-Row $L.openMode { param($y) New-Choice $pSet $cx $y $cw @(@('', $L.newConv), @('--continue', $L.contConv)) $openFlags { param($v) Set-Pref OpenMode $v; $script:openFlags = $v } }
Add-Row $L.sortLbl { param($y) $n = $L.sortNames -split '\|'; New-Choice $pSet $cx $y $cw @(@('manual', $n[0]), @('recent', $n[1]), @('name', $n[2])) $sortMode { param($v) Set-Sort $v } }
$onOff = @(@('1', $L.on), @('0', $L.off))
Add-Row $L.hotkey { param($y) New-Choice $pSet $cx $y $cw $onOff $(if ($hotkeyOn) { '1' } else { '0' }) { param($v) Set-Pref Hotkey $v; $script:hotkeyOn = $v -eq '1'; Update-Hotkey } }
Add-Row $L.trayLbl { param($y) New-Choice $pSet $cx $y $cw $onOff $(if ($trayOn) { '1' } else { '0' }) { param($v) Set-Pref Tray $v; $script:trayOn = $v -eq '1'; $trayIcon.Visible = $trayOn } }
$startLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Claunchpad.lnk'
Add-Row $L.startup { param($y) New-Choice $pSet $cx $y $cw $onOff $(if (Test-Path -LiteralPath $startLnk) { '1' } else { '0' }) { param($v)
    if ($v -eq '1') { Set-PanelLnk $startLnk '-Tray' }
    else { Remove-Item -LiteralPath $startLnk -ErrorAction SilentlyContinue } } }
$sy += 22
Add-Section $L.secPat
Add-Row $L.pParLbl { param($y) New-Choice $pSet $cx $y $cw @(1..5 | ForEach-Object { , @("$_", "$_") }) (Get-PatrolMax) { param($v) Set-Pref PatrolParallel $v } }
Add-Row $L.pUntilLbl { param($y) $u = Get-PatrolUntil (Get-Pref PatrolUntil); $u = $(if ($u) { $u.ToString('HH:mm') } else { '' })
    $o = @('05:00', '07:30', '09:00') + $u | Where-Object { $_ } | Sort-Object -Unique   # elle verilmiş başka saat de seçenek olarak görünür
    New-Choice $pSet $cx $y $cw (@(, @('', $L.off)) + @($o | ForEach-Object { , @($_, $_) })) $u { param($v) Set-Pref PatrolUntil $v } } 40
$pSet.Controls.Add((New-Text $L.pParNote $cx $sy $fSub $pal.muted)); $sy += [int](40 * $scale)
$sy += 22
Add-Section $L.secGen
Add-Row $L.language { param($y) New-Choice $pSet $cx $y $cw @(@('tr', 'Türkçe'), @('en', 'English')) $lang { param($v) if ($v -ne $lang) { Set-Pref Lang $v; & $restart } } }   # dil: yeniden başlat, tek tek güncellemekten basit
Add-Row $L.root { param($y) $script:pathBox = New-Input $pSet $cx $y ($cw - 104) 32; $pathBox.Text = $projRoot; $pathBox.ReadOnly = $true
    $b = New-Btn $L.change ($cx + $cw - 96) $y 96 32; $pSet.Controls.Add($b)
    $b.Add_Click({ $p = Pick-Folder $L.root $projRoot; if ($p) { Set-Pref ProjRoot $p; $script:projRoot = $p; $pathBox.Text = $p } }) } 30
$pSet.Controls.Add((New-Text $L.projDesc $cx $sy $fSub $pal.muted)); $sy += 34
Add-Row $L.showIntro { param($y) $b = New-Btn $L.show $cx $y 120 32; $b.Add_Click({ Show-Screen $pIntro }); $pSet.Controls.Add($b) }
$sy += 22
Add-Section $L.secKeys
foreach ($ln in $L.keys -split "`n") { $kv = $ln -split '\|'
    $pSet.Controls.Add((New-Text $kv[0] $sx $sy $fBtn $pal.fg)); $pSet.Controls.Add((New-Text $kv[1] $cx $sy $fSide $pal.muted)); $sy += 28 }
$sy += 24
$link = New-Object Windows.Forms.LinkLabel -Property @{ Text = 'Claunchpad V2  ·  github.com/efesengul/claunchpad'; Left = $sx; Top = $sy; AutoSize = $true; BackColor = 'Transparent'
    LinkColor = $pal.muted; ActiveLinkColor = $accent; LinkBehavior = 'HoverUnderline'; Font = $fSub }
$link.Add_LinkClicked({ Start-Process 'https://github.com/efesengul/claunchpad' })
$pSet.Controls.Add($link); $pSet.Controls.Add((New-Object Windows.Forms.Label -Property @{ Left = $sx; Top = $sy + 30; Width = 10; Height = 24 }))   # alt boşluk
$f.Controls.Add($pSet)

# ---------- karşılama ekranı (ilk açılış) ----------
$pIntro = New-Object Windows.Forms.Panel -Property @{ Size = $f.ClientSize; Anchor = 'Top,Bottom,Left,Right'; BackColor = $pal.bg; Visible = $false }
Set-DoubleBuffer $pIntro
$bStart = New-Btn $L.start 0 0 220 44 'None' 'primary'; $bStart.Font = New-Font 10.5 'Segoe UI Semibold'
$bStart.Add_Click({ Set-Pref IntroSeen 1; $pIntro.Visible = $false; [void]$list.Focus() })
$pIntro.Controls.Add($bStart)
function Get-IntroTop { [int]($pIntro.Height / 2) - 200 }
function Set-IntroBtn { $bStart.Left = [int](($pIntro.Width - $bStart.Width) / 2); $bStart.Top = (Get-IntroTop) + 336 }
$pIntro.Add_Resize({ Set-IntroBtn })
$pIntro.Add_Paint({ param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'; $w = $pIntro.Width; $y = Get-IntroTop
    $g.DrawImage($app, (RF ($w / 2 - 36) $y 72 72))
    [ClUI]::Text($g, 'Claunchpad', $fBig, (RF 0 ($y + 88) $w 46), $pal.fg, $tfC)
    $yy = $y + 140; foreach ($line in $L.introDesc -split "`n") { [ClUI]::Text($g, $line, $fSide, (RF 0 $yy $w 22), $pal.muted, $tfC); $yy += 22 }
    $feats = @(@($glyph.play, $L.introF1), @($glyph.hist, $L.introF2), @($glyph.key, $L.introF3))
    $bw = ($feats | ForEach-Object { [ClUI]::Width($_[1], $fSide) } | Measure-Object -Maximum).Maximum + 44; $bx = ($w - $bw) / 2; $yy = $y + 214
    foreach ($ft in $feats) {
        [ClUI]::Fill($g, (RF $bx ($yy + 2) 28 28), 7, [ClUI]::Alpha($accent, 40)); [ClUI]::Text($g, $ft[0], $fIcoS, (RF $bx ($yy + 3) 28 28), $accent, $tfC)
        [ClUI]::Text($g, $ft[1], $fSide, (RF ($bx + 42) $yy ($bw - 42) 32), $pal.fg, $tfL); $yy += 36 }
})
$f.Controls.Add($pIntro)
function Show-Screen($p) { $p.Visible = $true; $p.BringToFront(); Set-IntroBtn }

# ---------- veri ----------
$gitExe = (Get-Command git.exe -ErrorAction SilentlyContinue).Source
$gitDirty = [hashtable]::Synchronized(@{}); $gitSeen = 0
# git status yavaş olabilir: arka planda, sonuç geldikçe liste yenilenir
function Start-GitScan {
    $dirs = @($allRows | Where-Object Branch | ForEach-Object Dir | Select-Object -Unique); if (-not $gitExe -or -not $dirs) { return }
    $ps = [PowerShell]::Create().AddScript({ param($exe, $dirs, $out)
        foreach ($d in $dirs) { $o = & $exe -C $d status --porcelain 2>$null; if ($LASTEXITCODE -eq 0) { $out[$d] = [bool]$o }; $out['#n'] = [int]$out['#n'] + 1 } })
    $null = $ps.AddArgument($gitExe).AddArgument($dirs).AddArgument($gitDirty).BeginInvoke()   # shortcut: runspace kapatılmıyor; 30 sn'de bir tarama, sızıntı önemsiz
}
# ikon: masaüstü ikonundaki proje rozeti (logo ya da baş harf), köşeleri yumuşatılmış
function Get-RowIcon([string]$ico) { $b = Get-IconBitmap $ico 256; $t = [ClUI]::Tile($b, (New-Object Drawing.Rectangle 112, 112, 140, 140), 64, 14); $b.Dispose(); $t }
function Resort {
    $keys = @(@{ Expression = { -not $_.Pin } }) + @(switch ($sortMode) { 'recent' { @{ Expression = 'Last'; Descending = $true }; @{ Expression = 'Name' } } 'name' { @{ Expression = 'Name' } } default { @{ Expression = 'Ord' }; @{ Expression = 'Name' } } })
    $script:allRows = @($allRows | Sort-Object -Property $keys)
}
function Apply-Filter($keep) {
    if (-not $keep) { $keep = (Sel).Lnk }
    $q = $search.Text.Trim(); $script:query = $q
    $script:rows = @(if ($q) { $allRows | Where-Object { $_.Name.IndexOf($q, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or $_.Dir.IndexOf($q, [StringComparison]::OrdinalIgnoreCase) -ge 0 } }
                     else { $allRows | Where-Object { $_.Tab -eq $curTab } })
    $script:sel = $(if (-not $rows.Count) { -1 } elseif ($q) { 0 } else { [Math]::Max(0, [array]::IndexOf(@($rows | ForEach-Object Lnk), $keep)) })
    $e = -not $rows.Count -and -not $q; $eAdd.Visible = $e; $eNew.Visible = $e; $bAll.Enabled = [bool]$rows.Count
    Set-Scroll $scroll; if ($sel -ge 0) { Select-Row $sel }; $side.Invalidate(); $f.Invalidate()
}
function Refresh-List($keep) {
    if (-not $keep) { $keep = (Sel).Lnk }
    $pins = @(([string](Get-Pref Pins)) -split "`n" | Where-Object { $_ }); $order = @(([string](Get-Pref Order)) -split "`n" | Where-Object { $_ })
    $items = @(Get-Items)
    foreach ($it in $items) {
        if (-not $it.Exists) { $found = Find-Moved $it.Dir; if ($found) { Update-Location $it.Dir $found; $it.Dir = $found; $it.Exists = $true } }   # otomatik onar
        $last = Get-LastUsed $it.Dir $it.Acc; if ($launched[$it.Lnk] -gt $last) { $last = $launched[$it.Lnk] }
        $o = [array]::IndexOf($order, $it.Name)
        $it | Add-Member -NotePropertyMembers @{ Pin = $it.Name -in $pins; Prio = (Get-Prio $it.Name); Ord = $(if ($o -ge 0) { $o } else { 99999 }); Last = $last; Branch = $(if ($it.Exists) { Get-GitBranch $it.Dir }) }
        if (-not $icons[$it.Icon]) { $icons[$it.Icon] = Get-RowIcon $it.Icon }
        if ($it.Tab -notin $tabOrder) { [void]$tabOrder.Add($it.Tab); if ($it.Tab -ge $tabCount) { $script:tabCount = $it.Tab + 1 } }   # silinmiş/bilinmeyen sekmedeki proje kaybolmasın
    }
    $script:allRows = $items; Resort
    $script:tabCounts = @{}; foreach ($it in $allRows) { $tabCounts[$it.Tab]++ }
    $script:lastRefresh = Get-Date
    Apply-Filter $keep; Start-GitScan
}
function Read-Text([string]$prompt, [string]$title, [string]$text) {
    $d = New-Dialog $title 420 150
    $d.Controls.Add((New-Text $prompt 18 16 $fSide))
    $tb = New-Input $d 18 46 384 36; $tb.Text = $text
    $ok = New-Btn $L.ok 212 100 92 34 'Top,Left' 'primary'; $ok.DialogResult = 'OK'
    $no = New-Btn $L.cancel 310 100 92 34; $no.DialogResult = 'Cancel'
    $d.Controls.AddRange(@($ok, $no)); $d.AcceptButton = $ok; $d.CancelButton = $no; $script:rtb = $tb; $d.Add_Shown({ [void]$rtb.Focus(); $rtb.SelectAll() })
    if ($d.ShowDialog($f) -eq 'OK') { $tb.Text }
    $d.Dispose()
}
function New-Dialog([string]$title, [int]$w, [int]$h) {
    $d = New-Object Windows.Forms.Form -Property @{ Text = $title; FormBorderStyle = 'FixedDialog'; MinimizeBox = $false; MaximizeBox = $false; StartPosition = 'CenterParent'
        ShowInTaskbar = $false; ClientSize = (New-Object Drawing.Size $w, $h); Font = $fSide; BackColor = $pal.bg; ForeColor = $pal.fg }
    $d.Add_HandleCreated({ param($s) Set-Title $s.Handle }); $d
}
function Pick-Folder($desc, $start) {
    $d = New-Object Windows.Forms.FolderBrowserDialog -Property @{ Description = $desc; SelectedPath = $start }
    if ($d.ShowDialog($f) -eq 'OK') { $d.SelectedPath }
}
function Try-Do([scriptblock]$sb) {
    $f.UseWaitCursor = $true
    try { & $sb } catch { [void][Windows.Forms.MessageBox]::Show($f, $_.Exception.Message, $L.oops, 'OK', 'Warning') } finally { $f.UseWaitCursor = $false }
    Refresh-List
}
# proje başına başlatma ayarları
$launchCtx = @{ mode = '*' }
function Show-Launch($it) {
    $ln = Get-Launch $it.Name; $m = Get-Pref "Mode:$($it.Name)"; $launchCtx.mode = $(if ($null -eq $m) { '*' } else { [string]$m })
    $d = New-Dialog ($L.launchTitle -f $it.Name) 480 462
    $d.Controls.Add((New-Text $L.lMode 20 18 $fSideB))
    New-Choice $d 20 44 440 @(@('*', $L.lDefault), @('', $L.lNew), @('--continue', $L.lCont), @('--resume', $L.lPick)) $launchCtx.mode { param($v) $launchCtx.mode = $v }
    $d.Controls.Add((New-Text $L.lArgs 20 96 $fSideB)); $ta = New-Input $d 20 122 440 34; $ta.Text = $ln.Args
    $d.Controls.Add((New-Text $L.lEnv 20 170 $fSideB)); $te = New-Input $d 20 196 440 84 -Multi; $te.Text = $ln.Env -replace '\r?\n', "`r`n"
    $d.Controls.Add((New-Text $L.lExtra 20 290 $fSideB)); $tx = New-Input $d 20 316 440 60 -Multi; $tx.Text = [string](Get-Pref "Extra:$($it.Name)") -replace '\r?\n', "`r`n"
    $d.Controls.Add((New-Text $L.lNote 20 384 $fSub $pal.muted))
    $ok = New-Btn $L.ok 272 412 92 34 'Top,Left' 'primary'; $ok.DialogResult = 'OK'; $no = New-Btn $L.cancel 368 412 92 34; $no.DialogResult = 'Cancel'
    $d.Controls.AddRange(@($ok, $no)); $d.CancelButton = $no
    if ($d.ShowDialog($f) -eq 'OK') {
        if ($launchCtx.mode -eq '*') { Remove-Pref "Mode:$($it.Name)" } else { Set-Pref "Mode:$($it.Name)" $launchCtx.mode }
        foreach ($kv in @(@('Args', $ta.Text.Trim()), @('Env', ($te.Text.Trim() -replace '\r\n', "`n")), @('Extra', ($tx.Text.Trim() -replace '\r\n', "`n")))) { if ($kv[1]) { Set-Pref "$($kv[0]):$($it.Name)" $kv[1] } else { Remove-Pref "$($kv[0]):$($it.Name)" } }
        Try-Do { Set-Shortcut $it.Dir $it.Name $it.Tab }   # masaüstü kısayolu da aynı ayarlarla açılsın
    }
    $d.Dispose()
}

# ---------- proje menüsü (sağ tık, ⋯, Menü tuşu) ----------
$menu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin = $false; Font = $fMenu }
function Add-Menu($text, [scriptblock]$sb, $keys) { $i = $menu.Items.Add($text); $i.Add_Click($sb); if ($keys) { $i.ShortcutKeyDisplayString = $keys }; $i }
$mOpen = Add-Menu $L.mOpen { Open-Claude (Sel) '' } 'Enter'
$mOpen.Font = New-Object Drawing.Font $fMenu, ([Drawing.FontStyle]::Bold)
$mCont = Add-Menu $L.mCont { Open-Claude (Sel) '--continue' } 'Shift+Enter'
$mPick = Add-Menu $L.mPick { Open-Claude (Sel) '--resume' }
$mTest = Add-Menu $L.test { Open-Test (Sel) }
[void]$menu.Items.Add('-')
$mPin  = Add-Menu $L.mPin { $it = Sel; Set-Pin $it (-not $it.Pin) } 'Ctrl+P'
$mRen  = Add-Menu $L.mRen { Start-RowEdit } 'F2'
$mLogo = Add-Menu $L.mLogo { Pick-Logo (Sel) }
$mLetter = Add-Menu $L.mLetter { $it = Sel
    Try-Do { Remove-Item -LiteralPath (Join-Path $iconDir "$($it.Name)-logo.png") -ErrorAction SilentlyContinue
        $null = New-Item -ItemType File -Force (Join-Path $iconDir "$($it.Name)-nologo"); Set-Shortcut $it.Dir $it.Name $it.Tab } }
$mCol  = $menu.Items.Add($L.mColor)
$mLaunch = Add-Menu $L.mLaunch { Show-Launch (Sel) }
[void]$menu.Items.Add('-')
$mExp  = Add-Menu $L.mExp { Start-Process explorer.exe (Sel).Dir }
$mView = Add-Menu $L.mView { Open-Viewer '' (Sel).Name }
# code.cmd bir toplu dosya: Windows Terminal varsayılansa boş terminal açar. Varsa Code.exe doğrudan
$codeCmd = (Get-Command code -ErrorAction SilentlyContinue).Source
$codeExe = $(if ($codeCmd) { $e = Join-Path (Split-Path (Split-Path $codeCmd)) 'Code.exe'; if (Test-Path -LiteralPath $e) { $e } else { $codeCmd } })
$mCode = if ($codeExe) { Add-Menu $L.mCode { Start-Process $codeExe -ArgumentList "`"$((Sel).Dir)`"" -WindowStyle Hidden } }
$mCopy = Add-Menu $L.mCopy { [Windows.Forms.Clipboard]::SetText((Sel).Dir) }
$mAlt  = $menu.Items.Add($L.mAlt)   # alt menü: diğer sekmeler, açılırken doldurulur
$mAcc  = $menu.Items.Add($L.tabAcc)
$mMove = Add-Menu $L.mMove { $it = Sel; $p = Pick-Folder ($L.moveTo -f $it.Name) $projRoot; if ($p) { Try-Do { Move-Project $it.Dir $p | Out-Null } } }
$mRel  = Add-Menu $L.mRel { $it = Sel; $p = Pick-Folder ($L.relTo -f $it.Name) $projRoot; if ($p) { Try-Do { Update-Location $it.Dir $p } } }
[void]$menu.Items.Add('-')
$mDel  = Add-Menu $L.mDel { $it = Sel
    if ([Windows.Forms.MessageBox]::Show($f, ($L.delAsk -f $it.Name), $L.del, 'YesNo') -eq 'Yes') { Try-Do { Remove-Item -LiteralPath $it.Lnk; Remove-ProjectIcons $it.Name } } } 'Del'
$menu.Add_Opening({ param($s, $e)
    $it = Sel; if (-not $it) { $e.Cancel = $true; return }
    foreach ($m in $mOpen, $mCont, $mPick, $mTest, $mExp, $mView, $mCode, $mCopy, $mMove, $mLogo, $mLetter, $mAlt, $mAcc, $mLaunch, $mRen) { if ($m) { $m.Enabled = $it.Exists } }
    $mPin.Text = $(if ($it.Pin) { $L.mUnpin } else { $L.mPin })
    $mAlt.DropDownItems.Clear()
    foreach ($a in $tabOrder) { if ($a -ne $it.Tab) {
        $m = $mAlt.DropDownItems.Add((Get-TabName $a), [ClUI]::Dot((Get-TabCol $a), 12)); $m.Tag = $a; $m.Add_Click({ param($s) $it = Sel; Try-Do { Move-ToTab $it $s.Tag } }) } }
    $ownAcc = Get-Pref "Acc:$($it.Name)"
    Add-AccItems $mAcc $(if ($null -ne $ownAcc) { [int]$ownAcc } else { -1 }) $true { param($a) $it = Sel; Try-Do { Set-ProjAcc $it $a } }
    $own = ConvertFrom-Hex (Get-Pref "Color:$($it.Name)")
    Add-ColorItems $mCol $own $true { param($c) $it = Sel; if ($c) { Set-Pref "Color:$($it.Name)" (ConvertTo-Hex $c) } else { Remove-Pref "Color:$($it.Name)" }; Refresh-List }
    $mRel.Font = New-Object Drawing.Font $menu.Font, ($(if ($it.Exists) { 'Regular' } else { 'Bold' }))
})

# sıralama menüsü
$prioMenu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin = $true; Font = $fMenu }
$prioIt = $null; $i = 0
foreach ($v in $prioKeys) { $m = $prioMenu.Items.Add(($L.prioNames -split '\|')[$i], [ClUI]::Dot($prioCol[$v], 12)); $m.Tag = $v; $i++
    $m.Add_Click({ param($s) if ($s.Tag -eq 'm') { Remove-Pref "Prio:$($prioIt.Name)" } else { Set-Pref "Prio:$($prioIt.Name)" $s.Tag }; $prioIt.Prio = $s.Tag; $list.Invalidate() }) }
function Show-PrioMenu($it, $pt) { $script:prioIt = $it; foreach ($m in $prioMenu.Items) { $m.Checked = $m.Tag -eq $it.Prio }; $prioMenu.Show($list, $pt) }
$sortMenu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin = $true; Font = $fMenu }
$sortMenu.Add_Opening({ $sortMenu.Items.Clear(); $n = $L.sortNames -split '\|'; $i = 0
    foreach ($m in 'manual', 'recent', 'name') { $it = $sortMenu.Items.Add($n[$i]); $it.Tag = $m; $it.Checked = $m -eq $sortMode; $it.Add_Click({ param($s) Set-Sort $s.Tag }); $i++ } })
$bSort.Add_Click({ $sortMenu.Show($bSort, (New-Object Drawing.Point 0, ($bSort.Height + 2))) })
$bAll.Add_Click({ Open-Many $rows })
# devriye: ayrı süreçte çalışır, panel kapansa da sürer; durum kayıt defterinden 2 sn'de bir okunur
function Update-PatrolBtn {
    $on = Test-PatrolOn; $now = [string](Get-Pref PatrolNow); if ($now.Length -gt 26) { $now = $now.Substring(0, 25) + '…' }
    $txt = $(if (-not $on) { $L.patrolOff } elseif (Get-Pref PatrolStop) { $L.patrolStopping } else { $L.patrolOn -f $now })
    if ($bPatrol.Text -ne $txt) { $bPatrol.Text = $txt; Set-BtnKind $bPatrol $(if ($on) { 'primary' } else { 'default' }) }
}
$bPatrol.Add_Click({
    if (Test-PatrolOn) { if ([Windows.Forms.MessageBox]::Show($f, $L.patrolStopAsk, $L.patrol, 'YesNo') -eq 'Yes') { Set-Pref PatrolStop 1 } }
    elseif ([Windows.Forms.MessageBox]::Show($f, "$($L.patrolAsk -f $patrolRoot)`n`n$(Get-PatrolPlanText @(Get-PatrolItems))", $L.patrol, 'YesNo', 'Warning') -eq 'Yes') {
        Start-Process powershell.exe -WindowStyle Minimized -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'panel.ps1')`" -Patrol"
        Set-Pref PatrolNow '…' }
    Update-PatrolBtn })
# sağ tık: son briefing'i ya da devriye klasörünü aç (sabah raporu bir kez açılıp kapanınca bulunması zordu)
$patrolMenu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin = $false; Font = $fMenu }
$pmLast = $patrolMenu.Items.Add($L.pLast); $pmLast.Add_Click({ if ($pmLast.Tag) { Start-Process $pmLast.Tag } })
$patrolMenu.Items.Add($L.pFolder).Add_Click({ $null = New-Item -ItemType Directory -Force $patrolRoot; Start-Process explorer.exe $patrolRoot })
$patrolMenu.Add_Opening({ $pmLast.Tag = (Get-ChildItem -Path "$patrolRoot\*\SABAH-BRIEFING.*" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1).FullName; $pmLast.Enabled = [bool]$pmLast.Tag })
$bPatrol.ContextMenuStrip = $patrolMenu
$patrolTimer = New-Object Windows.Forms.Timer -Property @{ Interval = 2000 }; $patrolTimer.Add_Tick({ Update-PatrolBtn }); $patrolTimer.Start(); Update-PatrolBtn
$bAdd.Add_Click({ $p = Pick-Folder $L.pickAdd $projRoot; if ($p) { Try-Do { Set-Shortcut $p '' $curTab } } })
$bNew.Add_Click({
    $n = Read-Text ($L.newAsk -f $projRoot) $L.new ''
    if ($n) { Try-Do { $d = Join-Path $projRoot $n; if (Test-Path -LiteralPath $d) { throw ($L.already -f $d) }
        $null = New-Item -ItemType Directory $d; Set-Shortcut $d '' $curTab; Start-Claude $d $n '' (Get-TabAcc $curTab) $curTab } } })

# Explorer'dan bırak: klasör = ekle, görsel bir projenin üstüne = logosu
$imgExt = '\.(png|jpe?g|bmp|gif)$'
foreach ($c in $f, $list) {
    $c.Add_DragEnter({ param($s, $e) if ($e.Data.GetDataPresent('FileDrop')) { $e.Effect = 'Copy' } })
    $c.Add_DragDrop({ param($s, $e)
        $files = @($e.Data.GetData('FileDrop')); $r = $dropRow; $script:dropRow = -1
        if ($r -ge 0 -and $files[0] -match $imgExt) { $it = $rows[$r]; Try-Do { Set-Logo $it $files[0] }; return }
        Try-Do { foreach ($p in $files) { if (Test-Path -LiteralPath $p -PathType Container) { Set-Shortcut $p '' $curTab } } } })
}
$list.Add_DragOver({ param($s, $e) if ($e.Data.GetDataPresent('FileDrop')) { $e.Effect = 'Copy' }
    $r = -1; if (@($e.Data.GetData('FileDrop'))[0] -match $imgExt) { $h = Hit-List $list.PointToClient((New-Object Drawing.Point $e.X, $e.Y)); if ($h -and $rows[$h.i].Exists) { $r = $h.i } }
    if ($r -ne $dropRow) { $script:dropRow = $r; $list.Invalidate() } })
$list.Add_DragLeave({ if ($dropRow -ge 0) { $script:dropRow = -1; $list.Invalidate() } })

# ---------- tepsi + genel kısayol ----------
$trayIcon = New-Object Windows.Forms.NotifyIcon -Property @{ Icon = $f.Icon; Text = 'Claunchpad'; Visible = $trayOn }
$trayMenu = New-Object Windows.Forms.ContextMenuStrip -Property @{ Font = $fMenu }
$trayMenu.Add_Opening({ $trayMenu.Items.Clear()
    $m = $trayMenu.Items.Add($L.trayShow); $m.Font = New-Object Drawing.Font $fMenu, ([Drawing.FontStyle]::Bold); $m.Add_Click({ Show-Panel }); [void]$trayMenu.Items.Add('-')
    foreach ($it in @($allRows | Where-Object Exists | Sort-Object @{ Expression = { -not $_.Pin } }, @{ Expression = 'Last'; Descending = $true } | Select-Object -First 8)) {
        $m = $trayMenu.Items.Add($it.Name, $icons[$it.Icon]); $m.Tag = $it; $m.Add_Click({ param($s) Open-Claude $s.Tag $null }) }
    [void]$trayMenu.Items.Add('-'); $m = $trayMenu.Items.Add($L.quit); $m.Add_Click({ Quit-Panel }) })
$trayIcon.ContextMenuStrip = $trayMenu
$trayIcon.Add_MouseClick({ param($s, $e) if ($e.Button -eq 'Left') { Show-Panel } })
function Show-Panel {
    if (-not $f.Visible) { $f.Show() }; if ($f.WindowState -eq 'Minimized') { $f.WindowState = 'Normal' }
    $f.Activate(); Hide-Settings; [void]$search.Focus(); $search.SelectAll()
}
$hk = $null
function Update-Hotkey {
    if ($hk) { $hk.Release(); $script:hk = $null }
    if ($hotkeyOn) { $script:hk = New-Object ClHotkey 0x4003, 0x20   # Ctrl+Alt (+ tekrar etme), Space
        $hk.Add_Pressed({ if ($f.Visible -and $f.ContainsFocus -and $f.WindowState -ne 'Minimized') { if ($trayOn) { $f.Hide() } else { $f.WindowState = 'Minimized' } } else { Show-Panel } }) }
}
function Stop-Instance { if ($hk) { $hk.Release(); $script:hk = $null }; if ($mutex) { $mutex.ReleaseMutex(); $mutex.Dispose(); $script:mutex = $null } }
function Quit-Panel { $script:quitting = $true; $f.Close(); Stop-Instance; $trayIcon.Visible = $false; $ctx.ExitThread() }
function Save-Bounds { if ($f.Visible -and $f.WindowState -eq 'Normal') { Set-Pref Bounds ('{0},{1},{2},{3}' -f $f.Left, $f.Top, $f.Width, $f.Height) } }
$f.Add_FormClosing({ param($s, $e) Save-Bounds; if ($trayOn -and -not $quitting -and $e.CloseReason -eq 'UserClosing') { $e.Cancel = $true; $f.Hide() } })
$f.Add_FormClosed({ Stop-Instance; $trayIcon.Visible = $false; $trayIcon.Dispose(); $ctx.ExitThread() })
# ikinci açılıştan gelen "öne gel" sinyali + arka plandaki git sonuçları
$timer = New-Object Windows.Forms.Timer -Property @{ Interval = 300 }
$restartAt = $null
$timer.Add_Tick({ if ($restartAt) { if ($quitEvt.WaitOne(0) -or ((Get-Date) - $restartAt).TotalSeconds -gt 20) { $script:restartAt = $null; Quit-Panel }; return }
    if ($showEvt.WaitOne(0)) { Show-Panel }; $n = [int]$gitDirty['#n']; if ($n -ne $gitSeen) { $script:gitSeen = $n; $list.Invalidate() } })
$timer.Start()
# pencereye dönünce: son kullanım zamanları ve git durumu tazelensin (en fazla 30 sn'de bir)
$f.Add_Activated({ if (((Get-Date) - $lastRefresh).TotalSeconds -gt 30 -and -not $edit.Visible) { Refresh-List } })

# eski panel kısayolları konsol programı açıyordu (powershell.exe / conhost.exe: terminal sekmesi): başlatıcıya çevir
foreach ($pl in (Join-Path $desk 'Claunchpad.lnk'), $startLnk) { if ((Test-Path -LiteralPath $pl) -and $shell.CreateShortcut($pl).TargetPath -match '\\(powershell|conhost)\.exe$') { Set-PanelLnk $pl $(if ($pl -eq $startLnk) { '-Tray' }) } }
# eski kısayollar: claude terminal başlığını değiştirmesin
foreach ($it in Get-Items) { $k = Get-Link $it.Lnk
    if ($k.Arguments -notmatch 'DISABLE_TERMINAL_TITLE') { $k.Arguments = $k.Arguments -replace "WindowTitle='([^']*)'; ", 'WindowTitle=''$1''; $$env:CLAUDE_CODE_DISABLE_TERMINAL_TITLE=''1''; '; $k.Save() }
    # eski kısayollar: "iş bitince silinecekler" listesi de verilsin (Get-ClaudeCmd)
    if ($it.Exists -and $k.Arguments -notmatch 'append-system-prompt-file') { try { Set-Shortcut $it.Dir $it.Name $it.Tab } catch {} } }
Refresh-List
try { Install-ViewerHook } catch {}   # Claude cevabında görsel/video/PDF geçerse oynatıcı açılsın
Update-Hotkey
if (-not (Get-Pref IntroSeen)) { Show-Screen $pIntro }
if ($Settings) { Show-Settings }
$f.Add_Shown({ $f.Activate(); if ($Settings) { [void]$quitEvt.Set() }; if (-not $pSet.Visible) { [void]$list.Focus() } })
$ctx = New-Object Windows.Forms.ApplicationContext
if (-not $Tray) { $f.Show() }
[Windows.Forms.Application]::Run($ctx)
