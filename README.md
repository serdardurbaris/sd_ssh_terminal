<div align="center">
  <img src="assets/logo.png" width="120" alt="SD SSH Terminal & File Browser" />
  <h1>SD SSH Terminal & File Browser</h1>
  <p>A fast, cross-platform desktop SSH2 terminal and dual-pane SFTP file browser powered by Flutter and Rust.</p>

  <p>
    <a href="https://github.com/serdardurbaris/sd_ssh_terminal/releases/latest">
      <img src="https://img.shields.io/github/v/release/serdardurbaris/sd_ssh_terminal?label=Release&color=6E56CF" alt="Latest Release" />
    </a>
    <img src="https://img.shields.io/badge/Flutter-Desktop-02569B?logo=flutter&logoColor=white" alt="Flutter Desktop" />
    <img src="https://img.shields.io/badge/Rust-russh%20%2B%20SFTP-000000?logo=rust&logoColor=white" alt="Rust" />
    <img src="https://img.shields.io/badge/Platform-macOS%20%7C%20Linux%20%7C%20Windows-6E56CF" alt="Platforms" />
    <img src="https://img.shields.io/badge/License-MIT-34D399" alt="MIT License" />
  </p>
</div>

---

## Screenshots

### SSH Session, Dual-Pane SFTP & Live System Monitor
![SSH Session & System Monitor](docs/screenshots/ssh_session_monitor.png)

### Workspace & Local Terminal
![Workspace & Local Terminal](docs/screenshots/workspace.png)

### Encrypted Vault Lock Screen
![Vault Lock Screen](docs/screenshots/vault_lock.png)

---

## Download

Pre-built binaries for **macOS**, **Linux**, and **Windows** are available on the [GitHub Releases](https://github.com/serdardurbaris/sd_ssh_terminal/releases/latest) page:

| Platform | Package |
| --- | --- |
| **macOS (Apple Silicon)** | `sd_ssh_terminal-macos-arm64.dmg` / `.zip` |
| **Linux (x64)** | `sd_ssh_terminal-linux-x64.deb` / `.rpm` / `.tar.gz` |
| **Windows (x64)** | `sd_ssh_terminal-windows-x64.zip` |

> **macOS note:** Since builds are not notarized yet, if macOS Gatekeeper blocks the app on first launch, run:
> `xattr -cr "/Applications/SD SSH Terminal & File Browser.app"`
>
> **Linux note:** Installing the `.deb` or `.rpm` package is recommended over `.tar.gz` so the desktop entry and taskbar/launcher icon are registered automatically.

---

## Features

### Terminal
- **Multi-Tab SSH2 Sessions**: Powered by `russh` (`ring` crypto backend) with Password, Private Key (`~/.ssh/...`), and Keyboard-Interactive authentication, keepalive, and live terminal resizing (`window_change`).
- **Persistent Local Shell**: Always-available bottom dock **Local Terminal** powered by `portable-pty` (`/bin/zsh`, `/bin/bash`, etc.).
- **Customizable `xterm` View**: Configurable font family, font size, scrollback buffer lines, and cursor style (`Block`, `Underline`, `Vertical Bar`).

### Dual-Pane SFTP File Browser
- **Side-by-Side Local & Remote Panes**: Draggable center splitter and resizable table columns (`Name`, `Size`, `Modified`, `Permissions`).
- **Drag & Drop Transfers**: Drag files or entire directories (recursive) between Local and Server panes, or drop directly onto target subfolders.
- **Remote Context Menu**: Refresh, Open, New Folder, Rename, Move To, Recursive Remove, Download, Copy Name/Path (to clipboard or directly to the active SSH terminal).
- **Properties & Permissions Editor**:
  - Reads `/etc/passwd` and `/etc/group` from the remote host to provide selectable **Owner** and **Group** dropdowns.
  - Bidirectional **User / Group / Others** (`R`, `W`, `X`, `UID`, `GID`, `Sticky`) checkboxes and **Octal** (`0644`, `0755`, etc.) input, with optional recursive apply.

### Remote File Editing
- **Open With Default Editor / Open With...**: Automatically detects installed editors (VS Code, Cursor, Zed, Sublime Text, TextEdit, etc.) and opens remote files locally.
- **Auto-Sync on Save**: Combines filesystem watching, atomic-save detection, content hashing, and debouncing to upload changes back to the server via SFTP as soon as you save.

### Encrypted Vault & Security
- **Zero-Knowledge SQLite Vault**: Stored locally using `rusqlite` (bundled) with `0600` file permissions on Unix.
- **Argon2id + AES-256-GCM**: Master Password is never stored on disk; keys are derived in memory via `Argon2id` and zeroized on lock.
- **Recovery Key (DEK/KEK)**: Generates a `SDSSH-XXXX-...` recovery key so you can recover your vault and set a new Master Password without losing saved servers or OneKey profiles.
- **Auto-Lock & Password Change**: Configurable inactivity auto-lock timer and atomic in-app Master Password rotation.

- **Live System Monitor (`htop`-style)**: Real-time right-side panel for active SSH sessions showing aggregate & per-core CPU graphs, RAM/Swap gauges, Network RX/TX charts, Disk usage, Load/Uptime, and Top Processes.

### OneKey Profiles, Themes & Localization
- **OneKey Manager**: Save reusable SSH credentials and Expect auto-response rules, and attach them to any server profile.
- **6 Built-In Themes**: `Midnight Purple`, `Obsidian Black`, `Nord Dark`, `Dracula`, `Solarized Dark`, and `Clean Light`, plus adjustable window opacity and hidden-file visibility.
- **Multi-Language UI**: Switch seamlessly between **English** and **Türkçe** in Settings.

---

## Architecture

| Layer | Technology | Responsibility |
| --- | --- | --- |
| **UI & Workspace** | Flutter Desktop, `xterm` | Multi-tab sessions, dual-pane file browser, settings, vault lock screen |
| **FFI Bridge** | `flutter_rust_bridge` | Zero-copy/async streaming between Dart and Rust |
| **SSH & SFTP** | `russh`, `russh-sftp`, `tokio` | SSH2 channels, PTY, SFTP directory/file/metadata operations |
| **Local PTY** | `portable-pty` | Cross-platform local shell sessions |
| **Encrypted Vault** | `rusqlite`, `argon2`, `aes-gcm`, `zeroize` | Master Password, Recovery Key, encrypted host/OneKey/settings storage |

**Vault Locations:**
- **macOS**: `~/Library/Application Support/sd_ssh_terminal/vault.db`
- **Linux**: `~/.local/share/sd_ssh_terminal/vault.db`
- **Windows**: `%APPDATA%\sd_ssh_terminal\vault.db`

---

## Getting Started

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (with desktop support enabled)
- [Rust toolchain](https://rustup.rs/) (`cargo`, `rustc`)

### Run & Build

```bash
flutter pub get

# macOS
flutter run -d macos
flutter build macos --release

# Linux
flutter run -d linux
flutter build linux --release

# Windows
flutter run -d windows
flutter build windows --release
```

---

## License

Released under the [MIT License](LICENSE).
