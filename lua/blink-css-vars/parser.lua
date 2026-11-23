local M = {}

local languages = {
	css = "css",
	scss = "scss",
	sass = "scss",
	less = "less",
	styl = "stylus",
	stylus = "stylus",
	vue = "vue",
	html = "html",
	htm = "html",
}

function M.language(path)
	return languages[path:match("%.([^.]+)$") or ""]
end

-- Blank comments and quoted strings without moving offsets or removing newlines.
local function mask(text, line_comments, strings)
	local out, i, quote, block = {}, 1, nil, false
	while i <= #text do
		local c, next_char = text:sub(i, i), text:sub(i + 1, i + 1)
		if block then
			if c == "*" and next_char == "/" then
				out[#out + 1] = "  "
				i = i + 2
				block = false
			else
				out[#out + 1] = c == "\n" and "\n" or " "
				i = i + 1
			end
		elseif quote then
			if c == "\\" and next_char ~= "" then
				out[#out + 1] = strings and "  " or (c .. next_char)
				i = i + 2
			else
				out[#out + 1] = strings and (c == "\n" and "\n" or " ") or c
				if c == quote then
					quote = nil
				end
				i = i + 1
			end
		elseif c == "/" and next_char == "*" then
			block = true
			out[#out + 1] = "  "
			i = i + 2
		elseif line_comments and c == "/" and next_char == "/" then
			local stop = text:find("\n", i, true) or (#text + 1)
			out[#out + 1] = string.rep(" ", stop - i)
			i = stop
		elseif c == '"' or c == "'" or c == "`" then
			quote = c
			out[#out + 1] = strings and " " or c
			i = i + 1
		else
			out[#out + 1] = c
			i = i + 1
		end
	end
	return table.concat(out)
end

local function declarations(text, lang, result)
	local clean = mask(text, lang ~= "css", true)
	local values = mask(text, lang ~= "css", false)
	-- A declaration starts after a block opener, semicolon, or newline.
	local padded = "\n" .. clean
	for _, name, finish in padded:gmatch("()[{;\n]%s*(%-%-[%w_-]+)%s*:%s*()") do
		local start, depth, seen, stop = finish - 1, 0, false, #values + 1
		for i = start, #values do
			local c = clean:sub(i, i)
			if c == "(" then
				depth = depth + 1
			elseif c == ")" then
				depth = math.max(depth - 1, 0)
			elseif depth == 0 and (c == ";" or c == "}" or (c == "\n" and seen)) then
				stop = i
				break
			end
			if values:sub(i, i):match("%S") then
				seen = true
			end
		end
		local value = vim.trim(values:sub(start, stop - 1))
		if value ~= "" then
			result.css[name] = value
		end
	end
	local pos = 1
	for line in (clean .. "\n"):gmatch("(.-)\n") do
		if lang == "scss" then
			local key, finish = line:match("^%s*(%$[%w_-]+)%s*:%s*()")
			if key then
				local stop = values:find("[;\n]", pos + finish - 1) or (#values + 1)
				local value = values:sub(pos + finish - 1, stop - 1)
				if value and vim.trim(value) ~= "" then
					result.scss[key] = vim.trim(value)
				end
			end
		elseif lang == "less" then
			local key, finish = line:match("^%s*(@[%w_-]+)%s*:%s*()")
			if key then
				local stop = values:find("[;\n]", pos + finish - 1) or (#values + 1)
				local value = values:sub(pos + finish - 1, stop - 1)
				if value and vim.trim(value) ~= "" then
					result.less[key] = vim.trim(value)
				end
			end
		elseif lang == "stylus" then
			local key, finish = line:match("^%s*([%a_][%w_-]*)%s*=%s*()")
			if key then
				local stop = values:find("\n", pos + finish - 1, true) or (#values + 1)
				local value = values:sub(pos + finish - 1, stop - 1)
				if value and vim.trim(value) ~= "" then
					result.stylus[key] = vim.trim(value)
				end
			end
		end
		pos = pos + #line + 1
	end
end

function M.parse(text, lang)
	local result = {
		css = {},
		scss = {},
		less = {},
		stylus = {},
	}
	if lang == "vue" then
		for attrs, body in
			text:gmatch("<[Ss][Tt][Yy][Ll][Ee]([^>]*)>(.-)</[Ss][Tt][Yy][Ll][Ee]%s*>")
		do
			local syntax = attrs:match("lang%s*=%s*[\"']([%w]+)[\"']") or "css"
			declarations(body, languages[syntax] or "css", result)
		end
	elseif lang == "html" then
		for body in text:gmatch("<[Ss][Tt][Yy][Ll][Ee][^>]*>(.-)</[Ss][Tt][Yy][Ll][Ee]%s*>") do
			declarations(body, "css", result)
		end
	elseif lang then
		declarations(text, lang, result)
	end
	return result
end

return M
