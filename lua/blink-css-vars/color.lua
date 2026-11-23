local M = {}
local groups = {}
local ns = vim.api.nvim_create_namespace("blink_css_vars_documentation")

function M.hex(value)
	local hex = vim.trim(value or ""):match("^#(%x+)$")
	if not hex then
		return nil
	end

	if #hex == 3 then
		return "#" .. hex:sub(1, 1):rep(2) .. hex:sub(2, 2):rep(2) .. hex:sub(3, 3):rep(2)
	end

	if #hex == 6 then
		return "#" .. hex
	end

	return nil
end

local function channel(value)
	local percent = value:match("^(%d+%.?%d*)%%$")
	local number = tonumber(percent or value)

	if not number or number < 0 or number > (percent and 100 or 255) then
		return nil
	end

	return math.floor((percent and number * 255 / 100 or number) + 0.5)
end

function M.rgb(value)
	local body = vim.trim(value or ""):match("^rgba?%((.*)%)$")

	if not body then
		return nil
	end

	local alpha

	if body:find("/", 1, true) then
		body, alpha = body:match("^(.-)%s*/%s*(.-)%s*$")
	end

	if body:find(",", 1, true) then
		local r, g, b, a = body:match("^%s*([^,]+)%s*,%s*([^,]+)%s*,%s*([^,]+)%s*,?%s*(.-)%s*$")

		if not r then
			return nil
		end

		body = r .. " " .. g .. " " .. b

		if a ~= "" then
			if alpha then
				return nil
			end
			alpha = a
		end
	end

	local r, g, b = body:match("^%s*(%S+)%s+(%S+)%s+(%S+)%s*$")
	r, g, b = channel(r or ""), channel(g or ""), channel(b or "")

	if not r or not g or not b then
		return nil
	end

	if alpha then
		local percent = alpha:match("^(%d+%.?%d*)%%$")
		local amount = tonumber(percent or alpha)
		if not amount or amount < 0 or amount > (percent and 100 or 1) then
			return nil
		end
	end

	return ("#%02x%02x%02x"):format(r, g, b)
end

local function group(hex, background)
	local name = (background and "BlinkCssVarsDocColor" or "BlinkCssVarsColor")
		.. hex:sub(2):upper()
	if not groups[name] then
		if background then
			local red, green, blue =
				tonumber(hex:sub(2, 3), 16),
				tonumber(hex:sub(4, 5), 16),
				tonumber(hex:sub(6, 7), 16)
			local foreground = (red * 299 + green * 587 + blue * 114) / 1000 >= 128 and "#000000"
				or "#ffffff"
			vim.api.nvim_set_hl(0, name, { fg = foreground, bg = hex })
		else
			vim.api.nvim_set_hl(0, name, { fg = hex })
		end
		groups[name] = true
	end
	return name
end

function M.highlight(ctx)
	local hex = ctx.source_id == "css_vars" and ctx.item.data and ctx.item.data.css_var_color
	if not hex then
		return nil
	end
	return { { group = group(hex), priority = 10001 } }
end

function M.resolve(value, lookup, seen)
	local literal = M.hex(value) or M.rgb(value)
	if literal then
		return literal
	end
	local inner = vim.trim(value or ""):match("^var%s*%(([%s%S]*)%)$")
	if not inner then
		return nil
	end
	local depth, split = 0, nil
	for i = 1, #inner do
		local c = inner:sub(i, i)
		if c == "(" then
			depth = depth + 1
		elseif c == ")" then
			depth = depth - 1
		elseif c == "," and depth == 0 then
			split = i
			break
		end
		if depth < 0 then
			return nil
		end
	end
	local name = vim.trim(inner:sub(1, split and split - 1 or nil))
	if not name:match("^%-%-[%w_-]+$") then
		return nil
	end
	seen = seen or {}
	if seen[name] then
		return nil
	end
	local referenced = lookup[name]
	if referenced then
		seen[name] = true
		local resolved = M.resolve(referenced, lookup, seen)
		seen[name] = nil
		return resolved
	end
	if split then
		return M.resolve(vim.trim(inner:sub(split + 1)), lookup, seen)
	end
	return nil
end

function M.spans(value, lookup)
	local whole_color = M.hex(value) or M.rgb(value)
	if whole_color then
		return { { start = 1, finish = #value + 1, hex = whole_color } }
	end
	local spans = {}
	for _, start, name in value:gmatch("()var%s*%(%s*()(%-%-[%w_-]+)") do
		local hex = lookup[name] and M.resolve(lookup[name], lookup, { [name] = true })
		if hex then
			spans[#spans + 1] = { start = start, finish = start + #name, hex = hex }
		end
	end
	for start, literal in value:gmatch("()(#%x+)") do
		local hex = M.hex(literal)
		if hex then
			spans[#spans + 1] = { start = start, finish = start + #literal, hex = hex }
		end
	end
	for start, literal in value:gmatch("()(rgba?%([^()]*%))") do
		local hex = M.rgb(literal)
		if hex then
			spans[#spans + 1] = { start = start, finish = start + #literal, hex = hex }
		end
	end
	return spans
end

local function position(value, offset)
	local before = value:sub(1, offset - 1)
	local _, rows = before:gsub("\n", "")
	local last = before:reverse():find("\n", 1, true)
	return rows, last and last - 1 or #before
end

function M.draw(opts)
	opts.default_implementation()
	local buf = opts.window:get_buf()
	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	local data = opts.item.data
	local hex = data and data.css_var_color
	local value = data and data.css_var_value
	if not hex or not value then
		return
	end
	local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
	local value_lines = vim.split(value, "\n", { plain = true })
	local start_row
	for row = 1, #lines - #value_lines + 1 do
		local matches = true
		for offset, expected in ipairs(value_lines) do
			if lines[row + offset - 1] ~= expected then
				matches = false
				break
			end
		end
		if matches then
			start_row = row
			break
		end
	end
	if not start_row then
		return
	end
	local spans = data.css_var_spans or { { start = 1, finish = #value + 1, hex = hex } }
	for _, span in ipairs(spans) do
		local row, col = position(value, span.start)
		local end_row, end_col = position(value, span.finish)
		vim.api.nvim_buf_set_extmark(buf, ns, start_row - 1 + row, col, {
			end_row = start_row - 1 + end_row,
			end_col = end_col,
			hl_group = group(span.hex, true),
			priority = 10001,
		})
	end
end

vim.api.nvim_create_autocmd("ColorScheme", {
	callback = function()
		groups = {}
	end,
})

return M
