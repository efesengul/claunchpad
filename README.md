# Claunchpad

A tiny Windows panel for [Claude Code](https://claude.com/claude-code): open any project in a terminal with Claude, in one click.

[Türkçe aşağıda ↓](#türkçe)

- Every project is a `Claude - <name>` shortcut on your desktop (or in one subfolder of it). No config file, no database.
- **Claude ▶** opens a PowerShell terminal in that folder with `claude` running. **Folder** opens it in Explorer.
- **Right-click**: continue the last conversation, pick an older one, open in VS Code, rename, choose a logo, move, relink, delete.
- Drag a folder onto the panel to add it. Moved a project? The panel finds it again and carries Claude's history over.
- Icons: the Claude icon plus your project's logo (found automatically) or its initial.
- English and Turkish. Picks your Windows display language; change it from the ⚙ button.

## Install
1. Install [Claude Code](https://claude.com/claude-code) so the `claude` command works.
2. Download this repo (Code → Download ZIP) and put the folder somewhere permanent.
3. Double-click `install.cmd`. A **Claunchpad** shortcut appears on your desktop.

If you move the folder later, run `install.cmd` again.

Requirements: Windows 10/11 with the built-in Windows PowerShell 5.1. Nothing else to install.

## Files
- `panel.ps1`: the whole app (WinForms). Must be saved as UTF-8 **with BOM**, otherwise PowerShell 5.1 garbles non-ASCII text.
- `install.cmd`: creates the desktop shortcut.
- `icons\`: generated icons (personal, git-ignored).

## Türkçe

Claude Code için küçük bir Windows paneli: istediğin projeyi tek tıkla terminalde Claude ile aç.

- Her proje masaüstünde (ya da bir alt klasöründe) bir `Claude - <ad>` kısayolu. Ayar dosyası yok.
- **Claude ▶**: o klasörde terminal açar ve `claude` başlatır. **Klasör**: Explorer'da açar.
- **Sağ tık**: son konuşmaya devam et, eski konuşmalardan seç, VS Code, yeniden adlandır, logo seç, taşı, yeniden bağla, sil.
- Klasörü panele sürükleyerek ekle. Proje taşındıysa panel bulur, Claude geçmişini de taşır.
- Dil Windows dilinden gelir (Türkçe değilse İngilizce); ⚙ düğmesinden değiştirilebilir.

**Kurulum:** Claude Code'u kur, bu repoyu indirip kalıcı bir yere koy, `install.cmd`'ye çift tıkla.

## License
MIT
