# blink-css-vars.nvim

[简体中文](README.zh-CN.md)

Project-wide CSS variable completion for [blink.cmp](https://github.com/Saghen/blink.cmp) on Neovim 0.10+. The source indexes declarations across files and completes them where they are used. It also supports SCSS/Sass and Less variables. blink.cmp is the only direct runtime dependency; blink.cmp v2 also requires blink.lib.

## Install

Register the source as a dependency of blink.cmp (example for lazy.nvim):

```lua
{
  'saghen/blink.cmp',
  dependencies = {
    'saghen/blink.lib', -- required by blink.cmp v2
    'aevre/blink-css-vars.nvim',
  },
  opts = {
    sources = {
      default = { 'lsp', 'path', 'snippets', 'buffer', 'css_vars' },
      providers = {
        css_vars = {
          name = 'CSS variables',
          module = 'blink-css-vars.blink',
          opts = {},
        },
      },
    },
  },
}
```

The source initializes automatically on first use. No separate `setup()` call is needed for the defaults.

## Completion

- **Stylesheets:** CSS, SCSS, Sass, Less, Stylus, and Vue `<style>` blocks complete `--name` in `color: var(`.
- **Inline styles:** HTML/templates and Vue `<template>` complete `--name` in `<div style="color: var(`.
- **Scripts:** Quoted JS/TS/JSX/TSX/Vue strings complete `--name` in `const color = 'var(`; `getPropertyValue('--` and `setProperty('--` are also supported.
- **Preprocessor variables:** SCSS/Sass completes `$name`; Less completes `@name`.

Typing `var(` in a supported context triggers completion without typing `--` first. Accepting `--accent` inserts only the property name; you can then close the expression as `var(--accent)`. Other syntax contexts return no candidates.

Stylus assignments are indexed but not suggested where a use cannot be identified reliably. CSS custom properties and preprocessor variables are kept separate.

## Configure

To change the defaults, call `setup()` before blink.cmp initializes:

```lua
require('blink-css-vars').setup({
  max_files = 10000,       -- maximum indexed files per project root
  max_file_size = 1048576, -- skip larger files (bytes)
  debounce_ms = 150,      -- unsaved buffer change delay
  gitignore = true,       -- use Git ignore rules in Git repositories
  color_preview = true,   -- include color metadata for resolvable values
})
```

Calling `setup()` again disposes the old indexes and listeners. `require('blink-css-vars').stop()` releases timers, watchers and autocmds. The plugin does not scan files at startup.

## Color previews

With `color_preview = true`, the source provides color metadata for:

- Hex colors and `rgb()`/`rgba()` values, including space-separated channels and `/` alpha.
- Resolvable `var(--name[, fallback])` chains.

Ambiguous, cyclic, and non-color values retain their usual icons. Documentation shows the full value and source path, highlighting each resolvable color or reference separately. Alpha remains in the value; swatches show RGB without assuming a page background.

To display swatches in blink.cmp's menu, configure its `kind_icon` draw component to return `■` when `ctx.item.data.css_var_color` exists. Use `require('blink-css-vars.color').highlight(ctx)` for the highlight group. The swatch highlight takes priority over the selected row.

Set `color_preview = false` to disable color metadata without affecting completion.

## Indexing and updates

The project root is the nearest directory containing `package.json`, `pnpm-workspace.yaml`, `yarn.lock`, `vite.config.ts`, or `.git`. Monorepo packages are isolated: declarations outside that root are not indexed by default.

The first completion in a recognized context starts an asynchronous, batched scan. Each root shares one index and one listener per scanned directory. Duplicate names appear once, with a deterministic value and source path in documentation.

Updates come from directory events and open buffers:

- Directory events discover new directories, update files, and remove deleted or renamed entries.
- `TextChanged`/`TextChangedI` update unsaved buffers after a debounce; `BufWritePost` also refreshes open buffers. File event delivery depends on the platform.

`node_modules`, `.git`, `dist`, `build`, `coverage`, and `.next` are always skipped, along with files exceeding the size or count limits.

With `gitignore = true`, Git repositories also use Git's ignore rules: nested `.gitignore`, `.git/info/exclude`, and global excludes. Changes to `.gitignore` trigger a rescan. Non-Git projects work without Git; if Git is unavailable on `PATH`, scanning falls back to the built-in ignored-directory list. Setting `gitignore = false` includes Git-ignored files but still skips built-in excluded directories.

## Syntax limits

Definitions are recognized at the start of a CSS declaration (also after `{` or `;`), in Vue/HTML `<style>` blocks, and at the start of Sass/Less/Stylus variable lines. Multiline `var(...)` values are kept intact in documentation. Block comments and stylesheet line comments are masked.

Completion has these limits:

- HTML/template completion is limited to inline `style="..."`; JS/TS `var()` must be in a quoted string.
- Vue SFC section detection looks back 300 lines. Move very large blocks into stylesheet files.
- CSS-in-JS ASTs, template-string interpolation, `@use` scope resolution, imported Vue styles, embedded template languages, and dynamic property names are not parsed.

## Development

Run `make fmt` to format Lua, then `make check` for Stylua, Selene, headless parser/context/index/Git ignore/file event/source/performance tests, health checks, and `git diff --check`. Development requires Stylua and Selene; tests require Neovim and Git for the Git ignore cases. For UI placement and documentation rendering, also check the menu manually in Insert mode.
