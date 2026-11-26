<h1 align="center"><img src="assets/icons/solis-readme-heading.svg" width="128" height="48" alt="Solis"></h1>

[![Core — Python 3.11+][badge-python]][tech-python]
[![Desktop — PySide6 + Qt Quick][badge-pyside6]][tech-pyside6]
[![UI — QML + JavaScript][badge-javascript]][tech-javascript]
[![Windows — Win32][badge-win32]][tech-win32]
[![Database — SQLite][badge-sqlite]][tech-sqlite]
[![Build — Nuitka][badge-nuitka]][tech-nuitka]
[![Toolchain — MSVC][badge-msvc]][tech-msvc]
[![Installer — Inno Setup][badge-inno]][tech-inno]

Solis is a local backup application for files and folders. It runs as a desktop app with a system tray scheduler on Windows and as a command-line tool on Linux.

## Features

- Schedule recurring backups or run them on demand.
- Copy missing files and files with a newer modification time.
- Exclude files and folders by name. On Windows, the task editor also suggests common exclusions, such as `node_modules` and `__pycache__`.
- Review backup history, warnings, and errors.
- Start Solis in the Windows system tray when you sign in.

## Getting started

### Windows

Download the installer from the repository’s **Releases** page when a Windows release is available. Open Solis, choose **New job**, select a source file or folder and an existing destination folder, and set a backup interval. Closing the window keeps the scheduler running in the system tray.

To run from source, use Python 3.11 or later with PySide6 Essentials installed.

```powershell
python main.py
```

The Windows interface starts in English by default. To switch to Polish, open **Settings** and select **Polski** under **Application language**. Solis remembers your choice.

### Linux

Use Python 3.11 or later. The command-line application uses the Python standard library.

```sh
python3 main.py --help
python3 main.py add "$HOME/Documents" /mnt/backups --name Documents --interval 60
python3 main.py list
python3 main.py run 1
python3 main.py watch
```

Create or mount the destination directory before adding the task. Replace `1` with the job ID shown by `list`. The interval is in minutes. Use `Ctrl+C` to stop the foreground scheduler.

## How backups work

For a new backup job, a source folder is copied into a folder with the same name at the destination. If the destination already has that name, Solis copies the contents directly into it. A single source file is copied directly into the destination folder.

Solis keeps destination files when they are deleted from the source. A successful copy replaces an older destination file. Backups use modification times to detect updates and do not keep previous versions, create snapshots, or verify file contents with checksums.

Jobs and run history are stored locally in `solis.db`. For storage paths, Windows build instructions, and details about exclusions, see the [Polish user and build guide](docs/user-guide.pl.md).

## License

Solis is free to use, including for personal and internal business use. The [Solis license](LICENSE) allows free redistribution and prohibits selling copies or charging for access to the software. Third-party components keep their own terms.

### Third-party licenses

The [Solis license](LICENSE) applies to material controlled by the Solis copyright holders. The following third-party components are distributed under their respective terms.

