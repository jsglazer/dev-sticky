# dev-sticky

[![GitHub release](https://img.shields.io/github/v/release/jsglazer/dev-sticky?logo=github)](https://github.com/jsglazer/dev-sticky/releases) [![License](https://img.shields.io/badge/License-MIT-blue.svg)](https://github.com/jsglazer/dev-sticky/blob/main/LICENSE) [![Made with Claude](https://img.shields.io/badge/Made_with-Claude-D97756?logo=anthropic)](https://claude.ai) [![CI](https://github.com/jsglazer/dev-sticky/actions/workflows/ci.yml/badge.svg)](https://github.com/jsglazer/dev-sticky/actions/workflows/ci.yml) [![CodeQL](https://github.com/jsglazer/dev-sticky/actions/workflows/codeql.yml/badge.svg)](https://github.com/jsglazer/dev-sticky/actions/workflows/codeql.yml) [![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/jsglazer/dev-sticky/badge)](https://securityscorecards.dev/viewer/?uri=github.com/jsglazer/dev-sticky)

Markdown stickies with inline math for macOS, iPhone and iPad, synced through iCloud.

Each sticky is a small note you write in Markdown and edit in place, as in Obsidian's Live Preview: formatting and math render, and the source shows on the line or span you are editing. The look comes from CSS, either your shared [DevStyle](https://github.com/jsglazer/devstyle) profile or your own, with a global style and a style for each note.

## Features

- **Native on Mac, iPhone and iPad.** On the Mac, each note is its own window with its own size, position and colour. You can float a sticky on top, make it translucent, or collapse it to its title bar (press Escape, double-click the title bar, or choose Note ▸ Collapse / Expand). The background is your DevStyle profile's, and the note's colour is a dot in the title bar. A collapsed sticky stays on screen as a bar at its full width, and expanding it restores its saved size. On iPhone and iPad, notes are a colour-tinted list with the same editor.
- **Live Preview Markdown.** Headings, bold, italic, strikethrough, inline code, links, bullet and numbered lists, task checkboxes you can click, and blockquotes all render. Fenced code blocks are coloured with your DevStyle profile's syntax colours when the fence names a language, as in ```` ```r ````: R (also `{r}`), Stata, Python, SQL, LaTeX, JavaScript, TypeScript, CSS, HTML, JSON, YAML, TOML, XML, shell, Swift, C, C++, C#, Java, Kotlin, Go, Rust, Ruby, Julia and diff. Tables, HTML, images and `$$` display math stay as plain source.
- **Inline math** with KaTeX. Long formulas scroll within their own box instead of widening the sticky.
- **iCloud sync with offline editing.** Each note is a Markdown file in the app's iCloud container. An edit from another device merges into an open sticky on its own when it can. When it can't, the sticky asks whether to keep yours, theirs or both. Deleted notes go to the Trash on the Mac, or to a hidden `.Recently Deleted` folder (kept 30 days) on iOS.
- **CSS styling**, in this cascade order: the DevStyle profile (with "Follow shared style" on the Mac), including its active-line colour in the sticky you type in, then your global CSS, then each note's own CSS. The global style syncs to iPhone and iPad. A note's colour is available there as `--sticky-tint`, for example to tint the whole note: `html, body { background: color-mix(in srgb, var(--sticky-tint) 38%, var(--ds-editor-bg)); }`.
- **Extras on the Mac:** every sticky opens at launch; a Stickies menu lists all your notes; a menu-bar item with New Sticky, Show/Hide All and the note list; File ▸ New Sticky (⌘N); Window ▸ Show/Hide All Stickies (⇧⌘H); and a global New Sticky hotkey, **⌃⌥⌘N**, which works from any app and needs no Accessibility permission.

## The inline-math `$` rule

`$…$` is inline math only when all of these hold:

- The opening `$` is followed by a non-space character that is not a digit.
- The closing `$` follows a non-space character and is not followed by a digit.
- Both dollars are in the same paragraph. A formula may run over several lines, but a blank line ends it.

| You type | Result |
|---|---|
| `$x^2$` | math |
| `It cost $5 and $10` | plain text (an opening `$` followed by a digit) |
| `\$5` | a literal dollar sign |
| `$a$$b$` | two formulas, *a* and *b* |
| `$$x$$` | plain text (`$$` is always literal; there is no display math) |
| `$ x$`, `$x $` | plain text (a space inside a dollar) |
| `an $unclosed span` | plain text |

Inside math, `\$` is TeX's own dollar sign. Math inside inline code or fenced code is never rendered.

## Note files

A note is a `<UUID>.md` file. Its title is its first line. The colour, the note's CSS and the created date are stored in a YAML header that the editor never shows:

```markdown
---
color: yellow
created: 2026-12-09T11:23:00Z
css: |
  .cm-content { font-size: 16px; }
---
# Groceries
- [ ] milk
```

Window size, position, collapsed state, float-on-top and translucency belong to each Mac and are stored in `~/Library/Application Support/DevSticky/layout.json`. They are never written into a note. If the header can't be read, the note still opens and the header is kept as it is.

## Privacy

The editor page loads nothing from the network. A content blocker stops every http(s), ws(s) and ftp request, and a Content-Security-Policy allows only the app's bundled files and `data:` URLs. Raw HTML in a note is shown as text. In your CSS, `@import` and remote `url(…)` are removed before it reaches the page. Clicking a link opens it in your default browser.

## Building

Requirements: Xcode 16 or later (built with Xcode 27.2 and Swift 6.4.2), plus XcodeGen. Node is needed only to rebuild the editor bundle.

```sh
make test       # Swift tests (StickyCore, StickySession) and the editor's Node tests
make build      # macOS app and iOS simulator app, unsigned
make editor     # rebuild Sources/StickyApp/Resources/Editor from editor-src (committed output)
make project    # regenerate DevSticky.xcodeproj from project.yml
```

| Part | What it holds |
|---|---|
| `Sources/StickyCore` | Pure logic with no UI or I/O: note model, YAML header, three-way merge, window geometry, CSS cascade and sanitizer |
| `Sources/StickySession` | Foundation only: the coordinated file store, the per-note session (autosave, remote changes, conflicts), the layout store and style sync |
| `Sources/StickyApp` | The SwiftUI, AppKit/UIKit and WebKit shell for both platforms |
| `editor-src` | The CodeMirror 6 + KaTeX editor: pinned `package.json` and lockfile, an esbuild script, and `node:test` tests |

The storage, merge and conflict code is adapted from [DevNotes](https://github.com/jsglazer/DevNotes); each copied file names its source.

## License

MIT. See [LICENSE](LICENSE).
