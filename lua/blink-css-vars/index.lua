local uv = vim.uv
local parser = require("blink-css-vars.parser")
local gitignore = require("blink-css-vars.gitignore")
local M = {}
local roots = {}
local ignored = {
	node_modules = true,
	[".git"] = true,
	dist = true,
	build = true,
	coverage = true,
	[".next"] = true,
}
local extensions = {
	css = true,
	scss = true,
	sass = true,
	less = true,
	styl = true,
	stylus = true,
	vue = true,
	html = true,
	htm = true,
}
local function options()
	return require("blink-css-vars.config").values
end

local function close(handle)
	if handle and not handle:is_closing() then
		handle:stop()
		handle:close()
	end
end

local function notify(state)
	if state.pending ~= 0 or state.closed then
		return
	end
	state.ready = true
	local listeners = state.listeners
	state.listeners = {}
	for _, listener in ipairs(listeners) do
		if not listener.cancelled then
			vim.schedule(listener.callback)
		end
	end
end

local function update(state, path, data, stat)
	if state.closed then
		return
	end
	if data and not state.known[path] then
		state.known[path] = true
		state.count = state.count + 1
	elseif not data and state.known[path] then
		state.known[path] = nil
		state.count = state.count - 1
	end
	state.files[path] = data and parser.parse(data, parser.language(path)) or nil
	state.stats[path] = stat
	state.cache = {}
end

local function read(state, path, stat)
	local version = (state.versions[path] or 0) + 1
	state.versions[path] = version
	if not stat or stat.size > options().max_file_size then
		update(state, path, nil)
		return
	end
	if not state.known[path] then
		if state.count >= options().max_files then
			return
		end
		state.known[path] = true
		state.count = state.count + 1
	end
	state.pending = state.pending + 1
	uv.fs_open(path, "r", 438, function(err, fd)
		if err or not fd then
			if state.versions[path] == version then
				update(state, path, nil)
			end
			state.pending = state.pending - 1
			notify(state)
			return
		end
		uv.fs_read(fd, stat.size, 0, function(read_err, data)
			uv.fs_close(fd, function()
				vim.schedule(function()
					if not state.closed and state.versions[path] == version then
						local buf = vim.fn.bufnr(path)
						if
							buf > 0
							and vim.api.nvim_buf_is_loaded(buf)
							and vim.api.nvim_get_option_value("modified", { buf = buf })
						then
							update(
								state,
								path,
								table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
							)
						else
							update(state, path, not read_err and data or nil, stat)
						end
					end
					state.pending = state.pending - 1
					notify(state)
				end)
			end)
		end)
	end)
end

local scan
local function watch(state, dir)
	if state.watchers[dir] then
		return
	end
	local handle = uv.new_fs_event()
	if not handle then
		return
	end
	local ok = handle:start(dir, {}, function(err, name)
		if err or state.closed then
			return
		end
		vim.schedule(function()
			if state.closed then
				return
			end
			if not name then
				scan(state, dir)
				return
			end
			local path = dir .. "/" .. name
			if name == ".gitignore" or name == ".git" then
				gitignore.reset()
				scan(state, state.root)
				return
			end
			local stat = uv.fs_stat(path)
			if stat and stat.type == "directory" and ignored[name] then
				return
			end
			if not stat and (state.watchers[path] or not parser.language(path)) then
				scan(state, dir)
			elseif stat and stat.type == "directory" or parser.language(path) then
				gitignore.filter(state.root, { path }, function(allowed)
					if state.closed then
						return
					end
					if #allowed == 0 then
						if state.watchers[path] then
							scan(state, dir)
						else
							read(state, path, nil)
						end
					elseif stat and stat.type == "directory" then
						scan(state, path)
					else
						read(state, path, stat and stat.type == "file" and stat or nil)
					end
				end)
			end
		end)
	end)
	if ok then
		state.watchers[dir] = handle
	else
		close(handle)
	end
end

