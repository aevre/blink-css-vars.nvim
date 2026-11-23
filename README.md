# blink-css-vars.nvim

A standalone project CSS variable source for Neovim 0.10+. The only runtime dependency is blink.cmp (and blink.cmp's own dependencies; v2 requires blink.lib). It indexes stylesheet declarations across files and completes them inside `var(--...)` in CSS, SCSS, Sass, Less, Stylus, Vue, HTML and common template files; quoted JS/TS/JSX/TSX/Vue script strings; and `getPropertyValue('--...')` / `setProperty('--...', ...)` calls. Preprocessor variables are separate: `$name` in SCSS/Sass, `@name` in Less; Stylus assignments are indexed but not suggested outside a reliably identifiable use context.

## Install

Add this repository as a dependency of `saghen/blink.cmp`, then register the source:

```lua
{
  'saghen/blink.cmp',
  dependencies = {
    'saghen/blink.lib', -- required by blink.cmp v2
    { dir = '/path/to/blink-css-vars.nvim' },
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

The Source calls `setup()` automatically on first use. Typing `var(` in a supported style or quoted-string context triggers completion immediately; `--` is not required. The source inserts only the property name, so accepting `--accent` produces `var(--accent`. Outside supported syntax contexts it returns no candidates. To configure it explicitly before blink.cmp initializes:

```lua
require('blink-css-vars').setup({
  max_files = 10000,       -- maximum indexed files per project root
  max_file_size = 1048576, -- skip larger files (bytes)
  debounce_ms = 150,      -- unsaved buffer change delay
  gitignore = true,       -- respect Git ignore rules (requires git in a Git worktree)
  color_preview = true,  -- swatches for resolvable hex and rgb()/rgba() colors
})
```

`setup()` can be called again; it disposes old indexes and listeners. `require('blink-css-vars').stop()` releases timers, watchers and autocmds. The guarded plugin bootstrap does not scan at startup.

## Scope and updates

The nearest directory containing `package.json`, `pnpm-workspace.yaml`, `yarn.lock`, `vite.config.ts` or `.git` is the project root. This keeps monorepo packages isolated; package-external tokens are not indexed by default. The first completion within a recognized context starts an asynchronous, batched filesystem scan. Directory events update individual files, discover new directories, and remove deleted or renamed entries. `TextChanged`/`TextChangedI` update unsaved buffers after a debounce. Duplicate names are shown once, with a deterministic source path and value in detail/documentation. Each project root has one shared index and one listener per scanned directory. `node_modules`, `.git`, `dist`, `build`, `coverage` and `.next` are skipped; large files and files beyond `max_files` are excluded. With `gitignore = true`, Git repositories use Git's own ignore rules (including nested `.gitignore`, `.git/info/exclude`, and global excludes); non-Git projects work without Git. Changes to `.gitignore` trigger a re-scan. Git must be on `PATH` for ignore filtering; otherwise scanning falls back to the built-in ignored-directory list. In your blink.cmp menu, add a `kind_icon` draw component that checks `ctx.item.data.css_var_color` and uses `require('blink-css-vars.color').highlight(ctx)` for its highlight group. The bundled Neovim configuration draws colored squares for hex, `rgb()`/`rgba()` (including space-separated channels and `/` alpha), and resolvable `var(--name[, fallback])` chains; ambiguous, cyclic, or non-color values retain normal icons. The swatch uses a highlight priority above the selected row. Documentation shows the full value once and highlights each resolvable reference or color literal on its own background, followed by the source path; no duplicate detail or separator is added. Alpha remains visible in the value, but the swatch shows RGB channels without compositing against an unknown page background.

## Syntax boundaries

Definitions are recognized at the beginning of a CSS declaration (also after `{` or `;`), in Vue/HTML `<style>` blocks, and at the start of Sass/Less/Stylus variable lines. Multi-line `var(...)` declaration values are kept intact in documentation. Block comments and stylesheet line comments are masked. CSS Custom Properties are runtime properties; `$`/`@`/Stylus assignments are build-time variables and are never mixed into the cross-language candidate list. No CSS-in-JS AST, template-string interpolation, `@use` scope resolution, Vue imported styles, embedded template language parser, or dynamic property-name inference is attempted. HTML/template completion is limited to inline `style="..."`; JS/TS `var()` requires a quoted string. Vue SFC section detection uses the last 300 lines; for very large blocks, split or move styles into stylesheet files. File system event delivery depends on the platform; `BufWritePost` also refreshes open buffers. Files above the size cap and ignored generated directories will not be indexed.

## Test

Run `make fmt` to format Lua and `make check` for Stylua formatting, Selene lint, headless parser/context/index/Git ignore/file event/Source/performance assertions, health, and `git diff --check`. Install Stylua and Selene for development; the tests themselves require Neovim and Git for the Git ignore cases. A manual Insert-mode smoke test with blink.cmp is recommended for UI placement and documentation rendering.
