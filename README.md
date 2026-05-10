# Marky McMarkface

A native macOS Markdown editor and reader built with SwiftUI.

## Features

- **GitHub Flavored Markdown (GFM) Support**: Full support for GFM syntax including tables, task lists, strikethrough, and code blocks
- **Syntax Highlighting**: Real-time color-coding of Markdown elements in the editor (bold, italic, headings, code, links, and more)
- **Formatting Toolbar**: Quick-access buttons for common Markdown formatting (bold, italic, headings, code, links, lists)
- **Multiple View Modes**:
  - Editor Only: Focus on writing
  - Split View: Side-by-side editing and preview with synchronized scrolling
  - Preview Only: Read-only rendered view
- **File Organization**: Organize your documents into folders (one level deep)
- **Font Size Control**: Easily zoom in/out with keyboard shortcuts or toolbar controls
- **Dark/Light Mode**: Automatic theme adaptation based on system preferences
- **Auto-Save**: Documents are automatically saved as you type
- **Document Statistics**: Live word, character, and line counts
- **Document Sorting**: Sort by name, creation date, or modification date
- **Preference Persistence**: Font size, view mode, and sort order are remembered across sessions

## Requirements

- macOS 15.0 or later
- Xcode 26.2 or later (for building from source)

## Building from Source

1. Clone the repository:
   ```bash
   git clone https://github.com/yourusername/marky-mcmarkface.git
   cd marky-mcmarkface
   ```

2. Open the project in Xcode:
   ```bash
   open MarkyMcMarkface.xcodeproj
   ```

3. Build and run (⌘R)

Alternatively, build using Swift Package Manager:
```bash
swift build
```

## Keyboard Shortcuts

| Action | Shortcut |
|--------|----------|
| New Document | ⌘N |
| New Folder | ⇧⌘N |
| Save | ⌘S |
| Editor Only View | ⌘1 |
| Split View | ⌘2 |
| Preview Only View | ⌘3 |
| Increase Font Size | ⌘+ |
| Decrease Font Size | ⌘- |
| Reset Font Size | ⌘0 |

## File Storage

Documents are stored in:
```
~/Documents/Marky McMarkface/
```

Each document is saved as a standard `.md` file, so you can easily access and edit them with other applications.

## Dependencies

- [MarkdownUI](https://github.com/gonzalezreal/swift-markdown-ui) - For rendering Markdown content

## License

Copyright © 2026 H. Billes. All rights reserved.

This project is publicly visible for personal access and archival purposes only. No license is granted to use, copy, modify, distribute, sublicense, or create derivative works from this software, except as permitted by GitHub's Terms of Service for viewing and forking public repositories on GitHub.

## Acknowledgments

- Built with SwiftUI and AppKit
- Powered by the excellent MarkdownUI library
