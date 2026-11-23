local M = {}
local repositories = {}

-- Git owns the ignore semantics, including nested .gitignore and global excludes.
function M.filter(root, paths, callback)
	if not require("blink-css-vars.config").values.gitignore or #paths == 0 then
		callback(paths)
		return
	end
	if repositories[root] == nil then
		repositories[root] = vim.fn.executable("git") == 1
			and #vim.fs.find(".git", { path = root, upward = true }) > 0
	end
	if not repositories[root] then
		callback(paths)
		return
	end
	vim.system({ "git", "-C", root, "check-ignore", "-z", "--stdin" }, {
		stdin = table.concat(paths, "\0") .. "\0",
	}, function(result)
		local ignored = {}
		if result.code == 0 then
			for path in result.stdout:gmatch("([^%z]+)") do
				ignored[path] = true
			end
		end
		vim.schedule(function()
			local allowed = {}
			for _, path in ipairs(paths) do
				if not ignored[path] then
					allowed[#allowed + 1] = path
				end
			end
			callback(allowed)
		end)
	end)
end

function M.reset()
	repositories = {}
end

return M
