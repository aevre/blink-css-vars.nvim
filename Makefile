LUA_FILES := $(shell find lua plugin tests test -name '*.lua')
NVIM_BIN ?= nvim

.PHONY: fmt fmt-check lint test health check

fmt:
	stylua $(LUA_FILES)

fmt-check:
	stylua --check $(LUA_FILES)

lint:
	selene $(LUA_FILES)

test-legacy:
	$(NVIM_BIN) --headless -u NONE --cmd 'set rtp^=.' -l tests/core.lua

health:
	$(NVIM_BIN) --headless -u NONE --cmd 'set rtp^=.' -c 'checkhealth blink-css-vars' -c 'lua vim.wait(1000); assert(table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n"):find("blink-css-vars.nvim", 1, true))' -c 'qa!'

check: fmt-check lint test health
	git diff --check

include ../plugin_test.mk
