# myPanel

**English** · [简体中文](README.zh-CN.md)

**Version 5.0.3 · Build 12**

myPanel is a SwiftUI app for macOS that combines a file and app launcher with a subscription quota and API balance dashboard.

## Install

1. Clone the repository and open `myPanel.xcodeproj` in Xcode.
2. Select the `myPanel` scheme and press ⌘R to build and run.
3. To install the app, build the Release configuration and copy `myPanel.app` into `/Applications`.

## Programs

Select **Programs** (程序) to open the launcher. Click an empty slot to assign a file or `.app` bundle. Click an assigned tile to open it or use the trash button to clear the shortcut. The tiles show the icon, file name, and parent folder.

Use the row stepper to show 1–50 rows and the layout picker to choose a single column or the adaptive four-column layout. The header shows how many slots are in use. The external drive panel supports refreshing the drive list and ejecting one or all drives.

## Quotas

Select **Quotas** (额度) to view the accounts. Use the gear beside each entry to set its display name and connection details.

| Entry | Source and settings | What you see |
| --- | --- | --- |
| Local Codex | Uses a ChatGPT session from local `codex login`. Set `CODEX_HOME` in the entry settings if you use a different login directory. | Remaining subscription quota, progress bars, and reset countdowns for the windows Codex reports. |
| Codex SSH | Uses the remote CLI’s saved ChatGPT session over passwordless SSH. The remote host needs `codex` on its CLI path. The default host is `apple@100.97.111.51`. The host, optional SSH private key path, and optional HTTP proxy on the remote host are editable. | The same subscription quota metrics as Local Codex. |
| MiniMax | Reads quota using the local `mmx quota show` command. Leave the Token Plan Key blank to use the local `mmx auth login`, or enter a Token Plan key for this entry. | Remaining quota, weekly quota, and reset countdown. |
| DeepSeek 1–3 | Paste a separate DeepSeek API key into each entry. All three display names are independently editable. | Total balance in the currency returned by DeepSeek. |

Local Codex and Codex SSH refresh only when you click their refresh button or the header’s **Refresh all quotas** button. Each Codex card shows when its displayed quota was last refreshed successfully. MiniMax and DeepSeek refresh when you open the dashboard and every five minutes while it is visible. Reset countdowns update every minute.

## Language and storage

- Use the **English / 中文** button in the top-right of the window to switch the launcher, dashboard, settings, and app messages. The app remembers the selection across restarts. System menus follow macOS language settings.
- Shortcut paths, row count, layout, and file modification timestamps are saved in `~/Library/Application Support/shylockwolf.myPanel/myPanel.json`. Older shortcut configurations migrate automatically on launch.
- The selected view and language, account names, and CLI connection settings are saved in macOS preferences.
- API keys entered into myPanel are stored in macOS Keychain under `shylockwolf.myPanel.quota`. The dashboard keeps quota and balance readings in memory.

## Changelog

### Version 5.0.3 · Build 12

- Added the time of the last successful refresh to each Codex card.

### Version 5.0.2 · Build 11

- Local Codex and Codex SSH now refresh only when you click a refresh button, even when the app opens directly to the quota dashboard.

### Version 5.0.1 · Build 10

- Added an optional remote HTTP proxy for the Codex SSH quota check. It applies only to the remote Codex process launched by myPanel.

### Version 5.0.0

- Added a dedicated quota view for local and SSH Codex subscriptions, MiniMax Token Plan and three DeepSeek balances.
- Moved the MiniMax quota card out of the program view. Quotas refresh while the quota view is open.
- Added a Chinese / English switch that updates the interface and saves the language selection.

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
- Fixed shortcut selections being lost after restart when the initial configuration directory `~/Library/Application Support/shylockwolf.myPanel/` did not exist.
- `ConfigManager` now creates the configuration directory during initialization.
- `saveConfig` also ensures the directory exists with an idempotent `createDirectory` call.
- Configuration save successes and failures, including the path, are logged in the Xcode console.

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

## Contributing

Pull requests are welcome. For changes to features, installation, or configuration, update this file and the [Chinese README](README.zh-CN.md) together.

## License

MIT License
