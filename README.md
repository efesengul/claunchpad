<p align="center">
  <img src="docs/main-en.png" width="720" alt="Claunchpad: projects in tabs, each one click away from a Claude Code terminal">
</p>

<h1 align="center">Claunchpad</h1>

<p align="center">
  <b>Open any project in Claude Code with one click.</b><br>
  A small Windows panel for <a href="https://claude.com/claude-code">Claude Code</a>: your projects in tabs, a viewer for everything Claude makes, and an optional overnight patrol.
</p>

<p align="center">
  <a href="https://github.com/efesengul/claunchpad/releases/latest"><b>⬇ Download the latest version (V2.3.1)</b></a>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#user-guide">User guide</a> ·
  <a href="#patrol-mode-overnight-unattended">Patrol</a> ·
  <a href="#viewer">Viewer</a> ·
  <a href="#faq">FAQ</a> ·
  <a href="#older-versions">Older versions</a> ·
  <a href="#türkçe">Türkçe</a>
</p>

---

## Why?

If you use Claude Code on Windows, you probably start every session the same way: open a terminal, `cd` into the project folder (where was it again?), type `claude`, and remember whether you wanted `--continue` or `--resume`. Then Claude says "saved to `out\render\final.mp4`" and you go digging through Explorer.

**Claunchpad puts all of that one click away.**

