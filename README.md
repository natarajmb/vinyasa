# Vinyasa for macOS

A modern, non-destructive macOS utility for organizing photos, videos, documents, and folders into clean date-based folder hierarchies.

Drop files, folders, or an entire memory card into **Copy From**, choose an **Organize Into** destination, and Vinyasa copies every eligible item into dated subfolders using embedded EXIF (JPEG, TIFF, PNG, HEIC, Camera RAW) and video creation dates, falling back to file modification dates when needed. **Original files are never modified, moved, or deleted.**

> ![Vinyasa Main Window](docs/screenshots/01-main-window.png)

---

## Table of Contents

- [Quick Start](#quick-start)
- [Main Window](#main-window)
- [How Dates Are Determined](#how-dates-are-determined)
- [Settings Manual](#settings-manual)
  - [Organization Tab](#1-organization-tab)
  - [File Rules Tab](#2-file-rules-tab)
  - [Folder Rules Tab](#3-folder-rules-tab)
  - [Pattern Syntax Reference](#pattern-syntax-reference)
- [Conflict Resolution Policies](#conflict-resolution-policies)
- [Post-Copy Report Window](#post-copy-report-window)
- [Keyboard Shortcuts & Menu Bar](#keyboard-shortcuts--menu-bar)
- [Safety Guarantees](#safety-guarantees)
- [Project Architecture & Tests](#project-architecture--tests)
- [Screenshot Checklist](#screenshot-checklist)

---

## Quick Start

1. **Add Sources (`Copy From`)**: Drag files, folders, or an SD card into the **Copy From** pane, click **Select…** (`⌘O`), or drop items directly onto the **Vinyasa** Dock icon (or use Finder's **Open With → Vinyasa**).
2. **Choose a Destination (`Organize Into`)**: Drag a destination folder into the **Organize Into** pane or click **Select…** (`⇧⌘O`). Vinyasa remembers your last destination folder across launches.
3. **Review Options (Optional)**: Check the **Date Folder** preview, pick an **If File Exists** conflict policy, toggle **EXIF & Video Dates**, or press `⌘,` to customize folder hierarchy and filter rules.
4. **Click Organize (`⌘R`)**: Vinyasa scans and copies items while displaying live progress, then automatically opens the **Copy Report** window when finished.

---

## Main Window

> ![Organizing Progress](docs/screenshots/02-main-window-progress.png)
### Copy From Pane
- Accepts **multiple files and folders** via drag-and-drop, the **Select…** button (`⌘O`), Dock drag-and-drop, or the **Recent** clock menu.
- Shows a count badge of queued source items, each with its native Finder icon, parent path, remove button, and right-click **Reveal in Finder** / **Remove** menu.
- Clicking **Clear** empties the source list (without touching any files on disk).
- The **Recent** clock icon remembers up to **10** recently used source files and folders across launches.

### Organize Into Pane
- Accepts a **single destination folder** via drag-and-drop, **Select…** (`⇧⌘O`), or the **Recent** clock menu.
- Displays the folder icon, abbreviated path, and a **Reveal in Finder** link.
- Automatically remembers your last destination folder and up to **10** recent destination folders using macOS URL bookmarks.

### Quick Options Strip
- **Date Folder Preview Pill**: Shows today's formatted relative folder path (for example, `2026-12-12`). Click it to jump straight to **Settings (`⌘,`)**.
- **Active Filter Rules Badge**: Appears automatically whenever File Rules, Intact Folder Rules, or Hidden Item inclusion are active. Click it to edit rules in **Settings**.
- **If File Exists**: Quick picker for all 5 [Conflict Resolution Policies](#conflict-resolution-policies).
- **EXIF & Video Dates**: Toggles embedded image/video metadata date extraction on or off.

### Action Footer
- **Status / Progress Area**: Displays a scanning indicator, a determinate linear progress bar with current item name and count (`completed of total`), or a summary of the last run.
- **Last Report (`⌘L`)**: Reopens the most recent Copy Report window.
- **Organize (`⌘R`) / Cancel (`⌘.` or `Esc`)**: Starts or safely cancels an in-progress copy operation.

---

## How Dates Are Determined

When **EXIF & Video Dates** is enabled (the default), Vinyasa inspects file headers without decoding full pixel data:

### 1. Images (JPEG, TIFF, PNG, HEIC/HEIF, WebP, AVIF, and Camera RAW)
Checked in priority order via `ImageIO`:

| Priority | Metadata Tag | Notes |
| --- | --- | --- |
| 1 | `EXIF DateTimeOriginal` | Preferred camera shutter timestamp; applies `OffsetTimeOriginal` if present |
| 2 | `EXIF DateTimeDigitized` | Applies `OffsetTimeDigitized` if present |
| 3 | `TIFF DateTime` | Applies `OffsetTime` if present |
| 4 | `IPTC DateCreated` (+ `TimeCreated`) | Supports standard `YYYYMMDD` / `HHMMSS±HHMM` |
| 5 | `PNG Creation Time` | Read from PNG metadata dictionary |

Supported image and RAW extensions include:
`jpg`, `jpeg`, `jpe`, `tif`, `tiff`, `png`, `heic`, `heif`, `hif`, `webp`, `avif`, `dng`, `cr2`, `cr3`, `crw`, `nef`, `nrw`, `arw`, `srf`, `sr2`, `raf`, `orf`, `rw2`, `pef`, `srw`, `iiq`, `3fr`, `fff`, `erf`, `kdc`, `dcr`, `x3f`, `mrw`, `rwl`.

Zeroed or placeholder EXIF dates (such as `0000:00:00 00:00:00`) are automatically ignored.

### 2. Videos (QuickTime, MPEG-4, and Camera Video Containers)
Checked in priority order via `AVFoundation`:

| Priority | Metadata Source | Notes |
| --- | --- | --- |
| 1 | `AVAsset.creationDate` | Standard container creation date |
| 2 | QuickTime Metadata Creation Date | `quickTimeMetadataCreationDate` |
| 3 | QuickTime User Data Creation Date | `quickTimeUserDataCreationDate` |
| 4 | Common Creation Date | `commonIdentifierCreationDate` |
| 5 | ISO User Data Date | `isoUserDataDate` |

Supported video extensions include:
`mov`, `mp4`, `m4v`, `3gp`, `3g2`, `avi`, `mkv`, `mts`, `m2ts`, `mpg`, `mpeg`, `wmv`.

Unset QuickTime epoch dates (`1904-01-01 00:00:00 UTC`) are automatically ignored.

### 3. Fallback — File Modification Date
If a file has no valid embedded media date, is a generic document (PDF, text, archive, etc.), has **EXIF & Video Dates** disabled, or is a folder copied intact via **Folder Rules**, Vinyasa uses the item's filesystem modification date (`contentModificationDateKey`).

---

## Settings Manual

Open Settings at any time via **Vinyasa → Settings…** (`⌘,`) or by clicking the **Date Folder** preview pill in the main window. All settings persist automatically across app launches.

### 1. Organization Tab

> ![Settings Organization Tab](docs/screenshots/03-settings-organization.png)

Choose how deeply to nest dated folders and how each folder is named. The **Finder Preview** panel on the right updates live and sorts sample folders alphabetically (`A–Z`) exactly like macOS Finder, making it easy to verify chronological sort order before copying.

#### Hierarchy Levels & Folder Name Formats

**Single Level** — One folder per day directly inside the destination:

| Format Option | Example Output (Oct 19, 2003) |
| --- | --- |
| ISO Hyphen *(Default)* | `2003-10-19` |
| ISO Underscore | `2003_10_19` |
| Compact Numeric | `20031019` |
| Abbreviated Month, Day, Year | `Oct 19, 2003` |
| Full Month, Day, Year | `October 19, 2003` |

**Two Levels (Year / Day)** — Year folders containing one subfolder per day:

| Format Option | Example Output (Oct 19, 2003) |
| --- | --- |
| Month-Day Numeric | `2003/10-19` |
| ISO Date | `2003/2003-10-19` |
| Abbreviated Month & Day | `2003/Oct 19` |
| Full Month & Day | `2003/October 19` |
| Numeric Month & Abbreviated Name | `2003/10 - Oct 19` |

**Two Levels (Year / Month)** — Year folders containing one subfolder per month:

| Format Option | Example Output (Oct 19, 2003) |
| --- | --- |
| Numeric Month | `2003/10` |
| Year-Month Numeric | `2003/2003-10` |
| Abbreviated Month | `2003/Oct` |
| Full Month | `2003/October` |
| Numeric & Full Month | `2003/10 - October` |

**Three Levels (Year / Month / Day)** — Year folders → Month folders → Day folders:

| Level | Format Option | Example Output (Sun, Oct 19, 2003) |
| --- | --- | --- |
| Month Folder | Numeric | `10` |
| Month Folder | Abbreviated Name | `Oct` |
| Month Folder | Full Name | `October` |
| Month Folder | Numeric & Full Name | `10 - October` |
| Day Folder | Numeric | `19` |
| Day Folder | Numeric & Abbreviated Weekday | `19 - Sun` |
| Day Folder | Numeric & Full Weekday | `19 - Sunday` |

#### Additional Controls
- **Use embedded EXIF & video creation dates**: Synced with the main window checkbox.
- **If File Exists**: Synced with the main window conflict policy picker.
- **Reset Defaults**: Restores Single Level (`YYYY-MM-DD`), Report Error conflict handling, and EXIF & video date extraction.

---

### 2. File Rules Tab

> ![Settings File Rules Tab](docs/screenshots/04-settings-file-rules.png)

Control which individual files are copied or skipped during traversal:

| Option | Behavior |
| --- | --- |
| **Copy all files** *(Default)* | Copies every discovered file regardless of filename. |
| **Copy only matching files** | Copies a file only if its filename matches at least one pattern in the list; non-matching files are logged under **Skipped**. |
| **Copy all files except matching** | Copies every file except those matching a pattern in the list; matching files are logged under **Skipped**. |
| **Include hidden files and folders** | Off by default (dot-files like `.DS_Store` and hidden folders are skipped). Enable to include hidden items. |

#### Built-in File Presets
- **Photos (JPEG, HEIC, PNG, RAW)**: `*.jpg`, `*.jpeg`, `*.heic`, `*.png`, `*.dng`, `*.cr2`, `*.nef`, `*.arw`
- **Videos (MOV, MP4, M4V)**: `*.mov`, `*.mp4`, `*.m4v`
- **Sidecars & Metadata (AAE, XMP)**: `*.aae`, `*.xmp`
- **Common System Junk**: `.DS_Store`, `Thumbs.db`, `._*`

#### Interactive Filename Tester
Type any sample filename (such as `IMG_4021.HEIC` or `.DS_Store`) in the tester field to see immediately whether the current rules evaluate to **Will Copy**, **Will Skip**, or **Will Skip (Hidden)**.

---

### 3. Folder Rules Tab

> ![Settings Folder Rules Tab](docs/screenshots/05-settings-folder-rules.png)

Normally, Vinyasa walks recursively inside every source subfolder and organizes individual files by date.

If a folder's name matches any pattern in **Folder Rules**, Vinyasa instead **copies that entire folder intact as a single unit** into the date folder matching the **folder's modification date**, without filtering or unpacking its contents. This is ideal for macOS bundles, panorama sets, burst folders, or self-contained shoot directories.

#### Built-in Folder Presets
- **Panorama & Burst Folders**: `/panorama\d+/`, `Burst_*`
- **macOS Packages**: `*.bundle`, `*.rtfd`, `*.xcodeproj`
- **Intact Shoot Folders**: `Shoot_*`, `RAW_*`

#### Interactive Folder Name Tester
Type any sample folder name (such as `panorama04`) to see immediately whether Vinyasa will **Copy Intact** or **Traverse Contents**.

---

### Pattern Syntax Reference

Both **File Rules** and **Folder Rules** match against the item's filename or folder name (without parent directories), **case-insensitively**, and support two syntaxes:

| Syntax | Rule | Examples |
| --- | --- | --- |
| **Wildcard** | `*` matches **one or more** characters; `?` matches **exactly one** character; all other characters match literally. | `*.heic`, `IMG_????.jpg`, `Burst_*`, `.DS_Store` |
| **Regular Expression** | Wrap the pattern in leading and trailing `/` slashes to compile as an **anchored**, case-insensitive regular expression. | `/panorama\d+/`, `/raw_\d+\.(dng\|cr3)/` |

> **Note**: Patterns with trailing characters after the closing `/` (such as `/foo/i`) are treated as literal wildcards rather than regex flags. The editor validates every pattern live and flags invalid regular expressions before you run.

---

## Conflict Resolution Policies

Choose what happens when a destination date folder already contains a file or folder with the same name:

| Policy | Behavior | Report Tab |
| --- | --- | --- |
| **Report Error (Default)** | Never overwrites; logs the collision as an error and leaves the existing file untouched. | **Errors** |
| **Skip Existing** | Leaves the existing destination item untouched and logs the source item as skipped. | **Skipped** |
| **Rename with Suffix** | Keeps both items by appending ` (1)`, ` (2)`, etc. before the file extension (e.g., `IMG_1234 (1).HEIC`). | **Copied** *(marked Renamed)* |
| **Skip Identical, Otherwise Rename** | Compares file size and streaming **SHA-256** digest against existing files. Skips byte-identical duplicates; renames differing files with a numeric suffix. | **Skipped** *(Identical)* or **Copied** *(Renamed)* |
| **Overwrite Existing** | Safely replaces the existing destination item with the new copy. | **Copied** *(marked Replaced)* |

---

## Post-Copy Report Window

> ![Copy Report Window](docs/screenshots/06-report-window.png)

After every run completes (or is cancelled), Vinyasa opens a dedicated **Copy Report** window:

- **Summary Metric Cards**: Clickable **Copied**, **Skipped**, and **Errors** cards showing exact counts and run duration, plus an **Open Destination** button.
- **Cancellation Banner**: Appears if the run was stopped early, confirming all items copied prior to cancellation remain intact.
- **Segmented Tabs & Live Search**: Switch between **Copied**, **Skipped**, and **Errors** and filter any table instantly by filename, path, or reason.
  - **Copied Table**: Filename (with folder icon for intact folders and `Renamed` / `Replaced` indicators), **Date Source** badge (`EXIF`, `Video`, or `Modified`), formatted **Date Used**, and relative **Destination Folder**.
  - **Skipped Table**: Filename, **Reason** (`Excluded by file filter rules`, `Hidden file or folder`, `Alias or symbolic link`, `File already exists`, or `Identical duplicate`), and source path.
  - **Errors Table**: Filename, **Error Details**, and source path.
- **Context Menus**: Right-click any row to **Reveal Source in Finder** or **Reveal Destination in Finder**.

---

## Keyboard Shortcuts & Menu Bar

| Action | Shortcut | Location |
| --- | --- | --- |
| Select Copy From… | `⌘O` | File menu / Copy From pane |
| Select Organize Into… | `⇧⌘O` | File menu / Organize Into pane |
| Organize Now | `⌘R` or `Return` | File menu / Main Window footer |
| Cancel Organizing | `⌘.` or `Esc` | File menu / Main Window footer |
| Show Last Report | `⌘L` | File menu / Main Window footer |
| Open Settings | `⌘,` | Vinyasa menu / Date Folder pill |

Additional **File** menu submenus provide quick access to **Recent Copy From** and **Recent Destinations** (including one-click clearing).

---

## Safety Guarantees

- **Non-Destructive by Design**: Vinyasa only copies files and never modifies, moves, or deletes source items.
- **Aliases & Symbolic Links**: Always skipped (even when hidden items are enabled) to avoid broken links or infinite directory loops.
- **Nested Destination Protection**: If the **Organize Into** folder resides inside a **Copy From** folder, Vinyasa automatically skips traversing the destination root so it never copies into itself.
- **App Sandbox Compatible**: Uses read/write user-selected file access and properly manages security-scoped URL access during copy runs.

---

## Project Architecture & Tests

| Target | Responsibility |
| --- | --- |
| `VinyasaEngine` (`VinyasaEngine.framework`) | Core Swift 6 actor-isolated organizing engine (`OrganizerEngine`, `FileDateExtractor`, `DatePathFormatter`, `PatternMatcher`, `VinyasaModels`) |
| `Vinyasa` (`Vinyasa.app`) | SwiftUI macOS interface (`ContentView`, `SettingsView`, `ReportWindowView`, `DropWellView`, `PatternListEditor`, `VinyasaViewModel`, `LocationBookmarkStore`) |
| `VinyasaTests` (`VinyasaTests.xctest`) | 26 Swift Testing unit tests covering folder formatting, Finder preview sorting, wildcards & regexes, JPEG/HEIC/RAW EXIF + video date extraction, intact folder copying, and all 5 conflict policies |

To run the unit test suite in Xcode, select the **VinyasaTests** scheme and press `⌘U`.

---
## License & Credits

Licensed under the [Apache License 2.0](LICENSE).

Copyright © 2026 Nataraj Basappa.
