# Marky McMarkface

A native macOS Markdown editor and reader built with SwiftUI.

## Features

- **GitHub Flavored Markdown (GFM) Support**: Full support for GFM syntax including tables, task lists, strikethrough, and code blocks
- **Syntax Highlighting**: Real-time color-coding of Markdown elements in the editor (bold, italic, headings, code, links, and more)
- **Formatting Toolbar**: Quick-access buttons for common Markdown formatting (bold, italic, headings, code, links, lists)
- **Multiple View Modes**:
  - Editor Only: Focus on writing
  - Split View: Side-by-side editing and preview, with optional synchronized scrolling
  - Preview Only: Read-only rendered view
- **Notebook Navigation**: All, Pinned, and Recently Opened views, plus collapsible notebooks and back/forward history
- **Quick Switcher**: Open notes with ⌘O; search titles, notebook names, and note content
- **File Organization**: Organize notes into notebooks backed by folders (one level deep)
- **Font Size Control**: Easily zoom in/out with keyboard shortcuts or toolbar controls
- **Dark/Light Mode**: Automatic theme adaptation based on system preferences
- **Auto-Save**: Documents are automatically saved as you type
- **Document Statistics**: Live word, character, and line counts
- **Document Sorting**: Natural alphabetical order (A–Z) by default; the labeled sidebar menu also offers newest-created and newest-modified order. Reading a note does not change its modification date.
- **Preference Persistence**: Pins, recently opened notes, collapsed notebooks, font size, view mode, and sort order are remembered across sessions

## Finding and Organizing Notes

Use **All** for the full library, **Pinned** for notes you keep close, and **Recent**
for recently opened notes. Pins and visits are saved separately from note content;
reading and navigating leave modification dates unchanged.

Press **⌘O** to open the quick switcher. Type a title, notebook name, or phrase;
use the arrow keys and Return to open a result, or Escape to cancel. Title matches
appear first. **⌘F** focuses the sidebar search, where content matches include a
short excerpt. Opening a switcher result clears sidebar filters and reveals its
notebook. Back and Forward revisit notes without losing pending edits.

Click a note's title in the breadcrumb bar to rename it. The pin button or **⇧⌘P**
keeps it in Pinned. Note context menus offer rename, move, and Reveal in Finder.
Create a notebook with **⇧⌘N**, then use its plus button to add notes. **⌘N** adds a
note to the current notebook; the plus beside **Unfiled notes** explicitly creates
one at the library root. Deleting a notebook keeps its notes in Unfiled notes.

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

## Testing and Safe Iteration

Run the unit and persistence regression tests with `swift test`, or use the shared
Xcode scheme's Test action (⌘U). Xcode's test host uses a temporary library; tests
also inject their own temporary directories and preference suites.

For manual testing alongside the normal app, create sample notes and build a
Debug app with a separate bundle identifier:

```bash
python3 Scripts/create-test-library.py
xcodebuild -project MarkyMcMarkface.xcodeproj -scheme MarkyMcMarkface \
  -configuration Debug -derivedDataPath build/testing \
  PRODUCT_BUNDLE_IDENTIFIER=com.local.MarkyMcMarkface.testing CODE_SIGN_IDENTITY=- build
open build/testing/Build/Products/Debug/MarkyMcMarkface.app
```

Debug builds whose bundle identifier ends in `.testing` use
`$TMPDIR/MarkyMcMarkface-Testing/` and a separate preferences suite. The fixture
script creates 23 notes, including a 1,191-line reference, and refuses to overwrite
an existing library. Debug builds can also use the `MARKY_TEST_LIBRARY` environment
variable to select a different test directory. Normal builds continue to use the
managed library described below. Each overridden test directory gets its own
preferences suite, keeping Xcode's test host separate from the interactive sample
notebook.

Pending edits are saved when switching notes, leaving the app, closing an editor
window, or quitting. If saving fails, the draft stays in memory and quitting is
canceled so the save can be retried. Switching notes resets the editor's undo
history, preventing an undo operation from changing a different note.

The first run of this update starts sorting at A–Z, replacing the old automatic
sort preference. Any choice made in the new sort menu is remembered afterward.

Split view's **Sync scrolling** button links scrolling in both directions and
remembers your choice. It starts off by default and can also be changed in Settings.
The panes follow matching proportions of their scrollable content; headings,
tables, code, and line wrapping can make corresponding source lines appear at
different heights. Turning sync on aligns the preview to the editor's position.
Resizing or changing fonts realigns the follower after layout settles.

Ordinary text edits refresh syntax highlighting only in the affected paragraphs.
Edits to code fences use a full refresh so subsequent lines keep the right styling.
The preview caches parsed Markdown and coalesces typing into updates after a short
120 ms pause. Autosave still uses the current text immediately, independently of
preview refreshes.

Iteration phases:

1. Stable note ordering, saving behavior, and isolated testing (implemented).
2. Editor performance and reliable optional synchronization of split-view scrolling (implemented).
3. Notebook navigation and visual polish, informed by Obsidian's organization and appearance (implemented).

## Keyboard Shortcuts

| Action | Shortcut |
|--------|----------|
| New Note | ⌘N |
| New Notebook | ⇧⌘N |
| Open a Note / Quick Switcher | ⌘O |
| Search Notes | ⌘F |
| Back / Forward | ⌘[ / ⌘] |
| Pin / Unpin Note | ⇧⌘P |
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