- **One click to a Claude terminal.** **Claude ▶** opens a terminal in the project folder with `claude` running. Shift+Enter continues the last conversation.
- **Tabs, search, pins.** Group projects in tabs, find any of them with Ctrl+K, pin the ones you use most, sort by recent.
- **Separate Claude accounts per tab.** A tab can use another Claude login (`~\.claude-2`…), so work and personal projects don't mix.
- **Git at a glance.** Each row shows the branch and whether there are uncommitted changes.
- **Viewer.** Every image, video, audio file and PDF your projects produce, in one window, newest first. It opens by itself when Claude mentions a file.
- **Patrol (optional).** Runs Claude on your projects overnight, on copies, and applies the work only after a second check approves it. It never deletes anything.
- **Desktop shortcuts.** Each project is a `Claude - <name>` shortcut with its own icon (Claude + the project's logo). They work with the panel closed.
- **No dependencies.** One PowerShell script for the Windows PowerShell 5.1 that ships with Windows 10 and 11. No Node, no Python, no admin rights, no telemetry.
- **English and Turkish.**

<p align="center">
  <img src="docs/viewer-en.png" width="720" alt="Viewer: images, videos and PDFs from all projects, newest first">
</p>

## New in the repository (not released yet)

- **Ideas.** The **Ideas** button opens your notes from saved Instagram and X posts. Filter them, send one to a project, mark it done. Collecting them needs Python; see [`fikir-defteri/`](fikir-defteri/).
- **Patrol leaves the original repository alone.** Git worktrees store absolute paths, so a commit in the patrol's copy could land in your original repository. Links are now redirected to the copy, or cut if they point outside the project.
- **Patrol runs without connectors.** MCP servers (mail, calendar, payments…) and the Chrome connection are off during a patrol, and the guard blocks them too.
- **Patrol continues after a usage limit.** It resumes the same conversation instead of starting the step again, and a temporary server error no longer counts as a used-up account.
- **Your own edits win.** If you change the same files or commit while the patrol is running, nothing is written; the result waits for your review.
- **Honest status when something breaks.** If writing back to a project stops halfway (disk full, crash), the briefing says so and shows where the previous version is. If the main patrol process closes, the projects it started stop too.
- **Get your projects on another computer.** `powershell -ExecutionPolicy Bypass -File panel.ps1 -Sync` lists the GitHub repositories you do not have here yet; add `-Proj <name>` to clone one and put it on the panel (`-Proj *` for all). Needs the [GitHub CLI](https://cli.github.com), signed in. It only downloads, and brings what was pushed, not uncommitted work.
- **Several projects at once (experimental, off by default).** See [below](#several-projects-at-once-experimental).

## What's new in 2.3

2.3.1: the viewer window has its own icon (Claude + ▶) in the title bar and taskbar, and the self-tests also pass when the folder is extracted under `%TEMP%`.

- **Patrol never deletes.** The limited "move stale files to an archive" option is gone. Claude can only suggest removals in the report; you decide.
- **Stronger patrol guard.** Push, publish and deploy commands, creating junctions/symlinks, and shell access to the original project folder are now blocked too. If the guard itself fails, the tool call is blocked (fail-closed).
- **Viewer finds more files.** It now also opens files Claude names relative to the project root, by file name only (if changed in the last 2 hours), or as Git Bash paths (`/c/Users/...`). Tested against real transcripts: missed files dropped from 66 to 15.
- **Viewer search and "Open in app".** Filter by file name (Ctrl+F), open the file in its default app (Enter), and paths show `~` instead of your user folder.
- **Polish.** The bottom bar no longer overlaps in narrow windows, and new screenshots.

## Install

1. Install [Claude Code](https://claude.com/claude-code) and make sure the `claude` command works in a terminal.
2. Download the latest version from **[Releases](https://github.com/efesengul/claunchpad/releases/latest)** (`Claunchpad-v2.3.1.zip`) and extract it. Or:
   ```powershell
   git clone https://github.com/efesengul/claunchpad.git
   ```
3. Put the folder somewhere permanent, for example `C:\Users\<you>\claunchpad`.
4. Double-click **`install.cmd`**. A **Claunchpad** shortcut appears on your desktop.

If you move the folder later, run `install.cmd` again.

> **Windows says the script is blocked?** Right-click the ZIP before extracting → *Properties* → tick *Unblock*. `install.cmd` already runs the script with `-ExecutionPolicy Bypass`, so you don't need to change any system policy.

## User guide

### Projects
- **Add folder**, drag a folder onto the window, or **New project** (creates a folder in your projects directory and opens Claude in it).
- **Claude ▶** or double-click: open Claude. **Enter** opens the selected project, **Shift+Enter** continues the last conversation.
- **Test** opens the project's running localhost server, or its `index.html`.
- Click the colored dot on a row to set its patrol priority.

<p align="center"><img src="docs/menu-en.png" width="600" alt="Right-click menu"></p>

### Right-click menu
| Item | What it does |
|---|---|
| Open Claude / Continue / Pick an older conversation | `claude`, `claude --continue`, `claude --resume` |
| Pin, Rename (F2), Choose logo, Color | How the row looks |
| Launch settings… | Per-project extra arguments (e.g. `--model opus`) and environment variables |
| Open folder / Open in viewer / Copy path | The usual shortcuts |
| Move to tab / Claude account | Which tab and which Claude login |
| Move… / Relink… | Move the folder (shortcut and Claude history follow), or point a "Not found" project to its new place |
| Delete shortcut (Del) | Removes the shortcut only; your folder is never touched |

### Settings
**⚙ Settings** (bottom left): theme, accent color, density, text size, language, what double-click does, sort order, Ctrl+Alt+Space hotkey, tray, start with Windows, projects folder.

<p align="center"><img src="docs/settings-en.png" width="600" alt="Settings"></p>

### Patrol mode (overnight, unattended)
**Patrol** (bottom right) runs Claude on every project one by one while you sleep, then opens a morning briefing. It is off unless you start it, and it uses your Claude plan's usage.

How it keeps your projects safe:
- **Copies, not originals.** Each project is first backed up as-is (`onceki`), and Claude works in a separate copy (`calisma`) under `%USERPROFILE%\Claunchpad-Devriye\<date>\`.
- **Second opinion.** A second Claude run compares the copy with the backup. Only if it writes `VERDICT: OK` are the copy's **new and changed** files written into the project. A file you edited during the night is never overwritten by an older copy.
- **Nothing is ever deleted or moved in your projects.** Write-back only adds and updates (`robocopy /E /XO`, never `/MIR`). Junctions/symlinks and install folders (`node_modules`, `.venv`…) are left exactly as they are.
- **A guard hook on every tool call.** Even with permission prompts skipped inside the copy, Claude cannot delete, move or rename files, push, publish or deploy, create junctions/symlinks, touch the original project from the shell, or write outside its copy. If the guard can't check a call, the call is blocked.
- **Housekeeping only in its own folder.** The patrol keeps the last 2 records per project and clears its temp folder; after a copy is applied it is removed (the backup and the report stay). Processes Claude left running from its copy are stopped.
- Skips a project when there is not enough disk space for its backup. When every account hits its usage limit, it waits for the reset time.

Be aware: inside its copy, Claude runs without permission prompts and can run programs and use the network. The guard is a safety net based on command patterns, not a sandbox. Start with a few projects and read the first briefings.

Priority per project (*Focus / High / Medium / Low / Skip*) sets the model and the time budget. Right-click the Patrol button to open the last briefing or the patrol folder. Headless: `panel.ps1 -Patrol`. When it finishes on its own, the computer goes to sleep (not when you stop it).

#### Several projects at once (experimental)
Off by default. In **Settings**, under *Patrol*, choose how many projects run at a time (1 = one by one, up to 5) and, if you like, a time after which no new project starts.

At most 2 projects run per Claude account. To change that, set `PatrolPerAcc` under `HKCU\Software\Claunchpad`.

- The morning briefing becomes one page that updates while the patrol runs.
- Each project stays on its own Claude account. When that account hits its limit, its projects wait for the reset and then continue.
- It uses up your plan's limit faster. Start with 2.
- New projects wait while less than 3 GB of memory is free.

### Viewer
**Viewer** (bottom bar) opens one window with every image, video, audio file and PDF in your projects (plus Desktop and Downloads), newest first. New files appear by themselves, marked NEW.

- Click a file to see it large. Zoom with the wheel, drag to pan, double-click for 100 %. Videos never start on their own.
- Filter by project (right-click a project › *Open in viewer*), by type, or by name (**Ctrl+F**). **Enter** or **Open in app** opens the file in its default program; **Show in folder** selects it in Explorer.
- **Opens by itself:** when Claude's reply names an existing media file, a Stop hook opens the viewer on it, even with the panel closed. Full paths, paths relative to the project, Git Bash paths (`/c/...`) and bare file names of files changed in the last 2 hours all work. Not during patrol. The hook is added to each Claude account's `settings.json` (a backup is kept next to it as `.claunchpad-bak`).
- By hand: `powershell -File panel.ps1 -View -Open "<file>"`.
- It runs in an Edge or Chrome app window on a local server only your machine can reach (random key in the address, only known folders are served), and closes itself 10 minutes after its window is gone.

## FAQ

**Where are my projects stored?**
Nowhere new. Each project is a `Claude - <name>.lnk` shortcut on your desktop, or in one subfolder of it (for example `Desktop\Claude\`). Settings are small values in the registry under `HKCU\Software\Claunchpad`.

**Does it change my projects?**
Only when you ask: *Move*, *New project*, or a *Patrol* (which writes only new and changed files, only after the check approves them, keeps a backup, and never deletes).

**Does it change my Claude settings?**
It adds one Stop hook (for the viewer) to each account's `settings.json`, after saving a `.claunchpad-bak` copy. Remove the `-ViewHook` entry to turn it off.

**Which terminal does it open?**
Windows PowerShell, titled with the project name. If Windows Terminal is your default terminal app, Windows opens it there. WSL projects are not supported yet.

**macOS / Linux?**
No, this is a Windows-only tool (WinForms).

**How do I uninstall?**
Delete the Claunchpad folder, the `Claunchpad` desktop shortcut, the `Claude - *` shortcuts you no longer want, the `-ViewHook` entry in `~\.claude\settings.json`, and optionally the registry key `HKCU\Software\Claunchpad`.

## For developers

- `panel.ps1`: the whole app (WinForms on Windows PowerShell 5.1). Save it as **UTF-8 with BOM**, otherwise PowerShell 5.1 garbles non-ASCII text.
- `. .\panel.ps1 -NoUI` loads the functions without opening the window.
- Tests: `powershell -File tests\patrol.test.ps1` (write-back, junction safety, guard hook), `powershell -File tests\patrol-run.test.ps1` (git links, limits, resuming, parallel runs with a fake `claude`), `powershell -File tests\sync.test.ps1` (`-Sync` with a fake `gh`), `powershell -File tests\ayarlar.test.ps1` (settings screen without opening a window; `-Png <folder>` draws it) and `powershell -File tests\viewer.test.ps1` (viewer server, Stop hook path finding).
- UI strings live in the `$L` table, Turkish and English side by side. PRs adding languages are welcome.

---

## Türkçe

**Claunchpad, Windows için küçük bir Claude Code paneli.** Projelerin sekmelerde, her biri tek tıkla Claude terminali. Claude'un ürettiği her şey için bir oynatıcı ve isteğe bağlı gece devriyesi.

<p align="center">
  <img src="docs/main-tr.png" width="600" alt="Proje listesi">
</p>

**Neler yapar?**
- **Claude ▶** ya da çift tık: proje klasöründe terminal açar, `claude` çalışır. Shift+Enter son konuşmaya devam eder.
- Sekmeler, arama (Ctrl+K), sabitleme, son açılana göre sıralama, satırda git dalı ve kaydedilmemiş değişiklik. Her sekme ayrı bir Claude hesabı kullanabilir.
- **Sağ tık**: devam et, eski konuşmadan seç, başlatma ayarları, logo, renk, taşı, yeniden bağla, kısayolu sil.
- Projeler masaüstünde `Claude - <ad>` kısayolu olarak durur; panel kapalıyken de çalışır.
- **Oynatıcı**: projelerdeki görsel, video, ses ve PDF'ler tek pencerede, en yenisi üstte. Claude cevabında bir dosyanın adını geçirince kendiliğinden açılır: tam yol, projeye göre yol, Git Bash yolu (`/c/...`) ya da son 2 saatte değişmiş dosyanın yalnızca adı yeter. Dosya adına göre ara (Ctrl+F), Enter ile varsayılan uygulamada aç. Devriyede açılmaz.
- **Devriye**: gece projelerde sırayla gözetimsiz Claude çalıştırır. Önce yedek alınır, Claude kopyada çalışır; ikinci bir kontrol `VERDICT: OK` derse yalnızca yeni ve değişen dosyalar projeye yazılır. **Projelerinde hiçbir dosya silinmez ya da taşınmaz.** Her araç çağrısında çalışan kanca silme/taşımayı, push/yayın/deploy'u, bağlantı (junction/symlink) oluşturmayı, orijinal projeye komutla erişmeyi ve kopya dışına yazmayı engeller; kanca denetleyemezse çağrıyı engeller. Bitince bilgisayar uyur, sabah briefing açılır. Not: kopyanın içinde Claude izin sormadan program çalıştırabilir ve ağa çıkabilir; kanca bir güvenlik ağıdır, tam bir yalıtım (sandbox) değildir.
- **Henüz yayınlanmayan yenilikler**: **Fikirler** düğmesi, Instagram ve X'te kaydettiklerinden çıkan notları gösterir. Devriyede bağlayıcılar (MCP) kapalıdır, limit dolunca aynı konuşma kaldığı yerden sürer, git worktree'lerde asıl depoya yazılmaz. Devriye sürerken aynı dosyaları sen de değiştirdiysen hiçbir şey yazılmaz, sonuç incelemeni bekler. Projeye yazma yarıda kalırsa sabah raporu bunu ve eski halin yerini söyler.
- **Projelerini başka bilgisayara al**: `powershell -ExecutionPolicy Bypass -File panel.ps1 -Sync`, GitHub'da olup bu bilgisayarda olmayan depolarını listeler. `-Proj <ad>` ekleyince o projeyi indirir ve panele koyar (`-Proj *` hepsini). Oturumu açık [GitHub CLI](https://cli.github.com) ister. Yalnızca indirir; GitHub'a gönderilmemiş iş gelmez.
- **Aynı anda birden çok proje (deneysel, kapalı)**: **Ayarlar**'daki *Devriye* bölümünden açılır (1 = sırayla, en çok 5). Belirli bir saatten sonra yeni projeye başlamamasını da oradan seçersin. Hesap başına en çok 2 proje çalışır. Limiti daha hızlı tüketir, 2 ile başla.

<p align="center">
  <img src="docs/viewer-tr.png" width="600" alt="Oynatıcı">
</p>

**Kurulum**
1. [Claude Code](https://claude.com/claude-code)'u kur (`claude` komutu çalışmalı).
2. Son sürümü **[Releases](https://github.com/efesengul/claunchpad/releases/latest)** sayfasından indir (`Claunchpad-v2.3.1.zip`), çıkar ve klasörü kalıcı bir yere koy. Eski sürümler aşağıda.
3. `install.cmd`'ye çift tıkla. Masaüstüne **Claunchpad** gelir.

Dil, Windows diline göre otomatik seçilir; ⚙ Ayarlar'dan değiştirilebilir.

## Older versions

Every earlier version stays downloadable. / Eski sürümlerin hepsi indirilebilir kalır.

| Version | What it is | Download |
|---|---|---|
| V2.3 | Patrol never deletes, stronger guard, smarter viewer | [Claunchpad-v2.3.zip](https://github.com/efesengul/claunchpad/releases/download/v2.3/Claunchpad-v2.3.zip) |
| V2.2 | Patrol cleanup, orphan processes, temp leaks | [Claunchpad-v2.2.zip](https://github.com/efesengul/claunchpad/releases/download/v2.2/Claunchpad-v2.2.zip) |
| V2.1 | Patrol mode (overnight, unattended) | [Claunchpad-v2.1.zip](https://github.com/efesengul/claunchpad/releases/download/v2.1/Claunchpad-v2.1.zip) |
| V2.0 | New UI: sidebar, search, pins, tray, hotkey | [Claunchpad-v2.0.zip](https://github.com/efesengul/claunchpad/releases/download/v2.0/Claunchpad-v2.0.zip) |
| V1.2 (minimal) | Simple list, tabs, a Claude account per tab | [Claunchpad-v1.2.zip](https://github.com/efesengul/claunchpad/releases/download/v1.2/Claunchpad-v1.2.zip) |
| V1.0 (minimal) | The first, vanilla one-click launcher | [Claunchpad-v1.0.zip](https://github.com/efesengul/claunchpad/releases/download/v1.0/Claunchpad-v1.0.zip) |

All releases: [github.com/efesengul/claunchpad/releases](https://github.com/efesengul/claunchpad/releases)

## License

[MIT](LICENSE). Free to use, change and share.

<sub>Claunchpad is an independent open-source project and is not affiliated with Anthropic. Claude and Claude Code are trademarks of Anthropic.</sub>