scan = function(state, base)
	if state.closed then
		return
	end
	local seen = {}
	local seen_dirs = {}
	local pending = 1
	local function finish()
		pending = pending - 1
		if pending ~= 0 then
			return
		end
		for path in pairs(state.files) do
			if path:sub(1, #base + 1) == base .. "/" and not seen[path] then
				state.versions[path] = (state.versions[path] or 0) + 1
				update(state, path, nil)
			end
		end
		for dir, watcher in pairs(state.watchers) do
			if (dir == base or dir:sub(1, #base + 1) == base .. "/") and not seen_dirs[dir] then
				close(watcher)
				state.watchers[dir] = nil
			end
		end
		state.pending = state.pending - 1
		notify(state)
	end
	state.pending = state.pending + 1
	local function visit(dir)
		seen_dirs[dir] = true
		pending = pending + 1
		uv.fs_scandir(dir, function(err, req)
			if not err and not state.closed then
				vim.schedule(function()
					if state.closed then
						finish()
						return
					end
					watch(state, dir)
					local function batch()
						local paths, kinds, done = {}, {}, false
						for _ = 1, 100 do
							local name, kind = uv.fs_scandir_next(req)
							if not name then
								done = true
								break
							end
							if
								(kind == "directory" and not ignored[name])
								or (kind == "file" and extensions[name:match("%.([^.]+)$") or ""])
							then
								local path = dir .. "/" .. name
								paths[#paths + 1] = path
								kinds[path] = kind
							end
						end
						gitignore.filter(state.root, paths, function(allowed)
							if state.closed then
								finish()
								return
							end
							for _, path in ipairs(allowed) do
								if kinds[path] == "directory" then
									visit(path)
								else
									seen[path] = true
									local stat = uv.fs_stat(path)
									local previous = state.stats[path]
									if
										stat
										and (
											not previous
											or previous.size ~= stat.size
											or previous.mtime.sec ~= stat.mtime.sec
											or previous.mtime.nsec ~= stat.mtime.nsec
										)
									then
										read(state, path, stat)
									end
								end
							end
							if done then
								finish()
							else
								vim.schedule(batch)
							end
						end)
					end
					batch()
				end)
			else
				finish()
			end
		end)
	end
	visit(base)
	finish()
end

function M.get(root)
	if roots[root] then
		return roots[root]
	end
	local state = {
		root = root,
		files = {},
		known = {},
		stats = {},
		versions = {},
		watchers = {},
		cache = {},
		listeners = {},
		pending = 0,
		count = 0,
	}
	roots[root] = state
	scan(state, root)
	return state
end

function M.on_ready(state, callback)
	if state.ready then
		vim.schedule(callback)
		return function() end
	end
	local listener = { callback = callback }
	state.listeners[#state.listeners + 1] = listener
	return function()
		listener.cancelled = true
	end
end

function M.buffer(state, path, text, callback)
	if not state or state.closed or not parser.language(path) then
		return
	end
	local version = (state.versions[path] or 0) + 1
	state.versions[path] = version
	gitignore.filter(state.root, { path }, function(allowed)
		if not state.closed and state.versions[path] == version then
			update(state, path, allowed[1] and text or nil)
		end
		if callback then
			callback()
		end
	end)
end

function M.refresh(state, path)
	if not state or state.closed or not parser.language(path) then
		return
	end
	local stat = uv.fs_stat(path)
	gitignore.filter(state.root, { path }, function(allowed)
		if not state.closed then
			read(state, path, allowed[1] and stat and stat.type == "file" and stat or nil)
		end
	end)
end

function M.items(state, category)
	if state.cache[category] then
		return state.cache[category]
	end
	local names, items = {}, {}
	local paths = vim.tbl_keys(state.files)
	table.sort(paths)
	for _, path in ipairs(paths) do
		for name, value in pairs(state.files[path][category] or {}) do
			if not names[name] then
				names[name] = true
				items[#items + 1] = { name = name, value = value, path = path }
			end
		end
	end
	table.sort(items, function(a, b)
		return a.name < b.name
	end)
	state.cache[category] = items
	return items
end

function M.dispose(state)
	if not state or state.closed then
		return
	end
	state.closed = true
	for _, watcher in pairs(state.watchers) do
		close(watcher)
	end
	state.watchers = {}
	for _, listener in ipairs(state.listeners) do
		if not listener.cancelled then
			vim.schedule(listener.callback)
		end
	end
	state.listeners = {}
	roots[state.root] = nil
end

function M.dispose_all()
	for _, state in pairs(roots) do
		M.dispose(state)
	end
end

function M.configure()
	M.dispose_all()
	gitignore.reset()
end

return M
