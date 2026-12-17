<p align="center">
  <img src="assets/readme/banner.png" alt="Omarchy Tweaks: files, windows and colors, tuned in one panel. Developed by Bruno Albertini" width="100%">
</p>

<p align="center">
  <img alt="Omarchy 4.6+" src="https://img.shields.io/badge/Omarchy-4.6%2B-8BDBFA?style=flat-square&labelColor=102942">
  <img alt="Version" src="https://img.shields.io/badge/version-1.8.0-8BDBFA?style=flat-square&labelColor=102942">
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-8BDBFA?style=flat-square&labelColor=102942">
  <img alt="Languages" src="https://img.shields.io/badge/i18n-EN%20%C2%B7%20PT-8BDBFA?style=flat-square&labelColor=102942">
</p>

<p align="center">
  <img src="preview.png" alt="The Omarchy Tweaks panel next to Files with tabs, folder colors and custom icons" width="100%">
</p>

Omarchy Tweaks puts the small things that make a desktop feel finished in one place. It covers the
file manager, window focus, dialogs and a color studio. **Every feature has an icon, a one-line
description and its own on/off switch**, drawn in your current Omarchy theme. Turning the plugin off
in *Setup › Plugins* turns everything off, and removing it puts your system back the way it was.

Developed by **[Bruno Albertini | Gestão Cultural Pro](https://github.com/cliqueprojeto/)**.

*Leia em português: [README.pt-BR.md](README.pt-BR.md)*

## Contents

- [Highlights](#highlights)
- [Screenshots](#screenshots)
- [All features](#all-features)
- [Install](#install)
- [Update and remove](#update-and-remove)
- [What it changes on your system](#what-it-changes-on-your-system)
- [Requirements](#requirements)
- [Command line](#command-line)
- [Limits and notes](#limits-and-notes)
- [Credits and license](#credits-and-license)

<a id="highlights"></a>
<p><img src="assets/readme/h-destaques.png" height="44" alt="Highlights"></p>

- **Files (Folio), supercharged:**
  - browser-style tabs that you can drag to reorder or tear off into a new window;
  - folder colors and custom folder icons;
  - draggable dividers and configurable list columns;
  - quick permissions, and a "hide extensions" button;
  - the right-click menu shows the quick actions of your installed apps, one submenu per app with its icon, without repeats;
  - Files everywhere: folders and "Show in folder" from Chrome or any app open in Files, never in another file manager.
- **Windows that behave:**
  - a click anywhere on a window, on any monitor, focuses it and brings it to the front;
  - focus stays where you click; focus-follows-mouse is optional;
  - Alt+Tab and Super+Tab switch by recent use between the windows of every monitor, including those behind a maximized window;
  - each app's floating window reopens on the monitor where you closed it, with the same size and place;
  - floating workspaces work like other desktops: windows never turn into tiles, edge dragging snaps them to a half, a quarter or full screen, and snap layouts like on Windows 11 keep them floating.
- **Updates inside the app:** a notification when a new version is out, and one click in the panel to update, without reinstalling.
- **Dock:** window counters on each icon, and live previews when you rest the mouse on it.
- **Window wall:** every open window, on every monitor (minimized ones too), with live previews, in the *Open windows* tab.
- **Color studio:**
  - pick a color from the screen, or set it with SV/hue/alpha controls;
  - copy it as HEX, RGB, HSL, HSV, OKLCH or QML;
  - check WCAG contrast;
  - get matching palettes, and save named colors.
- **Right-sized dialogs:** alerts such as "Save changes?" keep their own size instead of opening as big as a file chooser.
- **Dialogs in your theme:** GTK alerts, choosers and permission prompts follow the colors of the applied Omarchy theme, and update when you switch themes.
- **Safe by design:**
  - nothing is written to `/usr`;
  - system integrations are installed only after you confirm;
  - everything is backed up first, and removing the plugin undoes it all.

<a id="screenshots"></a>
<p><img src="assets/readme/h-capturas.png" height="44" alt="Screenshots"></p>

| | |
|---|---|
| ![Every tweak with an icon, a description and a switch](screenshots/01-features.png) | ![Tabs, folder colors and icons in Files](screenshots/02-files-tabs.png) |
| **Features tab:** every tweak, one switch away | **Files:** tabs, colors and icons |
| ![Folder icon picker](screenshots/03-folder-icons.png) | ![Folder color dialog](screenshots/04-folder-colors.png) |
| **Folder icons:** thousands of themed system icons | **Folder colors:** presets or your own named colors |
| ![Permissions dialog](screenshots/05-permissions.png) | ![Color studio](screenshots/06-color-studio.png) |
| **Permissions:** Read/Write/Execute, plus Remove | **Color studio:** formats, contrast and palettes |

<a id="all-features"></a>
<p><img src="assets/readme/h-recursos.png" height="44" alt="All features"></p>

Open the panel from the 󱧼 icon on the bar. Left click opens it on the last tab you used, and right
click opens *Open windows*. Every row below is a switch in the **Features** tab.

<p><img src="assets/readme/h-explorador.png" height="38" alt="File manager (Files)"></p>

| | Feature | What it does |
|:-:|---|---|
| <img src="assets/readme/ic-divisorias.png" width="30" alt=""> | **Draggable dividers** | Drag the sidebar, split-pane and column dividers. Widths apply to every window; double-click resets. |
| <img src="assets/readme/ic-abas.png" width="30" alt=""> | **Open folder in new tab** | Right-click a folder › *Open in New Tab*. Drag a tab sideways to reorder it, or down to open it in its own window. **Ctrl+T** opens, **Ctrl+Tab** switches, **Ctrl+Shift+W** closes. |
| <img src="assets/readme/ic-etiquetas.png" width="30" alt=""> | **Folder colors** | Right-click › *Folder Color*: presets or custom named colors. The dots under **Filters** in the sidebar list everything with that color: hover to see the name, right-click to rename a color (e.g. *Purple → Urgent*) or move it left/right, and remove a color from an item right in the list. Also in the save and open windows. |
| <img src="assets/readme/ic-icones-pastas.png" width="30" alt=""> | **Folder icons** | Right-click a folder (in the sidebar too) › *Folder Icon…*. Search the system's symbolic icons (Adwaita, Breeze…), drawn in the theme color, and see them in the list, grid, tabs and sidebar. |
| <img src="assets/readme/ic-ultimo-destino.png" width="30" alt=""> | **Remember the last save folder** | Save dialogs open where you last saved, from browsers and local apps. |
| <img src="assets/readme/ic-nome-por-clique.png" width="30" alt=""> | **File name in one click** | When saving, clicking an existing file copies its name into the field, ready to edit or replace. |
| <img src="assets/readme/ic-ocultar-extensoes.png" width="30" alt=""> | **Hide extensions button** | A `.ext` button hides extensions from names, including in the *Save* field. The extension is added back when you save, so the file keeps its type. |
| <img src="assets/readme/ic-permissoes.png" width="30" alt=""> | **Quick permissions** | Right-click › *Permissions…*: Owner, Group and Others with Read/Write/Execute, quick presets, and **Remove**. Adds Permissions and Owner columns to the list view. |
| <img src="assets/readme/ic-colunas.png" width="30" alt=""> | **Columns and sorting** | In list view, add, remove, reorder and sort columns (Type, Created, Modified…). The order updates by itself when files are saved or downloaded. The layout applies to every window. |
| <img src="assets/readme/ic-acoes-rapidas.png" width="30" alt=""> | **Quick actions in Files** | Right-click files to see the quick actions your installed apps provide, each app in its own submenu with the app's small icon (an app with a single action keeps it straight in the menu). The same action registered for several file managers shows once. It reads KDE/Dolphin service menus, Nemo actions, file-manager actions, Thunar custom actions and Nautilus/Nemo/Caja scripts, and only shows actions that fit the selected file types. |
| <img src="assets/readme/ic-acoes-rapidas.png" width="30" alt=""> | **Quick actions by app** | Groups the quick actions of each app in its own submenu, with the app's small icon, so the menu stays short. Off: every action goes straight in the menu, as “App — Action”. |
| <img src="assets/readme/ic-files-padrao.png" width="30" alt=""> | **Files everywhere** | Folders and *Show in folder* from any app (Chrome, Firefox, code editors, portals) open in Files, with all the tweaks. Other file managers you have installed are hidden from the launcher and from *Open with*, without uninstalling them; switch it off and they come back, with your previous default. |
| <img src="assets/readme/ic-barras-largas.png" width="30" alt=""> | **Wide scroll bars on hover** | Files' thin scroll bars grow wider when the mouse is over them or while dragging, so they are easy to grab with the mouse. |
| <img src="assets/readme/ic-nomes-pastas.png" width="30" alt=""> | **Folder names in your language** | With Files in Portuguese, the standard folders (Music, Pictures, Projects, Videos...) show their translated names in the sidebar, path bar, list and tabs. Only the display changes: the folders keep their names and icons on disk. |
| <img src="assets/readme/ic-seletor-completo.png" width="30" alt=""> | **Full Files when saving and opening** | The save and open windows of every app show Files as it is: color labels, filters by color in the sidebar, folder icons and the color, icon and permissions menus. Turn it off for a plain chooser. |
| <img src="assets/readme/ic-drive-sincronizacao.png" width="30" alt=""> | **GCP-Drive in Files** | In the GCP-Drive folders, each file and folder shows its sync state with the app's own icons: only in the cloud, on this computer, kept offline or syncing. Deleting there works and sends items to Google Drive's trash, where they can be restored for 30 days. |
| <img src="assets/readme/ic-lixeira.png" width="30" alt=""> | **Mounted drives** | On drives without a trash (cloud drives mounted with FUSE, network shares), *Delete* asks once and deletes for good instead of failing with "couldn't move to the trash". *Delete Permanently…* is always in the menu. |

<p><img src="assets/readme/h-janelas.png" height="38" alt="Windows"></p>

| | Feature | What it does |
|:-:|---|---|
| <img src="assets/readme/ic-foco-clique.png" width="30" alt=""> | **Click brings window to front** | Click anywhere on a window, on any monitor, and it takes focus and comes to the front at once, keeping its size and state. The mouse still reaches windows behind (scrolling, hover), so no window ever looks frozen, and focus stays put while the mouse just passes by. |
| <img src="assets/readme/ic-foco-passar.png" width="30" alt=""> | **Focus follows the mouse** | Optional: focus follows the mouse (with reduced sensitivity) instead of clicks. Off by default. |
| <img src="assets/readme/ic-alt-tab.png" width="30" alt=""> | **Alt+Tab by recent use** | Hold Alt and press Tab to go through your windows on every monitor (extended desktop), by recent use, including those behind a maximized window; release Alt to pick. A maximized window comes in front of the floating ones. A single press goes back to the previous window, and clicking a window starts a fresh sequence. |
| <img src="assets/readme/ic-alt-tab-mac.png" width="30" alt=""> | **⌘+Tab, like on a Mac** | Super+Tab does what Alt+Tab does. Workspaces stay on Super+1…9. |
| <img src="assets/readme/ic-janelas-livres.png" width="30" alt=""> | **Free floating windows** | On a workspace in floating mode, windows stay floating: they never fall back to scrolling or tiling. Drag a window to the left or right edge to fill half of the screen, to a corner for a quarter, or to the top to maximize; drag it away and it gets its size back. The tile button on the titlebar (and **Super+T**) opens **snap layouts** like on Windows 11: halves, thirds, quarters and more, with an animation, and the window stays floating. |
| <img src="assets/readme/ic-lembrar-tamanho.png" width="30" alt=""> | **Windows reopen as you left them** | Like on Windows: close a floating window and the next time that app opens, its window comes back with the same size and in the same place (maximized, if you closed it maximized). With several monitors, it opens on the monitor where you closed it, even if another one has the focus; if that monitor is gone, it opens on the current one, fitted to the screen. Several windows can stay maximized on the same workspace, like on Windows: switching back to one (click, Alt+Tab, dock) maximizes it again, and the restore button brings back its original size. Dialogs, file pickers and extra windows of an app that is already open open as usual. Sizes are kept in `~/.local/state/omarchy-tweaks/janelas.tsv`. |
| <img src="assets/readme/ic-wall-janelas.png" width="30" alt=""> | **Window wall in the plugin** | The *Open windows* tab shows every window on every monitor, minimized ones too, with live previews and × to close. |

<p><img src="assets/readme/h-dock.png" height="38" alt="Dock"></p>

| | Feature | What it does |
|:-:|---|---|
| <img src="assets/readme/ic-dock-contadores.png" width="30" alt=""> | **Window counters on the dock** | A small badge on each dock icon shows how many windows of that app are open. |
| <img src="assets/readme/ic-dock-previas.png" width="30" alt=""> | **Window previews on the dock** | Rest the mouse on a dock icon to see live previews of its open windows; click one to go to it. Both switches use the same dock, with the same look and behavior; when both are off, your previous dock comes back. |

<p><img src="assets/readme/h-dialogos.png" height="38" alt="Dialogs and alerts"></p>

| | Feature | What it does |
|:-:|---|---|
| <img src="assets/readme/ic-dialogos-proporcionais.png" width="30" alt=""> | **Right-sized alerts** | Alerts like "Save changes?" keep their own size, centered and focused, instead of opening as big as a file chooser. |
| <img src="assets/readme/ic-dialogos-tema.png" width="30" alt=""> | **Dialogs follow the theme** | GTK windows (alerts, choosers, permissions) follow the colors of the applied Omarchy theme, and update when you switch themes. |

<p><img src="assets/readme/h-cores.png" height="38" alt="Colors"></p>

| | Feature | What it does |
|:-:|---|---|
| <img src="assets/readme/ic-estudio-cores.png" width="30" alt=""> | **Color studio** | The *Colors* tab has these tools: **Pick from screen** (hyprpicker), an SV box with hue and alpha sliders, a HEX field, one-click copy in HEX, RGB, HSL, HSV, OKLCH and QML, white and black text contrast with WCAG grades, palettes computed in OKLCH (complementary, analogous, triadic, tetradic, split complementary, monochromatic, shades, interface), and named saved colors with a recent history. |

<p><img src="assets/readme/h-plugin.png" height="38" alt="Plugin"></p>

| | Feature | What it does |
|:-:|---|---|
| <img src="assets/readme/ic-atualizacoes.png" width="30" alt=""> | **Notify about updates** | Once a day, checks GitHub for a new version and shows a notification. The panel then shows an **Update** button: the new version is fetched straight from the immutable GitHub release's tagged commit (checked against the commit GitHub reports for that tag) and applied in place, without uninstalling; if anything fails, the previous version is put back. Turn this off and nothing is checked. |

<a id="install"></a>
<p><img src="assets/readme/h-instalar.png" height="44" alt="Install"></p>

### From the Omarchy plugin marketplace

Find **Omarchy Tweaks** at [plugins.omarchy.org](https://plugins.omarchy.org) and install it from there, or run:

```bash
omarchy plugin add https://github.com/cliqueprojeto/omarchy-tweaks --enable
```

The 󱧼 icon appears on the right of the bar. **On first open, the panel asks before touching your
system**: press **Install integrations** to enable the window, Files and launcher parts. Until you do,
the plugin changes nothing outside its own folder.

### With the installer

Download `omarchy-tweaks-<version>-instalador.run` from the
[Releases](https://github.com/cliqueprojeto/omarchy-tweaks/releases) page and run:

```bash
bash omarchy-tweaks-<version>-instalador.run
```

Running the installer counts as your confirmation. It copies the plugin, installs the integrations,
puts the icon on the bar and restarts the shell once.

After installing, close every Files window and open Files again so the file manager tweaks load.

<a id="update-and-remove"></a>
<p><img src="assets/readme/h-atualizar.png" height="44" alt="Update and remove"></p>

- **Update:** when a new version is out you get a notification; open the panel and press **Update**. *Check for updates*, at the bottom of the panel, looks for one right away. It works for both kinds of install (plugin marketplace and installer) and keeps your settings. From a terminal: `gcp-explorador atualizar`, or `omarchy plugin update albertini.omarchy-tweaks`.
- **Turn off:** *Setup › Plugins* › Omarchy Tweaks. Every feature switches off at once, and Hyprland, Files and the bar go back to their defaults.
- **Remove:** *Setup › Plugins* › Remove, or `bash omarchy-tweaks-<version>-instalador.run --remover`.
  - Removing takes out every integration listed below.
  - Your switch choices stay in `~/.local/state/omarchy-tweaks/` in case you come back.

<a id="what-it-changes-on-your-system"></a>
<p><img src="assets/readme/h-sistema.png" height="44" alt="What it changes on your system"></p>

Everything stays inside your home folder, and a backup with a `RESTAURAR.sh` restore script is taken
the first time, under `~/.local/state/omarchy-tweaks/backups/`.

| Where | What | Why |
|---|---|---|
| `~/.config/hypr/gcp-explorador.lua` and one `require` line at the end of `~/.config/hypr/bindings.lua` | Hyprland Lua module | Click focus, optional hover focus, Alt+Tab and right-sized alerts |
| `~/.config/hypr/gcp-explorador-recursos.lua` | Generated on/off flags | Read by the module above |
| `~/.local/lib/gcp-folio/` and `~/.config/omarchy/gcp-folio/bin/folio` | A small helper library built from source on your machine, plus a launcher | The Files tweaks. If Files changes in a way the tweaks don't fit, the original Files opens instead. |
| `~/.local/lib/gcp-explorador/`, `~/.local/bin/gcp-explorador` | Command-line helper | Applies the switches |
| `~/.config/systemd/user/gcp-explorador.{path,service}` | User unit | Follows enable, disable and remove of the plugin |
| `~/.config/systemd/user/gcp-explorador-atualizacoes.{timer,service}` | Daily user timer | Checks for a new version (only with *Notify about updates* on) |
| `~/.config/mimeapps.list` (the `inode/directory` line), `~/.local/share/dbus-1/services/org.freedesktop.FileManager1.service` and hidden copies of other file managers' entries in `~/.local/share/applications/` | Files as the only file manager | Folders and *Show in folder* open in Files. Switching it off restores your previous default. |
| `~/.local/share/folio/plugins/omarchy-tweaks-acoes/` | A Folio plugin, generated | The quick actions of your installed apps in the Files menu |
| `~/.local/share/applications/omarchy-tweaks.desktop` and the icon | Launcher entry | *Omarchy Tweaks* in the app launcher |
| `~/.config/omarchy/extensions/omarchy-menu.jsonc` | One menu entry | *Setup › Omarchy Tweaks* |
| `~/.config/gtk-3.0/` and `~/.config/gtk-4.0/`: `omarchy-tweaks.css`, one `@import` line in `gtk.css`, `settings.ini` | GTK theme generated from your Omarchy theme | Dialogs in your theme. Switching it off removes the `@import` line and the generated CSS. |
| `~/.config/omarchy/shell.json` (only while a dock switch is on) | Omarchy's dock is set aside and given back | Dock counters and previews |
| `~/.config/omarchy/hooks/theme-set.d/40-omarchy-tweaks-gtk` | Theme hook | Regenerates the GTK colors when you switch Omarchy themes |

**Privacy and safety:**
- The only network request is the update check: once a day it asks GitHub for the latest version of this plugin. Nothing about you or your files is sent, and turning off *Notify about updates* stops it.
- Updates are installed only when you press **Update**, and only from an immutable release of this repository: the updater clones the release tag with git and refuses it unless the commit matches the one GitHub's API reports for that tag. No separately built archive is executed.
- It doesn't use `sudo`.
- It doesn't read your files beyond what Files shows.

<a id="requirements"></a>
<p><img src="assets/readme/h-requisitos.png" height="44" alt="Requirements"></p>

- **Omarchy 4.6 or newer**, with the Quickshell shell and Hyprland 0.57+ (Lua config).
- **Needed:** `jq`, `python`, `lua` (for `luac`).
- **For the Files tweaks:** Omarchy's Files (Folio 0.8.x), `gcc` and `qt6-declarative`. The helper library is compiled locally from the sources in `sistema/folio-paineis/`.
- **Optional:** `hyprpicker` (pick from screen) and `wl-clipboard` (copy colors).

```bash
sudo pacman -S --needed jq python lua gcc qt6-declarative hyprpicker wl-clipboard
```

<a id="command-line"></a>
<p><img src="assets/readme/h-comandos.png" height="44" alt="Command line"></p>

```bash
omarchy-shell shell summon albertini.omarchy-tweaks   # open the panel on the focused monitor
omarchy-shell omarchy-tweaks recursos|janelas|cores   # open on a given tab
gcp-explorador estado                                 # list every feature and its state
gcp-explorador definir foco-passar off                # switch a feature from the terminal
gcp-explorador verificar                              # check the installation
gcp-explorador pastas                                 # which app opens folders and "Show in folder"
gcp-explorador atualizacoes verificar --forcar        # look for a new version now
gcp-explorador atualizar                              # install the new version
~/.local/lib/gcp-explorador/acoes-rapidas listar      # list the quick actions found
```

<a id="limits-and-notes"></a>
<p><img src="assets/readme/h-limites.png" height="44" alt="Limits and notes"></p>

- **Files tweaks:** they patch the QML of Files at launch. A new Files release whose layout doesn't match makes the tweaks step aside, and the original Files opens. Nothing breaks, and an update of the plugin catches up.
- **Languages:** the panel follows Omarchy's language (English and Portuguese included). The Files tweaks show Portuguese when Files runs in Portuguese, and English otherwise.
- **Unsandboxed code:** like every Omarchy plugin, it runs unsandboxed inside the shell. Read the code before installing; it's all here.

<a id="credits-and-license"></a>
<p><img src="assets/readme/h-creditos.png" height="44" alt="Credits and license"></p>

Developed by **[Bruno Albertini | Gestão Cultural Pro](https://github.com/cliqueprojeto/)**. Released under the
[MIT License](LICENSE). Free to use, share and change.

Bug reports and ideas: [open an issue](https://github.com/cliqueprojeto/omarchy-tweaks/issues).
