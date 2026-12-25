# SD SSH Terminal & File Browser

Desktop SSH terminal and dual-pane SFTP file browser built with Flutter and Rust (`russh`, `russh-sftp`, `portable-pty`, `rusqlite`).

## Features

- **Multi-Tab SSH Terminal & Persistent Local Shell** powered by Rust (`russh` + `portable-pty`) and `xterm`.
- **Dual-Pane SFTP File Browser** with drag-and-drop file/folder transfers, resizable columns and splitters, remote context menu, and chmod/chown permissions editor.
- **Remote File Editing** with automatic SFTP upload on save.
- **OneKey Profiles** for reusable SSH credentials and Expect rules.
- **Encrypted SQLite Vault** (`Argon2id` + `AES-256-GCM`) with Master Password, Recovery Key, and auto-lock support.
- **Customizable Themes & Settings** (`Midnight Purple`, `Obsidian Black`, `Nord Dark`, `Dracula`, `Solarized Dark`, `Clean Light`).

## Development

```bash
flutter pub get
flutter run -d macos
```
