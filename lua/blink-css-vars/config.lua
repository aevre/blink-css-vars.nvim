local M = {}

local defaults = {
	max_files = 10000,
	max_file_size = 1024 * 1024,
	debounce_ms = 150,
	gitignore = true,
	color_preview = true,
}

M.values = vim.deepcopy(defaults)

function M.setup(opts)
	assert(type(opts) == "table", "blink-css-vars: options must be a table")
	for name in pairs(opts) do
		assert(defaults[name] ~= nil, "blink-css-vars: unknown option " .. name)
	end
	local values = vim.tbl_extend("force", {}, defaults, opts)
	for _, name in ipairs({ "max_files", "max_file_size", "debounce_ms" }) do
		assert(
			type(values[name]) == "number" and values[name] > 0,
			"blink-css-vars: " .. name .. " must be positive"
		)
	end
	for _, name in ipairs({ "gitignore", "color_preview" }) do
		assert(type(values[name]) == "boolean", "blink-css-vars: " .. name .. " must be boolean")
	end
	M.values = values
	return values
end

return M
