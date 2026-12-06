# Third-party notices

Hexoterm is released under the MIT License (see `LICENSE`). It includes or derives from the following third-party work.

## SwiftTerm (terminal parser, emulator and renderer)

- Source: https://github.com/migueldeicaza/SwiftTerm, pinned to commit `37cc25eeb8f3a06a86b2f13179d3c570d61cf478` in `Package.swift`
- License: MIT

```
Copyright (c) 2019-2026 Miguel de Icaza (https://github.com/migueldeicaza)
Copyright (c) 2017-2019, The xterm.js authors (https://github.com/xtermjs/xterm.js)
Copyright (c) 2014-2016, SourceLair Private Company (https://www.sourcelair.com)
Copyright (c) 2012-2013, Christopher Jeffrey (https://github.com/chjj/)

Permission is hereby granted, free of charge, to any person obtaining
a copy of this software and associated documentation files (the
"Software"), to deal in the Software without restriction, including
without limitation the rights to use, copy, modify, merge, publish,
distribute, sublicense, and/or sell copies of the Software, and to
permit persons to whom the Software is furnished to do so, subject to
the following conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

## JetBrains Mono Nerd Font Mono (bundled font)

- Files: `Resources/Fonts/JetBrainsMonoNerdFontMono-{Regular,Bold,Italic,BoldItalic}.ttf`
- Source: Nerd Fonts release v3.5.1 (`JetBrainsMono.tar.xz`, SHA-256 `04d5e8f903693f9dd13e16f867e994834e681eb3c72c0d337a770dcda09010cf`)
- Base font: JetBrains Mono 2.304, SIL Open Font License 1.1. Full text: `Resources/Fonts/JetBrainsMono-OFL.txt`
- Patched icon glyphs come from several icon sets with their own licenses (MIT, Apache 2.0, CC BY 4.0, SIL OFL 1.1). The Nerd Fonts README lists them: `Resources/Fonts/NerdFonts-README.md`. That table marks the Font Logos set as "unlicensed"; projects that need strict license certainty can drop the bundled font and pick another with Settings > Font > Choose….

## Themes

Theme colors use the published values of these palettes:

- **Black** (default) is original to Hexoterm; its ANSI colors come from Tokyo Night, like Midnight.
- **Midnight**: Tokyo Night (https://github.com/enkia/tokyo-night-vscode-theme), MIT License, Copyright (c) 2018-present Enkia.
- **Mocha**: Catppuccin Mocha (https://github.com/catppuccin/catppuccin), MIT License, Copyright (c) 2021 Catppuccin.
- **Dracula**: Dracula Theme (https://github.com/dracula/dracula-theme), MIT License, Copyright (c) 2023 Dracula Theme.
- **Gruvbox**: gruvbox (https://github.com/morhetz/gruvbox), MIT/X11 License, Copyright (c) Pavel Pertsev.
- **Nord**: Nord (https://github.com/nordtheme/nord), MIT License, Copyright (c) 2016-present Sven Greb.

## Icons

The app icon is original and drawn in code by `scripts/make-icons.swift`.
