<p align="center">
  <img src="https://raw.githubusercontent.com/ARAS-Workspace/phantom-archiver/press-kit/assets/phantom-archiver-app-icon.png" width="128" alt="Phantom-Archiver icon">
</p>

<p align="center">
  <a href="README.md">🇺🇸</a>&nbsp;&nbsp;<a href="README_TR.md">🇹🇷</a>
</p>

<h1 align="center">Phantom-Archiver</h1>

<p align="center">
  An archive viewer and creator for macOS. Opens, extracts and creates archives with 7-Zip, built into the app.<br>
  Finder-like browsing · Finder Quick Actions · encrypted and split archives · the formats 7-Zip reads
</p>

<p align="center">
  <img src="https://raw.githubusercontent.com/ARAS-Workspace/phantom-archiver/press-kit/assets/phantom-archiver-hero-en.png" alt="Phantom-Archiver's archive window, light and dark">
</p>

---

Phantom-Archiver shows an archive the way Finder shows a folder: its folders to go into, Back and Forward, a path bar, a preview panel, search and Quick Look, and items dragged out to Finder. Archives are opened, extracted, tested and created; an archive is never changed in place.

7-Zip is built into the app as a library through an FFI layer. Opening, extracting and creating archives needs no separate tool to download or install. Releases come signed with Developer ID and notarized by Apple. The update check follows this repository's releases.

Versions are `MAJOR.MINOR.PATCH`; what each release brings is in [CHANGELOG](CHANGELOG).

## Requirements

- macOS 15 (Sequoia) or later, Apple Silicon or Intel
- RARLAB's `rar` tool for creating RAR archives (see the tip below); opening and extracting RAR does not need it

## Installation

| Architecture                | File                                    |
|-----------------------------|-----------------------------------------|
| Apple Silicon (M1/M2/M3/M4) | `Phantom-Archiver-<version>-arm64.dmg`  |
| Intel                       | `Phantom-Archiver-<version>-x86_64.dmg` |

1. Download the DMG for your architecture from the [Releases](https://github.com/ARAS-Workspace/phantom-archiver/releases/latest) page
2. Drag **Phantom-Archiver** to the **Applications** folder
3. Open it once; the Finder Quick Actions are installed on first launch and you are asked which archive types Phantom-Archiver should open

> [!TIP]
> Opening, extracting and testing RAR archives needs nothing else; the 7-Zip inside the app does it. Creating a RAR archive needs RARLAB's paid "RAR for macOS" tool (there is a 40-day trial). Its licence does not allow bundling it, so Phantom-Archiver neither includes the tool nor downloads it.
>
> Download "RAR for macOS ARM" for Apple Silicon or "RAR for macOS x64" for Intel from [rarlab.com](https://www.rarlab.com/download.htm), then point *Settings… → RAR tool → Install RAR Tool…* at the file you downloaded. A `rar` in `/usr/local/bin/rar` or `/opt/homebrew/bin/rar` is found on its own.

## Languages

English and Turkish. Until a language is chosen in *Settings… → Language*, the app follows the system's preferred languages, and English is used for any other.

## Command-line modes

The Finder Quick Actions launch the app like this:

```bash
open -n -a /Applications/Phantom-Archiver.app --args --extract-here /path/archive.rar
```

| Flag                      | In Finder                           | Effect                                                                   |
|---------------------------|-------------------------------------|--------------------------------------------------------------------------|
| —                         | Open with Phantom-Archiver          | Opens the archive in a window                                            |
| `--extract-here`          | Phantom-Archiver: Extract Here      | Extracts next to the archive                                             |
| `--extract-folder`        | Phantom-Archiver: Extract to Folder | Extracts into a folder named after the archive                           |
| `--extract-to`            | Phantom-Archiver • Extract To…      | Asks for a destination folder once, then extracts                        |
| `--test`                  | Phantom-Archiver • Test             | Tests the archive and reports the result                                 |
| `--compress`              | Phantom-Archiver • Quick Compress   | Creates an archive in the default format from Settings, without a dialog |
| `--compress-dialog`       | Compress with Phantom-Archiver…     | Opens the Create Archive dialog                                          |
| `--set-default`           | —                                   | Makes Phantom-Archiver the default app for `.rar` files                  |
| `--install-quick-actions` | —                                   | (Re)installs the Finder Quick Actions                                    |

Several files can follow the flag. When every part of a multi-volume archive (`.part1.rar`, `.7z.001` …) is passed, the set is still processed once, starting from the first volume.

## Third-party software

- **7-Zip** © Igor Pavlov. GNU LGPL 2.1 or later; the RAR decoder files under the unRAR licence restriction, some files under BSD 3-clause, BSD 2-clause or in the public domain. It is linked into the app as a static library built in the [ARAS-Workspace/7zip-lib](https://github.com/ARAS-Workspace/7zip-lib) fork, where the library's source and build scripts are published; the library is a modified build, and the app bundle carries its licence as `7zip-license.txt`, the GNU LGPL 2.1 it refers to as `lgpl-2.1.txt`, and [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES), which says what was changed and where the source is. Details are in [Libraries/SevenZipKit/NOTICE](Libraries/SevenZipKit/NOTICE). See [7-zip.org](https://www.7-zip.org).
- **RAR / UNRAR** © Alexander Roshal, RARLAB. Phantom-Archiver does not include RARLAB's tools: RAR archives are read with 7-Zip's unRAR code, and creating RAR runs the `rar` the user installed. See [rarlab.com](https://www.rarlab.com).

Neither project is affiliated with Phantom-Archiver. "WinRAR" and "RAR" are trademarks of their owner.

## Author

**Rıza Emre ARAS** · [ARAS-Workspace](https://github.com/ARAS-Workspace)

## License

The Phantom-Archiver source code is released under the [MIT License](LICENSE).
