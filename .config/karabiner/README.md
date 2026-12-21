# Karabiner Hyper Key Layer Map

Based on @maxstbr's Karabiner setup, I built a personal system optimized around mnemonic layers, window navigation, productivty workflows, and minimal hand movement.

The _Hyper Key_, or `Ctrl+Opt+Shift+Cmd`, acts as a universal layer key, unlocking submaps for:

- **V**im-style Movement
- **W**indow Control
- **O**pening Applications
- **B**rowser Sites
- **C**lipboard Actions
- **F**inder Actions
- **S**ystem Settings
- **R**un / Launcher Actions (Tinycast)

## Controls

# Hyper + V (Vim-style)

| Key      | Action                                    | Mapping     |
| -------- | ----------------------------------------- | ----------- |
| h        | Move Left                                 | ←           |
| j        | Move Down                                 | ↓           |
| k        | Move Up                                   | ↑           |
| l        | Move Right                                | →           |
| u        | Page Down                                 | PageDown    |
| i        | Page Up                                   | PageUp      |
| q        | Mouse Button 1  | Left Click  |
| e        | Mouse Button 2  | Right Click |
| b        | Move Word Left  | Opt+←       |
| m        | Move Word Right | Opt+→       |
| n        | Delete Word     | Opt+⌫       |
| spacebar | Tockpad Click   | Ctrl+Cmd+F1 |
| s        | Tockpad Scroll  | Ctrl+Cmd+F2 |
| f        | Tockpad Search  | Ctrl+Cmd+F3 |

# Hyper + B (Browser)

| Key | Destination        | URL                                     |
| --- | ------------------ | --------------------------------------- |
| x   | Open X (Twitter)   | https://x.com                           |
| y   | Open YouTube       | https://youtube.com                     |
| f   | Open Facebook      | https://facebook.com                    |
| g   | Open GitHub        | https://github.com                      |
| r   | Open Reddit        | https://reddit.com                      |
| c   | Open ChatGPT       | https://chatgpt.com                     |
| m   | Open Gmail         | https://mail.google.com/mail/u/0/#inbox |
| p   | Open Google Photos | https://photos.google.com/u/3/          |
| l   | Open LinkedIn      | https://linkedin.com                    |

# Hyper + O (Open)

| Key | Application | Function               |
| --- | ----------- | ---------------------- |
| w   | Bitwarden   | Open password manager  |
| b   | Firefox     | Launch Firefox browser |
| z   | Zen Browser | Launch Zen             |
| d   | Discord     | Launch Discord client  |
| t   | Ghostty     | Open terminal emulator |
| r   | Rex         | Launch Rex             |
| m   | Obsidian    | Launch knowledge base  |
| f   | Finder      | Open file manager      |
| n   | Things3     | Launch task manager    |
| p   | Skim        | Launch PDF viewer      |
| h   | Helium      | Launch Helium browser  |
| c   | Zed         | Launch code editor     |

# Hyper + W (Window)

