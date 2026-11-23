local M = {}

local stylesheet = {
	css = true,
	scss = true,
	sass = true,
	less = true,
	stylus = true,
}

local script = {
	javascript = true,
	javascriptreact = true,
	typescript = true,
	typescriptreact = true,
	jsx = true,
	tsx = true,
}

local markup = {
	html = true,
	htmldjango = true,
	handlebars = true,
	eruby = true,
	astro = true,
	svelte = true,
}

local function vue_section(buf, row)
	local lines = vim.api.nvim_buf_get_lines(buf, math.max(0, row - 300), row + 1, false)
	local seen = table.concat(lines, "\n")
	local last, section, lang = 0, nil, nil
	for pos, closing, tag, attrs in seen:gmatch("()<(/?)%s*(%a+)([^>]*)>") do
		local offset = tonumber(pos) or 0
		tag = tag:lower()
		if offset > last and (tag == "style" or tag == "script" or tag == "template") then
			last = offset
			section = closing == "/" and nil or tag
			lang = section == "style" and (attrs:match("lang%s*=%s*[\"']([%w]+)[\"']") or "css")
				or nil
		end
	end
	return section, lang
end

local function lexical_state(before, line_comment)
	local quote, escaped, block, comment = nil, false, false, false
	local i = 1
	while i <= #before do
		local c, next_char = before:sub(i, i), before:sub(i + 1, i + 1)
		if comment then
			break
		end
		if block then
			if c == "*" and next_char == "/" then
				block = false
				i = i + 1
			end
		elseif escaped then
			escaped = false
		elseif quote then
			if c == "\\" then
				escaped = true
			elseif c == quote then
				quote = nil
			end
		elseif c == "/" and next_char == "*" then
			block = true
			i = i + 1
		elseif line_comment and c == "/" and next_char == "/" then
			comment = true
		elseif c == '"' or c == "'" or c == "`" then
			quote = c
		end
		i = i + 1
	end
	return quote ~= nil, block or comment
end

-- Returns a category and the zero-based start of the typed token.
function M.detect(buf, row, col, line, ft)
	local before = line:sub(1, col)
	local style = stylesheet[ft] and ft or nil
	local section
	if ft == "vue" then
		section, style = vue_section(buf, row)
		if section == "script" then
			ft = "typescript"
		end
	end
	local in_script = script[ft] or section == "script"
	local in_markup = markup[ft] or section == "template"
	if not (style or in_script or in_markup) then
		return nil
	end
	local _, commented =
		lexical_state(before, in_script or style == "scss" or style == "less" or style == "stylus")
	if commented then
		return nil
	end
	local token = before:match("(var%s*%(%s*%-%-[%w_-]*)$") or before:match("(var%s*%(%s*)$")
	if token then
		local start = token:find("%-%-") and (#before - #token + token:find("%-%-") - 1) or #before
		local prefix = before:sub(start + 1)
		local allowed = style
			or (in_script and lexical_state(before:sub(1, start), true))
			or (in_markup and before:match("<[^>]*%sstyle%s*=%s*[\"'][^\"']*$"))
		if allowed then
			return "css", start, prefix
		end
	end
	if in_script then
		local method = before:match("([%w_.]+%s*%(%s*[\"']%-%-[%w_-]*)$")
			or before:match("([%w_.]+%s*%(%s*[\"'])$")
		if
			method and (method:match("getPropertyValue%s*%(") or method:match("setProperty%s*%("))
		then
			local prefix = method:match("(%-%-[%w_-]*)$") or ""
			return "css", #before - #prefix, prefix
		end
	end
	if style then
		local category = style == "sass" and "scss" or style
		local prefix = category == "scss" and before:match("(%$[%w_-]*)$")
			or category == "less" and before:match("(@[%w_-]*)$")
		if prefix then
			return category, #before - #prefix, prefix
		end
	end
	return nil
end

return M
