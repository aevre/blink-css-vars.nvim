local M = {}
local markers = {
	"package.json",
	"pnpm-workspace.yaml",
	"yarn.lock",
	"vite.config.ts",
	".git",
}

function M.find(path)
	if not path or path == "" then
		return nil
	end
	local dir = vim.fn.fnamemodify(path, ":p:h")
	if dir == "" or not vim.uv.fs_stat(dir) then
		return nil
	end
	while dir do
		for _, marker in ipairs(markers) do
			if vim.uv.fs_stat(dir .. "/" .. marker) then
				return dir
			end
		end
		local parent = vim.fn.fnamemodify(dir, ":h")
		if parent == dir then
			break
		end
		dir = parent
	end
	return nil
end

return M