| Component | Use in Solis | License |
| --- | --- | --- |
| [Google Material Icons](https://github.com/google/material-design-icons) | Rounded icon outlines adapted for QML | [Apache License 2.0](solis/qml/LICENSE.material-icons.txt) |
| [Inter](https://github.com/rsms/inter) | Bundled font files by the Inter Project Authors | [SIL Open Font License 1.1](assets/fonts/inter/OFL.txt) |

#### Windows builds

Solis uses [Qt for Python (PySide6)](https://doc.qt.io/qtforpython-6/) and Qt Quick on Windows. A compiled Windows distribution can contain Qt modules, plugins, PySide6, and other runtime components. The applicable notices, licenses, and corresponding-source information depend on the files and versions included in that build. See [Qt's distribution requirements](https://www.qt.io/development/open-source-lgpl-obligations).

[badge-python]: https://img.shields.io/badge/Core-Python%203.11%2B-306998?style=flat&logo=python&logoColor=white&labelColor=4D4D4D
[tech-python]: https://www.python.org/
[badge-pyside6]: https://img.shields.io/badge/Desktop-PySide6%20%2B%20Qt%20Quick-2B8050?style=flat&logo=qt&logoColor=white&labelColor=4D4D4D
[tech-pyside6]: https://doc.qt.io/qtforpython-6/
[badge-javascript]: https://img.shields.io/badge/UI-QML%20%2B%20JavaScript-138175?style=flat&logo=javascript&logoColor=white&labelColor=4D4D4D
[tech-javascript]: https://developer.mozilla.org/en-US/docs/Web/JavaScript
[badge-win32]: https://img.shields.io/badge/Windows-Win32-1769AA?style=flat&logo=data%3Aimage%2Fsvg%2Bxml%3Bbase64%2CPHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAxNiAxNiI%2BPHBhdGggZmlsbD0iI2ZmZiIgZD0iTTAgMGg3djdIMHpNOSAwaDd2N0g5ek0wIDloN3Y3SDB6TTkgOWg3djdIOXoiLz48L3N2Zz4%3D&labelColor=4D4D4D
[tech-win32]: https://learn.microsoft.com/en-us/windows/win32/
[badge-sqlite]: https://img.shields.io/badge/Database-SQLite-305C7A?style=flat&logo=sqlite&logoColor=white&labelColor=4D4D4D
[tech-sqlite]: https://www.sqlite.org/
[badge-nuitka]: https://img.shields.io/badge/Build-Nuitka-AA592F?style=flat&logo=data%3Aimage%2Fpng%3Bbase64%2CiVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8%2F9hAAAACXBIWXMAAA9hAAAPYQGoP6dpAAABV0lEQVQ4jY2TsU4CQRCGvzkPAyQiBYUGE7DyCVQKYzTGN7KwIzyFtZWVnR2xoFQbaxoMkcSESEgMB8LtjAUcgeMgbrLZzfw73z%2FZ2ZVms3kD1IAssXH3PuF7aNyetDnKNxiEZb6GV5EcAFXfOZeYDBCqESqYhXgSIkxwzkVyFqj5zrnEZABstuh0Y2aLAICsHwvE8rcAUFsLYCMA8wBBVad2qS7l3ef%2FA4zU3BnA90bk0p1lQERPGh4GCK1%2BAeE08YwM2jUTsVV383jtHHPfPGCsstbEz2z%2FIKwCAM5KDdSd8%2FhRxFkyRB7qdTNWxcNcj0rpheB3h7fWxfoKnj73E%2F2v94RKCUTcSuuWAMX0iMUKeuMUQ%2FXmjwfYDLjMd5cCjX6B9iiD2bQ7SY9nCRAXo57rfytwzgUsfKYIYBpVsBEQeGZWVdVAVVFVZNYTm1%2BtEWmxGZhZ9Q%2BIG9h7nCshMgAAAABJRU5ErkJggg%3D%3D&labelColor=4D4D4D
[tech-nuitka]: https://nuitka.net/
[badge-msvc]: https://img.shields.io/badge/Toolchain-MSVC-674596?style=flat&logo=cplusplus&logoColor=white&labelColor=4D4D4D
[tech-msvc]: https://learn.microsoft.com/en-us/cpp/
[badge-inno]: https://img.shields.io/badge/Installer-Inno%20Setup-31558C?style=flat&logo=data%3Aimage%2Fpng%3Bbase64%2CiVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8%2F9hAAAACXBIWXMAAA9hAAAPYQGoP6dpAAAAEXRFWHRfcV9pY29PcmlnRGVwdGgANBP37ZUAAADSSURBVDiNjZNRDsQgCEQfm72X3Ay8GZ6M%2Fdja1VabncRECQwDncIG7p5PcPcE8rUjABCpiHA7I95PBD%2FUy9v2BIe0h%2BIZ0wjunmaGme3yb3hfu9ZaUdX%2FCXrXVXHEmqi1NhEIkIcSImIgCHbojc4drOY2c8wcVcXd1yOsghGBm%2BEYiVBKITMn6VuCXhytoaWc8V58WbC8rgkAMdy%2F7rvYD%2BQ4z06M1lCABKUsc5b%2FQt9%2BKeW8R2uTso6VlQHI%2FDk6ASl6iGaaR4acW6yTDZ%2FwtowPdxp92xfQDSIAAAAASUVORK5CYII%3D&labelColor=4D4D4D
[tech-inno]: https://jrsoftware.org/inno-setup
