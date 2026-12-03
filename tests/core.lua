local parser = require("blink-css-vars.parser")
local context = require("blink-css-vars.context")
local index = require("blink-css-vars.index")
local root = require("blink-css-vars.root")
local plugin = require("blink-css-vars")
local source = require("blink-css-vars.blink")
local color = require("blink-css-vars.color")
local uv = vim.uv

local function eq(a, b)
	assert(vim.deep_equal(a, b), vim.inspect(a) .. " ~= " .. vim.inspect(b))
end

local function wait(condition)
	assert(vim.wait(5000, condition, 10), "timed out")
end

local function file(path, text)
	vim.fn.writefile(vim.split(text, "\n", { plain = true }), path)
end

local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp .. "/src/nested", "p")
file(tmp .. "/package.json", "{}")
file(tmp .. "/src/nested/a.css", ":root { --accent: #fff; --shared: red; }")
local nested_value = "var(\n    --missing-color,\n    var(--alias-color, var(--accent))\n  )"
local nested_rgb =
	"var(\n  --tooltip-arrow-border-color,\n  var(--tooltip-border-color, var(--border-default))\n)"
file(
	tmp .. "/src/nested/aliases.css",
	":root { --arrow-border-color: " .. nested_value .. "; --alias-color: #fff; }"
)
file(
	tmp .. "/src/nested/rgb.css",
	":root { --tooltip-arrow-border-color: rgb(42 42 49 / 94%); --tooltip-border-color: #3a3a3a; --border-default: #111; --rgb-arrow: "
		.. nested_rgb
		.. "; }"
)
file(tmp .. "/src/b.scss", "$color: blue;\n:root { --shared: blue; }")
file(tmp .. "/src/c.less", "@space: 1rem;")
file(tmp .. "/src/d.styl", "gap = 12px")
file(
	tmp .. "/src/e.vue",
	'<template>--wrong: red;</template>\n<style lang="scss">\n--vue-color: #000;\n$theme: green;\n</style>'
)

