local M = {}

local health = vim.health
local start = health.start or health.report_start
local ok = health.ok or health.report_ok
local warn = health.warn or health.report_warn
local error = health.error or health.report_error

function M.check()
	start("blink-css-vars.nvim")
	if vim.fn.has("nvim-0.10") == 1 then
		ok("Neovim 0.10+ is available")
	else
		error("Neovim 0.10+ is required")
	end

	if vim.uv and vim.uv.new_fs_event and vim.uv.fs_scandir then
		ok("libuv filesystem support is available")
	else
		error("libuv filesystem support is unavailable")
	end

	if pcall(require, "blink.cmp") then
		ok("blink.cmp is available")
	else
		warn("blink.cmp is not on runtimepath; install it to use this completion source")
	end
end

return M
