# myPanel

Version: 4.1.1

## Overview

myPanel is a lightweight macOS application built with SwiftUI designed to manage and access frequently used files and applications through a simple panel interface. Users can quickly select and open their frequently used files with a clean and intuitive UI.

## Features

- Quick file and application access panel (configurable 1-50 rows)
- Persistent storage of last opened files
- Support for both regular files and .app applications
- File/application icon display for each item
- Per-item clear button to remove a shortcut
- External drive detection and ejection
- Card-based shortcut tiles showing file name and parent directory
- Shortcut capacity meter with usage progress bar
- MINIMAX TokenPlan quota panel with remaining quota, progress bars and reset countdown
- Single-column / four-column layout picker with adaptive grid
- Hidden title bar window with content-based resizing
- Clean and intuitive user interface with consistent layout
- Version information display

## Changelog

### Version 4.1.1 (2026-12-10)

#### Bug Fixes
- Fixed the quota refresh timer stopping after the first cycle. `Timer.publish` was bound to the view and got reset on every re-render, so the 300-second refresh never fired again
- Refresh and countdown timers are now owned by `MMXQuotaStore` and started through `start()`, so they keep running independently of view updates
- Timers are invalidated in `stop()` when the panel disappears, avoiding duplicate refresh loops

#### Improvements
- Updated version number to 4.1.1

### Version 4.1.0 (2026-12-10)

#### New Features
- Added a MINIMAX TokenPlan quota panel (`MMXQuotaPanel.swift`) that reads live quota data through the `mmx quota` command
- Full quota card in the four-column layout: per-model remaining quota and weekly remaining quota with progress bars, the weekly period, a reset countdown and a manual refresh button
- Compact quota summary card in the single-column layout
- Remaining quota turns into a warning color once it drops below 20%
- Panel width adjusted from 412 to 500 points to fit the quota card

#### Improvements
- Quota data refreshes automatically every 5 minutes, and the reset countdown updates every minute
- Node.js runtime is resolved automatically at launch so the `mmx quota` subprocess works when the app is started from Finder
- Updated version number to 4.1.0

### Version 4.0.1 (2026-12-04)

- Updated the app icon to a brushed-silver six-segment dial with a coral-orange active segment.
- Packaged the updated icon in sizes from 16 to 1024 pixels. The window header uses the same app icon.
- Updated version number to 4.0.1

### Version 4.0.0

#### New Features
- Complete UI redesign with a new design system in `PanelDesign.swift`: unified color palette (`PanelColors`), gradient backdrop (`PanelBackdrop`), icon buttons and control styles
- New hero header showing the app icon, the "文件与应用启动台" subtitle, and refined rounded typography
- Added shortcut capacity meter ("快捷位占用") displaying used/total slots with a gradient progress bar
- Shortcut entries are now card-style tiles showing the file name and its parent directory; unassigned slots render as dashed placeholders
- Layout switch replaced the toggle with an icon picker (single column / 2x2 grid), and row count uses a dedicated -/+ stepper
- External drive section redesigned into a card panel with a horizontally scrollable drive list and per-drive eject buttons
- Window now uses the hidden title bar style with content-based resizing (`.hiddenTitleBar` / `.contentMinSize`)
- Added `PanelWindowReader` to auto-fit the window width to the active layout while keeping it inside the screen's visible frame
- Added accessibility labels, values and header traits across the panel

#### Improvements
- Version label is now read from the bundle's `CFBundleShortVersionString` instead of being hardcoded in the view
- New application icon set (16 - 1024 px)
- Localized strings now use a unified `localized(_:fallback:)` helper with inline fallback text
- Updated version number to 4.0.0

### Version 3.2.0

#### Bug Fixes
- 修复首次运行/无旧配置时 `~/Library/Application Support/shylockwolf.myPanel/` 目录不存在导致配置文件无法写入的问题（选择后重启丢失）
- ConfigManager 现在在初始化阶段即确保配置目录存在
- saveConfig 增加双重目录创建保险（幂等 `createDirectory`）
- saveConfig 增加控制台打印，成功/失败路径可在 Xcode 控制台直接查看，便于排障

#### Improvements
- Updated version number to 3.2.0

### Version 3.1.3

#### Improvements
- Updated disk ejection success message from "磁盘已不存在" (Disk does not exist) to "磁盘已经顺利弹出" (Disk has been ejected successfully) for clearer user feedback
- Updated version number to 3.1.3
- Updated date to 2026-08

### Version 3.1.2

#### Improvements
- Moved config file from ~/Documents/myPanel.json to ~/Library/Application Support/shylockwolf.myPanel/myPanel.json
- Added automatic migration from old config locations
- Clean up old ~/Documents/myPanel.json after migration

#### Bug Fixes
- Updated version number to 3.1.2

### Version 3.1.1

#### Bug Fixes
- Fixed crash when loading config with different itemCount than default
- Fixed resizeArraysToTotal() to properly handle each array independently
- Fixed array size synchronization issues between selectedFiles, buttonLabels, and disabledButtons

#### Improvements
- Updated version number to 3.1.1

### Version 3.1.0

#### New Features
- Added large panel mode: switch between single-column and 4-column layout
- Added toggle switch for large panel mode with visual status feedback
- Each column maintains independent file configuration
- Switching between modes preserves all file selections
- Dynamic window resizing when switching modes

#### Improvements
- Updated version number to 3.1.0
- Updated creation date to 2026-07-19

