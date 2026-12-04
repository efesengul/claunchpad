<p align="center">
  <img src="docs/intro-en.png" width="300" alt="Claunchpad welcome screen">
</p>

<h1 align="center">Claunchpad</h1>

<p align="center">
  <b>Open any project in Claude Code with one click.</b><br>
  A tiny Windows launcher for <a href="https://claude.com/claude-code">Claude Code</a>: no more typing <code>cd ~/projects/...</code> before every session.
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#user-guide">User guide</a> ·
  <a href="#faq">FAQ</a> ·
  <a href="#türkçe">Türkçe</a>
</p>

---

## Why?

If you use Claude Code on Windows, you probably start every session the same way: open a terminal, `cd` into the project folder (where was it again?), type `claude`, and remember whether you wanted `--continue` or `--resume`. With five or ten projects, that adds up.

**Claunchpad is a small project switcher for Claude Code.** Add your project folders once. After that, opening Claude in the right folder is one click, or one double-click, from a panel or straight from your desktop.

- **One click to a Claude terminal.** Press **Claude ▶** and a PowerShell window opens in that project's folder with `claude` already running.
- **Continue where you left off.** Right-click → *Continue last conversation* (`claude --continue`) or *Pick an older conversation* (`claude --resume`). You can also make double-click always continue.
- **Your projects as desktop shortcuts.** Each project becomes a `Claude - <name>` shortcut with its own icon: the Claude icon plus the project's logo (found automatically) or its first letter. They work even when the panel is closed, and you can pin them to Start or the taskbar.
- **Drag and drop.** Drop any folder onto the window to add it.
- **Moved a folder? No problem.** If a project folder moves, Claunchpad finds it again, updates the shortcut and copies over Claude's conversation history and memory for that project, so `--continue` still works.
- **New project in one step.** *New project* creates a folder in your projects directory and opens Claude in it.
- **No setup, no dependencies.** A single PowerShell script using the Windows PowerShell 5.1 that ships with Windows 10 and 11. No Node, no Python, no installer, no admin rights, no telemetry.
- **English and Turkish.** It follows your Windows display language and can be switched in Settings.

<p align="center">
  <img src="docs/main-en.png" width="380" alt="Claunchpad project list">
  &nbsp;
  <img src="docs/menu-en.png" width="380" alt="Right-click menu: continue, resume, VS Code, rename, logo, move">
</p>

## Install

