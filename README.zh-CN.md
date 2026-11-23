# blink-css-vars.nvim

适用于 Neovim 0.10+ 的独立 blink.cmp CSS 变量补全 Source。直接运行依赖只有 blink.cmp；blink.cmp v2 还需要其自身依赖 blink.lib。插件跨文件索引样式声明，在 CSS、SCSS、Sass、Less、Stylus、Vue、HTML 和常见模板的 `var(--...)` 中补全，也支持 JS/TS/JSX/TSX/Vue script 的带引号字符串，以及 `getPropertyValue('--...')`、`setProperty('--...', ...)`。预处理器变量与 CSS 自定义属性分开：SCSS/Sass 中补全 `$name`，Less 中补全 `@name`；Stylus 赋值会被索引，但目前不会在无法可靠判定的引用上下文中提供补全。

## 安装

将本仓库作为 `saghen/blink.cmp` 的依赖，注册 Source：

```lua
{
  'saghen/blink.cmp',
  dependencies = {
    'saghen/blink.lib', -- blink.cmp v2 需要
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

Source 首次使用时会自动调用 `setup()`。在受支持的样式或字符串上下文中输入 `var(` 就会触发补全，不必先输入 `--`；接受候选只插入属性名，例如得到 `var(--accent`。无关语法位置不会提供候选。也可以在 blink.cmp 初始化前显式配置：

```lua
require('blink-css-vars').setup({
  max_files = 10000,      -- 每个项目根目录最多索引的文件数
  max_file_size = 1048576, -- 跳过更大的文件（字节）
  debounce_ms = 150,     -- 未保存缓冲区更新的防抖时间
  gitignore = true,      -- Git 仓库中遵守 Git 忽略规则
  color_preview = true,  -- 为可解析的十六进制及 rgb()/rgba() 颜色提供色块
})
```

`setup()` 可重复调用，旧索引和监听器会被释放；`require('blink-css-vars').stop()` 释放定时器、监听器与自动命令。受保护的 plugin 入口不会在启动时扫描。

## 索引和更新

项目根目录取最近的 `package.json`、`pnpm-workspace.yaml`、`yarn.lock`、`vite.config.ts` 或 `.git` 所在目录。monorepo 中的包彼此隔离，默认不索引包外变量。首次在匹配上下文中请求补全时，才异步、分批扫描文件；目录事件负责更新文件、发现新目录以及清理删除或重命名的条目。`TextChanged`/`TextChangedI` 防抖更新未保存的缓冲区。同名变量只显示一次，并在详情/文档中显示选定来源的值和路径。每个根目录共享一份索引，每个已扫描目录只建立一个监听器。默认跳过 `node_modules`、`.git`、`dist`、`build`、`coverage`、`.next`，以及超过大小和数量限制的文件。

`gitignore = true` 时，Git 仓库使用 Git 自身的忽略规则（包括嵌套 `.gitignore`、`.git/info/exclude` 和全局 excludes）；修改 `.gitignore` 会触发重新扫描。非 Git 项目不需要 Git；如果 Git 不在 `PATH`，扫描会退回内置的目录排除列表。关闭 `gitignore` 可索引原本被 Git 忽略的文件，但内置的生成目录仍会跳过。

## 颜色预览

对十六进制颜色、`rgb()`/`rgba()`（含空格分隔通道及 `/` 透明度）和可解析的 `var(--name[, fallback])` 引用链提供颜色元数据；循环引用、无法确定的动态表达式和非颜色变量保留普通图标。色块的高亮优先级高于菜单选中行，因此选中时不改变颜色；documentation 只显示一次完整声明值及来源路径，分别高亮其中可解析的引用和颜色字面量，不再让整个嵌套表达式共用一种背景，也不添加额外分割线。透明度保留在原始文本中；由于无法确定页面底色，色块只显示 RGB 通道，不做假定底色的混合。菜单色块需要 blink.cmp 的 `kind_icon` 绘制组件：当 `ctx.item.data.css_var_color` 存在时输出 `■`，并使用 `require('blink-css-vars.color').highlight(ctx)` 作为高亮组；本机 Neovim 配置已将这一逻辑接入现有的 `colorful-menu` 组件。`color_preview = false` 可禁用颜色元数据，不影响补全本身。

## 语法边界

CSS 声明在行首、`{` 或 `;` 之后识别，多行 `var(...)` 声明值在 documentation 中完整保留；Vue/HTML 从 `<style>` 区块提取；Sass/Less/Stylus 的变量赋值按各自语法解析。块注释和样式表行注释不会作为定义。CSS Custom Properties 是运行时属性，`$`、`@` 和 Stylus 赋值是构建时变量，不混入跨语言候选。当前不解析 CSS-in-JS AST、模板字符串插值、`@use` 作用域、Vue 导入的样式、嵌入式模板语言或动态属性名。HTML/模板仅在内联 `style="..."` 中提供补全；JS/TS 的 `var()` 需要位于带引号字符串中。Vue SFC 的区块判断查看最近 300 行，大区块建议拆分为独立样式文件。文件事件取决于平台，`BufWritePost` 也会刷新打开的缓冲区。

## 验证

开发时安装 Stylua 和 Selene，运行 `make fmt` 格式化 Lua，再运行 `make check`，包括格式检查、lint、解析/上下文/索引/Git 忽略/文件事件/Source/性能的 headless 测试、健康检查和 `git diff --check`。测试需要 Neovim，Git 忽略用例还需要 Git。建议另外在 Insert 模式中手动检查 blink.cmp 菜单位置、色块与文档窗口。
