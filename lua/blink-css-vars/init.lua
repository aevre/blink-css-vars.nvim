local index = require("blink-css-vars.index")
local M = {}
local group
local timers = {}

local function stop_timer(buf)
	local timer = timers[buf]
	if timer then
		timer:stop()
		timer:close()
		timers[buf] = nil
	end
end

local function update(buf)
	if not vim.api.nvim_buf_is_valid(buf) then
		return
	end
	local path = vim.api.nvim_buf_get_name(buf)
	local root = require("blink-css-vars.root").find(path)
	if not root then
		return
	end
	local state = index.get(root)
	if vim.api.nvim_buf_is_loaded(buf) then
		index.buffer(state, path, table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"))
	end
end

function M.setup(opts)
	local settings = require("blink-css-vars.config").setup(opts or {})
	M.options = settings
	if group then
		vim.api.nvim_del_augroup_by_id(group)
	end
	for buf in pairs(timers) do
		stop_timer(buf)
	end
	index.configure()
	group = vim.api.nvim_create_augroup("BlinkCssVarsIndex", { clear = true })
	vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
		group = group,
		callback = function(args)
			if
				not require("blink-css-vars.parser").language(vim.api.nvim_buf_get_name(args.buf))
			then
				return
			end
			stop_timer(args.buf)
			local timer = vim.uv.new_timer()
			if not timer then
				return
			end
			timers[args.buf] = timer
			timer:start(
				settings.debounce_ms,
				0,
				vim.schedule_wrap(function()
					stop_timer(args.buf)
					update(args.buf)
				end)
			)
		end,
	})
	vim.api.nvim_create_autocmd("BufWritePost", {
		group = group,
		callback = function(args)
			update(args.buf)
		end,
	})
	vim.api.nvim_create_autocmd("BufWipeout", {
		group = group,
		callback = function(args)
			stop_timer(args.buf)
		end,
	})
	vim.api.nvim_create_autocmd("VimLeavePre", {
		group = group,
		callback = function()
			M.stop()
		end,
	})
	return M
end

function M.stop()
	if group then
		vim.api.nvim_del_augroup_by_id(group)
		group = nil
	end
	for buf in pairs(timers) do
		stop_timer(buf)
	end
	index.dispose_all()
end

return M