| Key                 | Action               | Description                     |
| ------------------- | -------------------- | ------------------------------- |
| spacebar            | Mission Control      | Open macOS Mission Control      |
| y                   | Previous Display     | Move to previous monitor        |
| o                   | Next Display         | Move to next monitor            |
| k                   | Top Half             | Top half of screen              |
| j                   | Bottom Half          | Bottom half of screen           |
| h                   | Left Half            | Snap to left                    |
| l                   | Right Half           | Snap to right                   |
| f                   | Maximize             | Fullscreen window               |
| e                   | Top-Right Quarter    | Snap to top-right quarter       |
| q                   | Top-Left Quarter     | Snap to top-left quarter        |
| a                   | Bottom-Left Quarter  | Snap to bottom-left quarter     |
| d                   | Bottom-Right Quarter | Snap to bottom-right quarter    |
| s                   | Center               | Center window on screen         |
| x                   | Reasonable Size      | Resizes to ideal central bounds |
| p                   | Move Up              | Move window up                  |
| / (slash)           | Move Down            | Move window down                |
| . (period)          | Move Right           | Move window right               |
| , (comma)           | Move Left            | Move window left                |
| z                   | Bottom-Left Sixth    | Snap to bottom-left sixth       |
| c                   | Bottom-Right Sixth   | Snap to bottom-right sixth      |
| return_or_enter     | Almost Maximize      | Large but not full screen       |
| delete_or_backspace | Restore              | Undo size/location changes      |
| g                   | Make Larger          | Increase window size            |
| v                   | Make Smaller         | Decrease window size            |
| ; (semicolon)       | Hide Window          | Send Cmd+H to hide              |
| r                   | Previous Tab         | Ctrl+Shift+Tab                  |
| t                   | Next Tab             | Ctrl+Tab                        |
| u                   | Previous Tab         | Ctrl+Shift+Tab                  |
| i                   | Next Tab             | Ctrl+Tab                        |
| n                   | Next Window          | Cmd+Tilde (~)                   |
| b                   | Back Navigation      | Cmd+[                           |
| m                   | Forward Navigation   | Cmd+]                           |

# Hyper + C (Clipboard/CleanShot X)

| Key                 | Action                   | Mapping      |
| ------------------- | ------------------------ | ------------ |
| a                   | Screenshot (All-Purpose) | Ctrl+Cmd+F12 |
| w                   | Screenshot Area          | Ctrl+Cmd+F11 |
| e                   | Screenshot Window        | Ctrl+Cmd+F10 |
| q                   | Screenshot Screen        | Ctrl+Cmd+F9  |
| d                   | Scrollshot               | Ctrl+Cmd+F8  |
| s                   | OCR Text                 | Ctrl+Cmd+F7  |
| k                   | Open Clipboard           | Ctrl+Cmd+F6  |
| z                   | Close Overlays           | Ctrl+Cmd+F5  |
| delete_or_backspace | Clipboard History        | Ctrl+Cmd+F4  |

# Hyper + F (Finder / Tinycast)

| Key | Action             | Mapping      |
| --- | ------------------ | ------------ |
| p   | Copy Path          | Ctrl+Opt+⇧+P |
| o   | Open in Finder     | Ctrl+Opt+⇧+O |
| r   | Reveal Copied Path | Ctrl+Opt+⇧+R |

# Hyper + S (System)

| Key | Action                    | Mapping / Command                               |
| --- | ------------------------- | ----------------------------------------------- |
| u   | Volume Up                 | `volume_increment`                              |
| j   | Volume Down               | `volume_decrement`                              |
| i   | Brightness Up             | `display_brightness_increment`                  |
| k   | Brightness Down           | `display_brightness_decrement`                  |
| l   | Lock MacBook              | Cmd+Ctrl+Q                                      |
| n   | Open Notification Center  | `open_notification_center.sh`                   |
| m   | Dismiss Notifications     | `dismiss_notifications.applescript`             |
| p   | System Settings           | Open macOS System Settings                      |
| d   | Toggle DND                | F19 → macOS "Turn Do Not Disturb On/Off" hotkey |
| c   | Open Camera               | Tinycast: Open Camera                           |
| v   | Toggle Audio Hijack       | Opens it (Clean Mic auto-runs) or quits it      |
| a   | Toggle Awake              | Tinycast: Toggle Awake                          |
| h   | Hold Screen On            | Tinycast: Hold Screen On                        |
| x   | Screen Off                | Tinycast: Screen Off                            |
| r   | Recording Mode            | Hide or show the menu bar (toggle)              |
| q   | Hyperdash                 | `/opt/homebrew/bin/hs -c 'hyperdash.toggle()'`  |

# Hyper + R (Launcher / Tinycast)

| Key | Action       | Mapping      |
| --- | ------------ | ------------ |
| e   | Search Emoji | Ctrl+Opt+⇧+E |
