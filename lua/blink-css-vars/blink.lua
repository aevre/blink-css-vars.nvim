local index = require("blink-css-vars.index")
local context = require("blink-css-vars.context")
local root = require("blink-css-vars.root")
local color = require("blink-css-vars.color")
local config = require("blink-css-vars.config")
local source = {}
source.__index = source

function source.new(opts)
	local plugin = require("blink-css-vars")
	if not plugin.options then
		plugin.setup(opts)
	end
	return setmetatable({ ticks = {} }, source)
end

function source:enabled()
	local ft = vim.bo.filetype
	return ({
		css = true,
		scss = true,
		sass = true,
		less = true,
		stylus = true,
		vue = true,
		html = true,
		htmldjango = true,
		handlebars = true,
		eruby = true,
		astro = true,
		svelte = true,
		javascript = true,
		javascriptreact = true,
		typescript = true,
		typescriptreact = true,
		jsx = true,
		tsx = true,
	})[ft] == true
end

function source:get_trigger_characters()
	return { "(", "-", "$", "@" }
end

function source:get_completions(ctx, callback)
	local cancelled = false
	local cancel_wait

	local function cancel()
		cancelled = true
		if cancel_wait then
			cancel_wait()
		end
	end

	local pos = ctx.pos
	local row, col = pos.row, pos.col
	local category, start =
		context.detect(ctx.bufnr, row, col, ctx.line, vim.bo[ctx.bufnr].filetype)
	local path = vim.api.nvim_buf_get_name(ctx.bufnr)
	local project = category and root.find(path)

	if not project then
		callback({ items = {} })
		return cancel
	end

	local state = index.get(project)

	local function respond()
		if cancelled then
			return
		end

		if state.closed then
			callback({ items = {} })
			return
		end

		local items = {}
		local variables = index.items(state, category)
		local lookup = {}

		for _, variable in ipairs(variables) do
			lookup[variable.name] = variable.value
		end

		for _, variable in ipairs(variables) do
			local hex = category == "css"
				and config.values.color_preview
				and color.resolve(variable.value, lookup)
			items[#items + 1] = {
				label = variable.name,
				filterText = variable.name:sub(3),
				data = hex and {
					css_var_color = hex,
					css_var_value = variable.value,
					css_var_spans = color.spans(variable.value, lookup),
				} or nil,
				kind = vim.lsp.protocol.CompletionItemKind.Variable,
				documentation = {
					kind = "plaintext",
					value = variable.value .. "\n" .. variable.path,
					draw = color.draw,
				},
				textEdit = {
					newText = variable.name,
					range = {
						start = { line = row, character = start },
						["end"] = { line = row, character = col },
					},
				},
			}
		end

		callback({ items = items, is_incomplete_forward = true, is_incomplete_backward = true })
	end

	local function complete()
		if cancelled then
			return
		end

		if state.closed then
			callback({ items = {} })
			return
		end

		if
			vim.api.nvim_buf_is_valid(ctx.bufnr)
			and vim.api.nvim_get_option_value("modified", { buf = ctx.bufnr })
		then
			local tick = vim.api.nvim_buf_get_changedtick(ctx.bufnr)
			if self.ticks[ctx.bufnr] ~= tick then
				index.buffer(
					state,
					path,
					table.concat(vim.api.nvim_buf_get_lines(ctx.bufnr, 0, -1, false), "\n"),
					function()
						if cancelled then
							return
						end
						self.ticks[ctx.bufnr] = tick
						respond()
					end
				)
				return
			end
		end

		respond()
	end

	cancel_wait = index.on_ready(state, complete)
	return cancel
end

return source
