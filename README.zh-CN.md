# blink-css-vars.nvim

[English](README.md)

适用于 Neovim 0.10+ 的 [blink.cmp](https://github.com/Saghen/blink.cmp) 项目级 CSS 变量补全 Source。跨文件索引声明，并在引用处提供补全；也支持 SCSS/Sass 和 Less 变量。直接运行依赖只有 blink.cmp；blink.cmp v2 还需要 blink.lib。

## 安装

将插件作为 blink.cmp 的依赖并注册 Source（lazy.nvim 示例）：

```lua
{
  'saghen/blink.cmp',
  dependencies = {
    'saghen/blink.lib', -- blink.cmp v2 需要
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

Source 首次使用时会自动初始化。使用默认配置不需要另行调用 `setup()`。

## 补全范围

- **样式表：** CSS、SCSS、Sass、Less、Stylus 和 Vue `<style>` 中，`color: var(` 补全 `--name`。
- **内联样式：** HTML/模板及 Vue `<template>` 中，`<div style="color: var(` 补全 `--name`。
- **脚本：** JS/TS/JSX/TSX/Vue 的带引号字符串中，`const color = 'var(` 补全 `--name`；也支持 `getPropertyValue('--` 和 `setProperty('--`。
- **预处理器变量：** SCSS/Sass 补全 `$name`，Less 补全 `@name`。

在受支持的上下文中输入 `var(` 即可触发补全，不必先输入 `--`。接受 `--accent` 只插入属性名，之后可补上右括号，得到 `var(--accent)`。无关语法位置不提供候选。

Stylus 赋值会被索引，但无法可靠判定引用位置时不提供补全；CSS 自定义属性与预处理器变量不会混用。

## 配置

如需更改默认值，请在 blink.cmp 初始化前调用 `setup()`：

```lua
require('blink-css-vars').setup({
  max_files = 10000,       -- 每个项目根目录最多索引的文件数
  max_file_size = 1048576, -- 跳过更大的文件（字节）
  debounce_ms = 150,      -- 未保存缓冲区更新的防抖时间
  gitignore = true,       -- Git 仓库中使用 Git 忽略规则
  color_preview = true,   -- 为可解析的颜色提供元数据
})
```

再次调用 `setup()` 会释放旧索引和监听器；`require('blink-css-vars').stop()` 会释放定时器、监听器与自动命令。插件启动时不会扫描文件。

## 颜色预览

`color_preview = true` 时，以下值会提供颜色元数据：

- 十六进制颜色及 `rgb()`/`rgba()`，包括空格分隔通道和 `/` 透明度。
- 可解析的 `var(--name[, fallback])` 引用链。

循环引用、动态表达式及非颜色值仍显示普通图标。文档显示完整值和来源路径，分别高亮可解析的颜色及引用。透明度保留在原始值中；色块仅显示 RGB，不假定页面底色。

要在 blink.cmp 菜单中显示色块，让 `kind_icon` 绘制组件在 `ctx.item.data.css_var_color` 存在时返回 `■`，并用 `require('blink-css-vars.color').highlight(ctx)` 设置高亮组。色块高亮优先级高于选中行。

设置 `color_preview = false` 可关闭颜色元数据，不影响补全。

## 索引与更新

项目根目录取最近的 `package.json`、`pnpm-workspace.yaml`、`yarn.lock`、`vite.config.ts` 或 `.git` 所在目录。monorepo 中各包相互隔离，默认不索引最近项目根目录以外的声明。

首次在支持的上下文中请求补全时，才异步、分批扫描文件。每个根目录共享索引，每个已扫描目录只有一个监听器。同名变量仅显示一次，并在文档中给出确定的值和来源路径。

索引通过目录事件和打开的缓冲区更新：

- 目录事件负责发现新目录、更新文件、清理删除或重命名的条目。
- `TextChanged`/`TextChangedI` 防抖更新未保存的缓冲区；`BufWritePost` 也会刷新打开的缓冲区。文件事件是否及时送达取决于平台。

始终跳过 `node_modules`、`.git`、`dist`、`build`、`coverage`、`.next`，以及超出文件大小和数量限制的文件。

`gitignore = true` 时，Git 仓库还会遵守嵌套 `.gitignore`、`.git/info/exclude` 和全局排除规则；修改 `.gitignore` 会触发重新扫描。非 Git 项目无需 Git；如果 Git 不在 `PATH`，扫描会退回内置的目录排除列表。关闭 `gitignore` 可以索引被 Git 忽略的文件，但内置排除目录仍会跳过。

## 语法限制

CSS 声明在行首、`{` 或 `;` 之后识别；Vue/HTML 从 `<style>` 区块提取；Sass/Less/Stylus 的变量赋值按各自语法解析。文档保留多行 `var(...)` 声明值。块注释及样式表行注释不会作为定义。

补全范围有以下限制：

- HTML/模板仅支持内联 `style="..."`；JS/TS 的 `var()` 必须位于带引号字符串中。
- Vue SFC 区块判断只回看最近 300 行；大区块建议拆分为独立样式文件。
- 当前不解析 CSS-in-JS AST、模板字符串插值、`@use` 作用域、Vue 导入样式、嵌入式模板语言或动态属性名。

## 开发验证

运行 `make fmt` 格式化 Lua，再运行 `make check` 检查 Stylua、Selene、headless 测试、健康检查和 `git diff --check`。开发时需安装 Stylua 和 Selene；测试需要 Neovim，Git 忽略相关测试还需要 Git。建议在 Insert 模式中手动检查菜单位置、色块和文档窗口。