local parsed = parser.parse(
	"/* --fake: red; */\n// --nope: black;\n:root { --accent: #fff; --other: var(--accent); }\n$theme: green; // comment",
	"scss"
)
eq(parsed.css["--accent"], "#fff")
eq(parsed.css["--other"], "var(--accent)")
eq(parsed.css["--fake"], nil)
eq(parsed.css["--nope"], nil)
eq(parsed.scss["$theme"], "green")
eq(parser.parse("@space: 1rem; // note", "less").less["@space"], "1rem")
eq(parser.parse("gap = 12px\n// bad = red", "stylus").stylus.gap, "12px")
local vue = parser.parse(
	'<template>--fake: red;</template><style>--ok: blue;</style><style lang="less">@size: 2rem;</style>',
	"vue"
)
eq(vue.css["--ok"], "blue")
eq(vue.css["--fake"], nil)
eq(vue.less["@size"], "2rem")
eq(root.find(tmp .. "/src/nested/a.css"), tmp)
eq(root.find(""), nil)
eq(color.hex(" #abc "), "#aabbcc")
eq(color.hex("#ABCDEF"), "#ABCDEF")
eq(color.hex("var(--accent)"), nil)
eq(color.hex("#abcd"), nil)
eq(color.rgb("rgb(42 42 49 / 94%)"), "#2a2a31")
eq(color.rgb("rgb(42, 42, 49)"), "#2a2a31")
eq(color.rgb("rgba(42, 42, 49, 0.94)"), "#2a2a31")
eq(color.rgb("rgb(100% 0% 50%)"), "#ff0080")
eq(color.rgb("rgb(256 0 0)"), nil)
eq(color.rgb("rgb(42 42 49 / 120%)"), nil)
eq(color.rgb("rgb(var(--red) 42 49)"), nil)
eq(color.resolve("var(--alias)", { ["--alias"] = "#abc" }), "#aabbcc")
eq(color.resolve("var(--missing, var(--alias))", { ["--alias"] = "#abc" }), "#aabbcc")
eq(color.resolve("var(--a)", { ["--a"] = "var(--b)", ["--b"] = "var(--a)" }), nil)
local palette = {
	["--tooltip-arrow-border-color"] = "rgb(42 42 49 / 94%)",
	["--tooltip-border-color"] = "#3a3a3a",
	["--border-default"] = "#111111",
}
eq(color.resolve(nested_rgb, palette), "#2a2a31")
local spans = color.spans(nested_rgb, palette)
eq(#spans, 3)
eq(spans[1].hex, "#2a2a31")
eq(spans[2].hex, "#3a3a3a")
eq(spans[3].hex, "#111111")
eq(color.resolve(nested_rgb, { ["--tooltip-border-color"] = "#3a3a3a" }), "#3a3a3a")
local swatch =
	color.highlight({ source_id = "css_vars", item = { data = { css_var_color = "#abcdef" } } })
assert(swatch)
eq(swatch[1].group, "BlinkCssVarsColorABCDEF")
assert(swatch[1].priority > 10000)
vim.fn.mkdir(tmp .. "/packages/widget", "p")
file(tmp .. "/packages/widget/package.json", "{}")
eq(root.find(tmp .. "/packages/widget/app.ts"), tmp .. "/packages/widget")

local buf = vim.api.nvim_create_buf(true, false)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
	"<template>",
	'<div style="color: var(--acc)"></div>',
	"</template>",
	'<script setup lang="ts">',
	"const color = 'var(--acc)'",
	"</script>",
	'<style lang="scss">',
	"color: var(--acc)",
	"$theme",
	"</style>",
})
local function detect(line, ft)
	local text = vim.api.nvim_buf_get_lines(buf, line - 1, line, false)[1]
	local _, col = text:find("(%-%-[%w_-]+)$")
	col = col or (text:find("%-%-[%w_-]+") and select(2, text:find("%-%-[%w_-]+")))
	return { context.detect(buf, line - 1, col or #text, text, ft) }
end
eq(detect(2, "vue")[1], "css")
eq(detect(5, "vue")[1], "css")
eq(detect(8, "vue")[1], "css")
eq(detect(9, "vue")[1], "scss")
for _, case in ipairs({
	{ "color: var(", "css" },
	{ '<div style="color: var(', "html" },
	{ "const color = 'var(", "typescriptreact" },
}) do
	local kind, start, prefix = context.detect(buf, 0, #case[1], case[1], case[2])
	eq(kind, "css")
	eq(start, #case[1])
	eq(prefix, "")
end
eq(
	({ context.detect(buf, 1, #'<div style="color: var(', '<div style="color: var(', "vue") })[1],
	"css"
)
eq(context.detect(buf, 0, #"const x = var(", "const x = var(", "typescriptreact"), nil)
for _, method in ipairs({ "getPropertyValue", "setProperty" }) do
	local line = "style." .. method .. "('"
	local kind, start, prefix = context.detect(buf, 0, #line, line, "typescriptreact")
	eq(kind, "css")
	eq(start, #line)
	eq(prefix, "")
end
eq(context.detect(buf, 0, #"/* var(", "/* var(", "css"), nil)
eq(context.detect(buf, 0, 17, "const x = '--acc'", "typescript"), nil)
for _, line in ipairs({
	"const x = 'var(--acc)'",
	"style.setProperty('--acc', value)",
	"style.getPropertyValue('--acc')",
}) do
	local _, col = line:find("%-%-[%w_-]+")
	eq(({ context.detect(buf, 0, col, line, "typescriptreact") })[1], "css")
end
eq(context.detect(buf, 0, 18, "color: var(--accent)", "css"), "css")
eq(context.detect(buf, 0, 18, "/* var(--accent)", "css"), nil)
eq(context.detect(buf, 0, 19, "// var(--accent)", "scss"), nil)

local state = index.get(tmp)
wait(function()
	return state.ready
end)
local entries = index.items(state, "css")
local names = {}
for _, item in ipairs(entries) do
	names[item.name] = true
end
assert(names["--accent"] and names["--shared"] and names["--vue-color"])
eq(state.files[tmp .. "/src/nested/aliases.css"].css["--arrow-border-color"], nested_value)
local count = 0
for _, item in ipairs(entries) do
	if item.name == "--shared" then
		count = count + 1
	end
end
eq(count, 1)
eq(index.items(state, "scss")[1].name, "$color")
eq(index.items(state, "less")[1].name, "@space")
eq(index.items(state, "stylus")[1].name, "gap")
index.buffer(state, tmp .. "/src/nested/a.css", ":root { --new: cyan; }")
wait(function()
	return state.files[tmp .. "/src/nested/a.css"].css["--new"] ~= nil
end)
local after_edit = vim.tbl_map(function(item)
	return item.name
end, index.items(state, "css"))
assert(vim.tbl_contains(after_edit, "--new"))
assert(not vim.tbl_contains(after_edit, "--accent"))
uv.fs_unlink(tmp .. "/src/nested/a.css")
index.refresh(state, tmp .. "/src/nested/a.css")
wait(function()
	return state.files[tmp .. "/src/nested/a.css"] == nil
end)
assert(not vim.tbl_contains(
	vim.tbl_map(function(item)
		return item.name
	end, index.items(state, "css")),
	"--new"
))
file(tmp .. "/src/nested/new.css", "--added: green;")
wait(function()
	return state.files[tmp .. "/src/nested/new.css"] ~= nil
end)
file(tmp .. "/src/nested/new.css", "--changed: black;")
wait(function()
	return state.files[tmp .. "/src/nested/new.css"].css["--changed"] ~= nil
end)
uv.fs_rename(tmp .. "/src/nested/new.css", tmp .. "/src/nested/renamed.css")
wait(function()
	return state.files[tmp .. "/src/nested/new.css"] == nil
		and state.files[tmp .. "/src/nested/renamed.css"] ~= nil
end)
vim.fn.mkdir(tmp .. "/src/added", "p")
file(tmp .. "/src/added/new.css", "--dir-added: teal;")
wait(function()
	return state.files[tmp .. "/src/added/new.css"] ~= nil
end)
assert(#index.items(state, "css") > 0)
vim.fn.delete(tmp .. "/src/added", "rf")
wait(function()
	return state.files[tmp .. "/src/added/new.css"] == nil
		and state.watchers[tmp .. "/src/added"] == nil
end)
local limited = tmp .. "/packages/widget"
file(limited .. "/small.css", "--small: red;")
file(limited .. "/large.css", "--large: " .. string.rep("x", 1000) .. ";")
require("blink-css-vars.config").setup({ max_files = 1, max_file_size = 100 })
index.configure()
local bounded = index.get(limited)
wait(function()
	return bounded.ready
end)
eq(bounded.count, 1)
assert(not index.items(bounded, "css")[2])
assert(not bounded.files[limited .. "/large.css"])
index.dispose(bounded)
require("blink-css-vars.config").setup({})
index.configure()
local pending = index.get(tmp .. "/packages/widget")
local disposed = false
index.on_ready(pending, function()
	disposed = true
end)
index.dispose(pending)
wait(function()
	return disposed
end)

local git_root = tmp .. "/git-project"
vim.fn.mkdir(git_root .. "/ignored", "p")
assert(vim.fn.system({ "git", "-C", git_root, "init", "-q" }) == "")
file(git_root .. "/package.json", "{}")
file(git_root .. "/.gitignore", "ignored/\n*.skip.css")
file(git_root .. "/visible.css", "--visible: #abc;")
file(git_root .. "/ignored/a.css", "--hidden: #000;")
file(git_root .. "/hidden.skip.css", "--skipped: #111;")
local git_state = index.get(git_root)
wait(function()
	return git_state.ready
end)
assert(git_state.files[git_root .. "/visible.css"])
assert(not git_state.files[git_root .. "/ignored/a.css"])
assert(not git_state.files[git_root .. "/hidden.skip.css"])
file(git_root .. "/.gitignore", "ignored/\n*.skip.css\nvisible.css")
wait(function()
	return not git_state.files[git_root .. "/visible.css"]
end)
file(git_root .. "/.gitignore", "*.skip.css")
wait(function()
	return git_state.files[git_root .. "/visible.css"] ~= nil
		and git_state.files[git_root .. "/ignored/a.css"] ~= nil
end)
file(git_root .. "/new.skip.css", "--new-ignored: teal;")
vim.wait(100)
assert(not git_state.files[git_root .. "/new.skip.css"])
require("blink-css-vars.config").setup({ gitignore = false })
index.configure()
local unfiltered = index.get(git_root)
wait(function()
	return unfiltered.ready
end)
assert(unfiltered.files[git_root .. "/ignored/a.css"])
assert(unfiltered.files[git_root .. "/hidden.skip.css"])
vim.fn.mkdir(git_root .. "/node_modules", "p")
file(git_root .. "/node_modules/generated.css", "--generated: red;")
vim.wait(100)
assert(not unfiltered.files[git_root .. "/node_modules/generated.css"])
assert(not unfiltered.watchers[git_root .. "/node_modules"])
index.dispose(unfiltered)
require("blink-css-vars.config").setup({})
local filtered = index.get(git_root)
wait(function()
	return filtered.ready
end)
assert(filtered.files[git_root .. "/visible.css"])
assert(not filtered.files[git_root .. "/hidden.skip.css"])
index.buffer(filtered, git_root .. "/hidden.skip.css", "--hidden-in-buffer: red;")
vim.wait(100)
assert(not filtered.files[git_root .. "/hidden.skip.css"])
index.buffer(filtered, git_root .. "/ephemeral.css", "--old: red;")
index.buffer(filtered, git_root .. "/ephemeral.css", "--latest: blue;")
wait(function()
	return filtered.files[git_root .. "/ephemeral.css"] ~= nil
end)
assert(filtered.files[git_root .. "/ephemeral.css"].css["--latest"])
assert(not filtered.files[git_root .. "/ephemeral.css"].css["--old"])
index.dispose(filtered)

plugin.setup({ debounce_ms = 20 })
plugin.setup({ debounce_ms = 20 })
local s = source.new({})
assert(vim.tbl_contains(s:get_trigger_characters(), "("))
local js = vim.api.nvim_create_buf(true, false)
vim.api.nvim_buf_set_name(js, tmp .. "/src/app.tsx")
vim.api.nvim_set_option_value("filetype", "typescriptreact", { buf = js })
local line = "style.setProperty('--sh', value)"
local col = assert(line:find("',", 1, true)) - 1
local response
local cancel = s:get_completions(
	{ bufnr = js, pos = { row = 0, col = col }, line = line },
	function(data)
		response = data
	end
)
wait(function()
	return response ~= nil
end)
local found
for _, item in ipairs(response.items) do
	if item.label == "--shared" then
		found = item
	end
end
assert(found and found.textEdit.newText == "--shared")
eq(found.filterText, "shared")
local empty_line = "const color = 'var("
local empty_response
s:get_completions(
	{ bufnr = js, pos = { row = 0, col = #empty_line }, line = empty_line },
	function(data)
		empty_response = data
	end
)
wait(function()
	return empty_response ~= nil
end)
local empty_item
for _, item in ipairs(empty_response.items) do
	if item.label == "--shared" then
		empty_item = item
		break
	end
end
assert(empty_item)
eq(empty_item.textEdit.range.start.character, #empty_line)
eq(empty_item.textEdit.range["end"].character, #empty_line)
eq(empty_line .. empty_item.textEdit.newText, "const color = 'var(--shared")
local colored
for _, item in ipairs(response.items) do
	if item.label == "--vue-color" then
		colored = item
	end
end
assert(colored and colored.data.css_var_color == "#000000")
local nested
for _, item in ipairs(response.items) do
	if item.label == "--arrow-border-color" then
		nested = item
	end
end
assert(nested and nested.data.css_var_color == "#ffffff")
local rgb_item, rgb_arrow
for _, item in ipairs(response.items) do
	if item.label == "--tooltip-arrow-border-color" then
		rgb_item = item
	end
	if item.label == "--rgb-arrow" then
		rgb_arrow = item
	end
end
assert(rgb_item and rgb_item.data.css_var_color == "#2a2a31")
assert(rgb_arrow and rgb_arrow.data.css_var_color == "#2a2a31")
eq(#rgb_arrow.data.css_var_spans, 3)
eq(rgb_arrow.data.css_var_spans[1].hex, "#2a2a31")
eq(rgb_arrow.data.css_var_spans[2].hex, "#3a3a3a")
eq(rgb_arrow.data.css_var_spans[3].hex, "#111111")
local rgb_docbuf = vim.api.nvim_create_buf(false, true)
color.draw({
	item = rgb_arrow,
	window = {
		get_buf = function()
			return rgb_docbuf
		end,
	},
	default_implementation = function()
		vim.api.nvim_buf_set_lines(
			rgb_docbuf,
			0,
			-1,
			false,
			vim.split(rgb_arrow.documentation.value, "\n", { plain = true })
		)
	end,
})
local rgb_marks = vim.api.nvim_buf_get_extmarks(
	rgb_docbuf,
	vim.api.nvim_get_namespaces().blink_css_vars_documentation,
	0,
	-1,
	{ details = true }
)
eq(#rgb_marks, 3)
eq(rgb_marks[1][4].hl_group, "BlinkCssVarsDocColor2A2A31")
eq(rgb_marks[2][4].hl_group, "BlinkCssVarsDocColor3A3A3A")
eq(rgb_marks[3][4].hl_group, "BlinkCssVarsDocColor111111")
assert(nested.documentation.value:find(nested_value, 1, true))
assert(nested.documentation.value:find("aliases.css", 1, true))
assert(nested.documentation.draw == color.draw)
assert(nested.detail == nil)
assert(not nested.documentation.value:find("■", 1, true))
local docbuf = vim.api.nvim_create_buf(false, true)
local doclines = vim.split(nested_value, "\n", { plain = true })
vim.list_extend(doclines, { git_root .. "/nested.css" })
color.draw({
	item = nested,
	window = {
		get_buf = function()
			return docbuf
		end,
	},
	default_implementation = function()
		vim.api.nvim_buf_set_lines(docbuf, 0, -1, false, doclines)
	end,
})
local marks = vim.api.nvim_buf_get_extmarks(
	docbuf,
	vim.api.nvim_get_namespaces().blink_css_vars_documentation,
	0,
	-1,
	{ details = true }
)
assert(#marks == 1 and marks[1][4].hl_group == "BlinkCssVarsDocColorFFFFFF")
assert(marks[1][4].end_row == 2 and marks[1][2] == 2)
eq(vim.api.nvim_get_hl(0, { name = "BlinkCssVarsDocColorFFFFFF", link = false }).bg, 0xFFFFFF)
color.highlight({ source_id = "css_vars", item = nested })
eq(vim.api.nvim_get_hl(0, { name = "BlinkCssVarsColorFFFFFF", link = false }).fg, 0xFFFFFF)
color.draw({
	item = { data = nil },
	window = {
		get_buf = function()
			return docbuf
		end,
	},
	default_implementation = function() end,
})
eq(
	#vim.api.nvim_buf_get_extmarks(
		docbuf,
		vim.api.nvim_get_namespaces().blink_css_vars_documentation,
		0,
		-1,
		{}
	),
	0
)
eq(color.highlight({ source_id = "css_vars", item = colored })[1].group, "BlinkCssVarsColor000000")
eq(color.highlight({ source_id = "other", item = colored }), nil)
require("blink-css-vars.config").values.color_preview = false
local without_color
s:get_completions({ bufnr = js, pos = { row = 0, col = col }, line = line }, function(data)
	without_color = data
end)
wait(function()
	return without_color ~= nil
end)
for _, item in ipairs(without_color.items) do
	assert(not item.data)
end
require("blink-css-vars.config").values.color_preview = true
eq(found.textEdit.range.start.character, col - 4)
assert(response.is_incomplete_forward and response.is_incomplete_backward)
cancel()
local called = false
local cancel_second = s:get_completions(
	{ bufnr = js, pos = { row = 0, col = col }, line = line },
	function()
		called = true
	end
)
cancel_second()
vim.wait(50)
assert(not called)

local many = {}
for i = 1, 3000 do
	many[#many + 1] = ("--item-%d: red;"):format(i)
end
local start = uv.hrtime()
local perf = parser.parse(table.concat(many, "\n"), "css")
assert(perf.css["--item-3000"])
assert((uv.hrtime() - start) / 1e6 < 2000, "parser too slow")
plugin.stop()
assert(next(state.watchers) == nil)
vim.fn.delete(tmp, "rf")
print("core tests passed")
