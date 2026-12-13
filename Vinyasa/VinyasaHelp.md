<!-- topic: quick-start | Quick Start | play.circle -->
# Quick Start

Vinyasa is a non-destructive macOS utility for organizing photos, videos, documents, and folders into clean date-based folder hierarchies. **Original files are never modified, moved, or deleted.**

1. **Add Sources (`Copy From`)**: Drag files, folders, or an SD card into the **Copy From** pane, click **Select…** (`⌘O`), or drop items directly onto the **Vinyasa** Dock icon (or use Finder's **Open With → Vinyasa**).
2. **Choose a Destination (`Organize Into`)**: Drag a destination folder into the **Organize Into** pane or click **Select…** (`⇧⌘O`). Vinyasa remembers your last destination folder across launches.
3. **Review Options (Optional)**: Check the **Date Folder** preview pill, pick an **If File Exists** conflict policy, toggle **EXIF & Video Dates**, or press `⌘,` to customize folder hierarchy and filter rules.
4. **Click Organize (`⌘R`)**: Vinyasa scans and copies items while showing live progress, then opens the **Copy Report** window when finished.

<!-- topic: main-window | Main Window | macwindow -->
# Main Window

## Copy From Pane
- Accepts **multiple files and folders** via drag-and-drop, **Select…** (`⌘O`), Dock drag-and-drop, or the **Recent** clock menu.
- Displays a count badge of queued source items, each with its native Finder icon, parent path, remove button, and right-click **Reveal in Finder** / **Remove** menu.
- Clicking **Clear** empties the source list without touching any files on disk.
- The **Recent** clock menu remembers up to **10** recently used source items across launches.

## Organize Into Pane
- Accepts a **single destination folder** via drag-and-drop, **Select…** (`⇧⌘O`), or the **Recent** clock menu.
- Displays the folder icon, abbreviated path, and a **Reveal in Finder** link.
- Automatically remembers your last destination folder and up to **10** recent destination folders using macOS URL bookmarks.

## Quick Options Strip & Footer
- **Date Folder Preview Pill**: Shows today's formatted relative folder path (e.g. `2026-12-12`). Click it to open **Settings** (`⌘,`).
- **Active Filter Rules Badge**: Appears whenever File Rules, Intact Folder Rules, or Hidden Item inclusion are enabled. Click it to edit rules in **Settings**.
- **If File Exists**: Quick menu for all 5 conflict resolution policies.
- **EXIF & Video Dates**: Toggles embedded image and video capture date extraction.
- **Action Footer**: Shows scanning/copy progress, **Last Report** (`⌘L`), and **Organize** (`⌘R`) / **Cancel** (`⌘.` or `Esc`).

<!-- topic: date-extraction | How Dates Are Determined | calendar.badge.clock -->
# How Dates Are Determined

When **EXIF & Video Dates** is enabled (the default), Vinyasa reads capture timestamps directly from file headers without decoding full pixel data.

## 1. Images (JPEG, TIFF, PNG, HEIC/HEIF, WebP, AVIF, Camera RAW)
Checked in priority order via `ImageIO`:

| Priority | Metadata Tag | Notes |
| --- | --- | --- |
| 1 | `EXIF DateTimeOriginal` | Preferred camera shutter timestamp; applies `OffsetTimeOriginal` if present |
| 2 | `EXIF DateTimeDigitized` | Applies `OffsetTimeDigitized` if present |
| 3 | `TIFF DateTime` | Applies `OffsetTime` if present |
| 4 | `IPTC DateCreated` (+ `TimeCreated`) | Supports `YYYYMMDD` / `HHMMSS±HHMM` |
| 5 | `PNG Creation Time` | Read from PNG metadata dictionary |

Supported extensions include `jpg`, `jpeg`, `tif`, `tiff`, `png`, `heic`, `heif`, `webp`, `avif`, `dng`, `cr2`, `cr3`, `nef`, `arw`, `raf`, `orf`, `rw2`, `pef`, `srw`, and more. Placeholder zeroed EXIF timestamps (`0000:00:00 00:00:00`) are automatically ignored.

## 2. Videos (QuickTime, MPEG-4, Camera Video Containers)
Checked in priority order via `AVFoundation`:

| Priority | Metadata Source | Notes |
| --- | --- | --- |
| 1 | `AVAsset.creationDate` | Standard container creation date |
| 2 | QuickTime Metadata Creation Date | `quickTimeMetadataCreationDate` |
| 3 | QuickTime User Data Creation Date | `quickTimeUserDataCreationDate` |
| 4 | Common Creation Date | `commonIdentifierCreationDate` |
| 5 | ISO User Data Date | `isoUserDataDate` |

Supported extensions include `mov`, `mp4`, `m4v`, `3gp`, `3g2`, `avi`, `mkv`, `mts`, `m2ts`, `mpg`, `mpeg`, and `wmv`. Unset QuickTime epoch dates (`1904-01-01 00:00:00 UTC`) are automatically ignored.

## 3. Fallback — File Modification Date
If an item has no valid embedded media date, is a generic document, has **EXIF & Video Dates** disabled, or is copied intact via **Folder Rules**, Vinyasa uses its filesystem modification date.

<!-- topic: organization | Folder Organization | folder.badge.gearshape -->
# Folder Organization Settings

Open **Vinyasa → Settings…** (`⌘,`) and select the **Organization** tab to configure folder nesting and naming. The live **Finder Preview** on the right sorts sample folders alphabetically (`A–Z`) just like macOS Finder.

## Single Level
One folder per day directly inside the destination:

| Format Option | Example (Oct 19, 2003) |
| --- | --- |
| ISO Hyphen (Default) | `2003-10-19` |
| ISO Underscore | `2003_10_19` |
| Compact Numeric | `20031019` |
| Abbreviated Month, Day, Year | `Oct 19, 2003` |
| Full Month, Day, Year | `October 19, 2003` |

## Two Levels (Year / Day)
Year folders containing one subfolder per day:

| Format Option | Example (Oct 19, 2003) |
| --- | --- |
| Month-Day Numeric | `2003/10-19` |
| ISO Date | `2003/2003-10-19` |
| Abbreviated Month & Day | `2003/Oct 19` |
| Full Month & Day | `2003/October 19` |
| Numeric Month & Abbreviated Name | `2003/10 - Oct 19` |

## Two Levels (Year / Month)
Year folders containing one subfolder per month:

| Format Option | Example (Oct 19, 2003) |
| --- | --- |
| Numeric Month | `2003/10` |
| Year-Month Numeric | `2003/2003-10` |
| Abbreviated Month | `2003/Oct` |
| Full Month | `2003/October` |
| Numeric & Full Month | `2003/10 - October` |

## Three Levels (Year / Month / Day)
Year folders → Month folders → Day folders:

| Level | Format Option | Example (Sun, Oct 19, 2003) |
| --- | --- | --- |
| Month | Numeric | `10` |
| Month | Abbreviated Name | `Oct` |
| Month | Full Name | `October` |
| Month | Numeric & Full Name | `10 - October` |
| Day | Numeric | `19` |
| Day | Numeric & Abbreviated Weekday | `19 - Sun` |
| Day | Numeric & Full Weekday | `19 - Sunday` |

<!-- topic: filter-rules | File & Folder Rules | line.3.horizontal.decrease.circle -->
# File & Folder Rules

## File Rules Tab
Control which individual files are copied or skipped during traversal:

| Mode | Behavior |
| --- | --- |
| Copy all files (Default) | Copies every discovered file regardless of filename. |
| Copy only matching files | Copies only files matching at least one pattern; others are logged as Skipped. |
| Copy all files except matching | Copies every file except those matching a pattern; matches are logged as Skipped. |
| Include hidden files and folders | Off by default so dot-files like `.DS_Store` are skipped. |

Use the built-in **Presets** menu (Photos, Videos, Sidecars, System Junk) and the live **Filename Tester** to verify your rules before copying.

## Folder Rules Tab
Normally Vinyasa walks inside every subfolder and organizes individual files by date. Any folder whose name matches a **Folder Rules** pattern is instead **copied intact as a single unit** using the folder's modification date, without filtering its contents.

Use built-in presets for Panorama & Burst folders (`/panorama\d+/`, `Burst_*`), macOS packages (`*.bundle`, `*.rtfd`, `*.xcodeproj`), or shoot folders (`Shoot_*`, `RAW_*`), and test folder names live in the tester.

## Pattern Syntax Reference
Patterns match against the item's filename or folder name (without parent path), **case-insensitively**:

| Syntax | Rule | Examples |
| --- | --- | --- |
| Wildcard | `*` matches 1+ characters; `?` matches exactly 1 character; other characters match literally. | `*.heic`, `IMG_????.jpg`, `Burst_*` |
| Regular Expression | Wrap in leading and trailing `/` slashes for an anchored, case-insensitive regex. | `/panorama\d+/`, `/raw_\d+\.(dng\|cr3)/` |

> **Tip**: Trailing characters after a closing `/` (such as `/foo/i`) are treated as literal wildcards rather than regex flags. Invalid regular expressions are highlighted inline as you type.

<!-- topic: conflicts | Conflict Resolution | doc.on.doc -->
# Conflict Resolution Policies

Choose how Vinyasa handles files or folders that already exist in the target date folder:

| Policy | Behavior | Report Tab |
| --- | --- | --- |
| Report Error (Default) | Never overwrites; logs the collision as an error and leaves the existing file untouched. | Errors |
| Skip Existing | Leaves the existing file untouched and logs the source item as skipped. | Skipped |
| Rename with Suffix | Keeps both files by appending ` (1)`, ` (2)`, etc. before the file extension. | Copied (Renamed) |
| Skip Identical, Otherwise Rename | Compares size and streaming SHA-256 digest. Skips byte-identical duplicates; renames differing files. | Skipped or Copied |
| Overwrite Existing | Replaces the existing destination item with the new copy. | Copied (Replaced) |

<!-- topic: report-window | Copy Report Window | doc.text.magnifyingglass -->
# Post-Copy Report Window

After every run completes (or is cancelled), Vinyasa opens a **Copy Report** window showing full details of what happened:

- **Summary Cards**: Clickable **Copied**, **Skipped**, and **Errors** cards with counts, run duration, and an **Open Destination** button.
- **Cancellation Banner**: Shown when a run was stopped early, confirming items already copied remain intact.
- **Segmented Tabs & Live Search**: Switch between **Copied**, **Skipped**, and **Errors** and filter rows instantly by filename, path, or reason.
  - **Copied**: Filename, Date Source badge (`EXIF`, `Video`, or `Modified`), Date Used, and Destination Folder.
  - **Skipped**: Filename, Skip Reason (filter rule, hidden item, symlink/alias, existing file, or identical duplicate), and source path.
  - **Errors**: Filename, Error Details, and source path.
- **Finder Context Menus**: Right-click any row to **Reveal Source in Finder** or **Reveal Destination in Finder**.

<!-- topic: shortcuts | Keyboard Shortcuts | keyboard -->
# Keyboard Shortcuts & Menu Bar

| Action | Shortcut | Location |
| --- | --- | --- |
| Select Copy From… | `⌘O` | File menu / Copy From pane |
| Select Organize Into… | `⇧⌘O` | File menu / Organize Into pane |
| Organize Now | `⌘R` or `Return` | File menu / Main Window footer |
| Cancel Organizing | `⌘.` or `Esc` | File menu / Main Window footer |
| Show Last Report | `⌘L` | File menu / Main Window footer |
| Open Settings | `⌘,` | Vinyasa menu / Date Folder pill |
| Vinyasa Help | `⌘?` | Help menu |

The **File** menu also includes **Recent Copy From** and **Recent Destinations** submenus for quick one-click access.

<!-- topic: safety | Safety & License | checkmark.shield -->
# Safety Guarantees & License

## Safety Guarantees
- **Non-Destructive**: Vinyasa only copies files and never modifies, moves, or deletes your originals.
- **Aliases & Symbolic Links**: Always skipped (even when hidden items are enabled) to prevent broken links or recursive directory loops.
- **Nested Destination Protection**: If **Organize Into** is inside a **Copy From** folder, Vinyasa automatically skips traversing the destination root so it never copies into itself.
- **App Sandbox Compatible**: Uses user-selected read/write file permissions with proper security-scoped resource handling.

## Copyright & License
Copyright © 2026 Nataraj Basappa.

Licensed under the Apache License, Version 2.0.