### Version 3.0.3

#### Bug Fixes
- Fixed compilation errors with async/await syntax
- Fixed missing Combine import for ObservableObject

#### Improvements
- Updated version number to 3.0.3
- Improved external drive ejection progress window (now a separate floating window)
- Simplified ejection log display - only shows final results, not intermediate checks
- Added 1024x1024 app icon for macOS requirements

### Version 3.0.2

#### New Features
- Added refresh button for external drives
- Added visual feedback for eject button (turns yellow during ejection process)

#### Improvements
- Updated version number to 3.0.2
- Enhanced user experience with better visual feedback
- Improved external drive management interface

### Version 3.0.1

#### Bug Fixes
- Fixed false positive error alerts when disk ejection actually succeeds
- Improved disk ejection detection with 2-second polling interval (max 10 seconds timeout)
- Added special handling for OSStatus error -35 (No Such Volume) to recognize already-ejected disks
- Enhanced error logging with detailed attempt information

#### Improvements
- Updated version number to 3.0.1
- Improved user experience with immediate UI updates when disks are ejected
- Better timeout handling with clear error messages

### Version 3.0.0

#### New Features
- Added external drive detection and management
- Display all mounted external drives in a dedicated area
- One-click eject for all external drives
- Individual eject for each external drive
- Improved header layout with better version info positioning

#### Improvements
- Updated version number to 3.0.0
- Updated date to 2026-04

### Version 2.1.2

#### Bug Fixes
- Fixed crash issue during application startup
- Fixed index out of range error in loadConfig function
- Improved array size adjustment for buttonLabels and disabledButtons arrays
- Removed problematic adjustWindowSize function to avoid SwiftUI layout conflicts

### Version 2.1.1

#### New Features
- Added dynamic item count feature: users can now set the number of items (1-50) in the panel
- Changed reset button to show a dialog for setting item count instead of resetting the app
- Updated configuration model to store and load item count
- Improved backward compatibility with old configuration files

#### Improvements
- Updated version number to 2.1.1
- Updated creation date to 2026-02-25

### Version 2.0.1

#### New Features
- Updated version number to 2.0.1
- Updated creation date to 2026-01-15

### Version 2.0.0

#### New Features
- Changed button icon from "doc.circle.fill" to "play.circle" with blue color
- Simplified button click handling to directly open files
- Optimized button disabled logic using selectedFiles array

### Version 1.7

#### New Features
- Added individual clear button for each file item (X icon in red)
- Added file/application icon display between button and file name
- Updated application icon with new design

#### Improvements
- Optimized button size for better layout balance
- Unified element heights (32px) for consistent visual alignment
- Updated project documentation to reflect SwiftUI technology stack
- Unified version numbering across all files to 1.7
- Fixed inconsistency in element count (6 vs 9) in reset and load functions
- Updated creation date to 2026-01-07

### Version 1.6

#### New Features
- Added reset button for clearing all configuration and resetting application state
- Updated UI with version, author, and creation date information in the top-right corner

#### Bug Fixes
- Fixed unreachable catch block warning in file opening functionality
- Resolved compilation errors related to API usage

#### Improvements
- Optimized UI layout with better information organization
- Enhanced user interaction with confirmation dialog for reset action

### Version 1.5

#### New Features
- Enhanced UI with improved visual hierarchy
- Better error handling for file operations
- Improved configuration loading mechanism
- Added window state management (position and size)
- Theme customization support

#### Bug Fixes
- Fixed issue with configuration file loading
- Resolved file selection inconsistencies
- Addressed potential crashes during startup

#### Improvements
- Optimized application performance
- Refactored code structure for better maintainability
- Updated dependencies to latest stable versions
- Enhanced logging for easier debugging

### Version 1.0

- Initial release
- Basic file selection functionality
- Simple panel interface
- Configuration file support

## Installation

1. Clone the repository
2. Open `myPanel.xcodeproj` in Xcode
3. Build and run the application (⌘R)

To install it as a regular app, build the `Release` configuration and copy `myPanel.app` into `/Applications`.

## Usage

Launch the application and click a shortcut tile to assign a file or application to it. Click an assigned tile to open it. Each tile displays:
- The file/application icon
- The file name and its parent directory
- A clear button (trash icon) to remove the shortcut

Use the row stepper to set how many shortcut rows are shown (1-50), and the layout picker to switch between the single-column and four-column layouts. The panel remembers your shortcuts and layout automatically.

### MINIMAX quota panel

The header shows the remaining TokenPlan quota for each model. In the four-column layout it displays the remaining quota and weekly remaining quota with progress bars, the weekly period and a countdown to the next reset; in the single-column layout a compact summary is shown instead. Quota data is read from the `mmx quota` command, so the `mmx` CLI needs to be installed and on `PATH` (`~/.local/bin/mmx`, `/opt/homebrew/bin/mmx` or `/usr/local/bin/mmx`). When the command is unavailable the panel shows "配额不可用" instead of failing.

## Configuration

The application stores its configuration in `~/Library/Application Support/shylockwolf.myPanel/myPanel.json`, including:
- Shortcut paths for every slot
- Number of shortcut rows
- Current layout (single column or four columns)
- Last modified timestamps of the assigned files

Quota data is not persisted; it is fetched from `mmx quota` on launch and refreshed every 5 minutes.

Configurations created by older versions are migrated automatically on first launch.

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

MIT License