1. Install [Claude Code](https://claude.com/claude-code) and make sure the `claude` command works in a terminal.
2. Download this repository: **Code → Download ZIP**, then extract it. Or:
   ```powershell
   git clone https://github.com/efesengul/claunchpad.git
   ```
3. Put the folder somewhere permanent, for example `C:\Users\<you>\claunchpad`.
4. Double-click **`install.cmd`**. A **Claunchpad** shortcut appears on your desktop.

That's it. If you move the folder later, run `install.cmd` again.

> **Windows says the script is blocked?** Right-click the ZIP before extracting → *Properties* → tick *Unblock*. `install.cmd` already runs the script with `-ExecutionPolicy Bypass`, so you don't need to change any system policy.

## User guide

### 1. First launch
A welcome screen explains the basics. Press **Get started**.

### 2. Add your first project
The list starts empty. Choose one:
- **+ Add your first project** and pick a folder,
- drag a folder from Explorer onto the window, or
- **Start a new project** to create a fresh folder in your projects directory.

<p align="center"><img src="docs/empty-en.png" width="320" alt="Empty state with Add your first project button"></p>

### 3. Open Claude
- **Claude ▶** or **double-click** a row: opens a terminal in that folder running `claude`.
- **Folder**: opens the folder in Explorer.
- **Enter** opens the selected project; **Shift+Enter** continues the last conversation.

### 4. Right-click menu
| Item | What it does |
|---|---|
| Open Claude | New Claude session in the project folder |
| Continue last conversation | `claude --continue` |
| Pick an older conversation | `claude --resume` |
| Open folder / Open in VS Code / Copy path | The usual shortcuts |
| Rename (F2) | Renames the shortcut (not the folder) |
| Choose logo / Back to initial | Set the project's icon by hand |
| Move… | Moves the folder and keeps the shortcut and Claude history working |
| Relink… | Point a "Not found" project at its new location |
| Delete shortcut (Del) | Removes the shortcut only; your folder is never touched |

### 5. Settings
Click **⚙** in the top-right corner.

<p align="center"><img src="docs/settings-en.png" width="320" alt="Settings: language, double-click behavior, projects folder"></p>

- **Language**: English or Türkçe.
- **Double-click and Claude ▶**: start a new conversation, or always continue the last one.
- **Projects folder**: where *New project* creates folders and where folder pickers open.
- **Show welcome screen**: see the intro again.

### 6. Patrol mode (overnight, unattended)
**Patrol** (bottom right) runs Claude on every project one by one while you sleep, then opens a morning briefing.

- Each project is first backed up as-is (`onceki`), and Claude works in a fresh copy (`calisma`) under `%USERPROFILE%\Claunchpad-Devriye\<date>\`. Permission prompts are skipped there.
- A second Claude run compares the copy with the backup. Only if it writes `VERDICT: OK` are its new and changed files copied into the project; a file you edited during the patrol is never overwritten by an older copy. Nothing in the project is ever permanently deleted: Claude can only list stale files in `DEVRIYE-SIL.txt`, the check run reviews the list, and the panel moves a file to `Claunchpad-Devriye\_silinenler` (kept 30 days) only if it is a small (≤ 20 MB) non-media file outside `.git`, with no junction on its path, unchanged since the backup; at most 20 files / 100 MB per project. Set the registry value `PatrolDelete` to `0` to turn this off. Junctions/symlinks and install folders (`node_modules`, `.venv`…) in the project are never touched.
- Claude in the patrol cannot delete or move files, nor write outside its copy: a hook blocks those tool calls even with permissions skipped. A project is skipped if there is not enough disk space for its backup. When a project is done, the processes Claude left running from its copy (dev servers, test browsers) are stopped and its temp folder is cleared.
- Only the last 2 patrol records of each project are kept. Once a copy is applied, it is removed (it now equals the project); the backup and the report stay.
- Priority per project (click the colored dot on its row): *Focus / High / Medium / Low / Skip* sets the model and the time budget. When every account hits its usage limit, the patrol waits for the reset time.
- Right-click the Patrol button to open the last briefing or the patrol folder. The patrol also runs headless: `panel.ps1 -Patrol`. When it finishes on its own the computer goes to sleep (not when you stop it).
- Self-test of the write-back step: `powershell -File tests\patrol.test.ps1`.

## FAQ

**Where are my projects stored?**
Nowhere new. Each project is just a `Claude - <name>.lnk` shortcut on your desktop, or in one subfolder of it if you want them grouped (for example `Desktop\Claude\`). Delete the shortcut and it's gone from the list. Settings are four small values in the registry under `HKCU\Software\Claunchpad`.

**Does it change my projects?**
No. Claunchpad only reads your folders to find a logo. It writes only when you explicitly *Move* a project, create a *New project*, or start a *Patrol* (which applies its changes only after the check approves them, and keeps a backup).

**Which terminal does it open?**
Windows PowerShell, titled with the project name, running `claude` in the project folder.

**Does it work with Windows Terminal / WSL?**
It opens a regular PowerShell console. If Windows Terminal is your default terminal app, Windows opens it there. WSL projects are not supported yet.

**macOS / Linux?**
No, this is a Windows-only tool (WinForms). On macOS/Linux a shell alias or `zoxide` does a similar job.

**How do I uninstall?**
Delete the Claunchpad folder, the `Claunchpad` desktop shortcut, any `Claude - *` shortcuts you no longer want, and optionally the registry key `HKCU\Software\Claunchpad`.

## For developers

- `panel.ps1`: the whole app (WinForms on Windows PowerShell 5.1). Save it as **UTF-8 with BOM**, otherwise PowerShell 5.1 garbles non-ASCII text.
- `. .\panel.ps1 -NoUI` loads the functions without opening the window, which is handy for scripting (`Set-Shortcut`, `Move-Project`, …).
- UI strings live in the `$L` table, with Turkish and English side by side. PRs adding more languages are welcome.
- `install.cmd`: creates the desktop shortcut. `icons\`: generated icons (git-ignored).

---

## Türkçe

**Claunchpad, Windows için küçük bir Claude Code proje paneli.** Her seferinde terminal açıp `cd` ile proje klasörünü aramak yerine, projeni listeden seç ve tek tıkla Claude'u o klasörde aç.

<p align="center">
  <img src="docs/intro-tr.png" width="300" alt="Karşılama ekranı">
  &nbsp;
  <img src="docs/main-tr.png" width="300" alt="Proje listesi">
</p>

**Neler yapar?**
- **Claude ▶** ya da çift tık: proje klasöründe terminal açar, `claude` çalışır.
- **Sağ tık**: son konuşmaya devam et (`--continue`), eski konuşmalardan seç (`--resume`), VS Code'da aç, yeniden adlandır, logo seç, taşı, yeniden bağla, sil.
- Projeler masaüstünde `Claude - <ad>` kısayolu olarak durur, logolarıyla birlikte. Panel kapalıyken de çalışırlar.
- Klasörü pencereye sürükleyerek ekle. Klasör yer değiştirirse panel onu bulur ve Claude geçmişini de taşır.
- **⚙ Ayarlar**: dil (Türkçe/English), çift tıkın ne yapacağı, projeler klasörü.
- **Devriye**: gece bütün projelerde sırayla gözetimsiz Claude çalıştırır. Önce yedek alınır, Claude kopyada çalışır. İkinci bir kontrol `VERDICT: OK` derse yeni ve değişen dosyalar projeye işlenir; projede hiçbir dosya kalıcı silinmez (devriyenin gereksiz bulduğu küçük dosyalar sıkı kontrolden geçerse 30 gün saklanan `_silinenler` arşivine taşınır; `PatrolDelete=0` kapatır). Her projenin son 2 devriye kaydı saklanır. Bitince bilgisayar uyku moduna geçer. Sabah briefing açılır; düğmeye sağ tıklayınca son briefing tekrar açılır.
- Kurulum gerektiren hiçbir şey yok: Windows'taki PowerShell 5.1 yeterli.

**Kurulum**
1. [Claude Code](https://claude.com/claude-code)'u kur (`claude` komutu çalışmalı).
2. Bu repoyu indir (**Code → Download ZIP**) ve klasörü kalıcı bir yere koy.
3. `install.cmd`'ye çift tıkla. Masaüstüne **Claunchpad** gelir.

Dil, Windows diline göre otomatik seçilir (Türkçe değilse İngilizce). ⚙ düğmesinden değiştirebilirsin.

## License

[MIT](LICENSE). Free to use, change and share.

<sub>Claunchpad is an independent open-source project and is not affiliated with Anthropic. Claude and Claude Code are trademarks of Anthropic.</sub>
