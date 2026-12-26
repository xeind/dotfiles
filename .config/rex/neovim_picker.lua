-- Runs inside Neovim, in the floating pane that actions/neovim_picker.lua opens.
-- Shows one fzf-lua picker. Enter opens the choice here; ctrl+y types it into
-- the pane the picker came from, without sending it. Neovim, and so the
-- floating pane, closes when no file was opened.
local source = {
	picker = vim.env.REX_PICKER,
	session = vim.env.REX_PICKER_SESSION,
	block = vim.env.REX_PICKER_BLOCK,
	is_agent = vim.env.REX_PICKER_AGENT == "1",
}

-- An agent reads "@path" as a file to look at. A shell gets a quoted path.
local function reference(entry, opts)
	local file = require("fzf-lua.path").entry_to_file(entry, opts)
	local path = vim.fn.fnamemodify(file.path, ":.")
	if not source.is_agent then
		return path:find("[^%w@%%+=:,./_-]") and vim.fn.shellescape(path) or path
	end
	local mention = path:find("%s") and ('@"%s"'):format(path) or "@" .. path
	return (file.line or 0) > 0 and ("%s line %d"):format(mention, file.line) or mention
end

local is_typing = false

local function type_into_source(selected, opts)
	local references = vim.tbl_map(function(entry)
		return reference(entry, opts)
	end, selected)
	if #references == 0 then
		return
	end
	-- One paste, so that an agent opens no completion list while it arrives.
	local arguments = vim.json.encode({ parts = { { paste = table.concat(references, " ") .. " " } } })
	local command = { "rex", "block", "call", "-s", source.session, "-b", source.block, "input", arguments }
	is_typing = true
	local result = vim.system(command, { text = true }):wait(5000)
	if result.code ~= 0 then
		vim.fn.confirm("Rex did not type the path:\n" .. (result.stderr or ""), "&OK")
	end
	is_typing = false
end

-- fn_selected is not called after Escape or an empty result; on_close always is.
-- Quitting at once, while the picker's terminal closes, stops at "Press ENTER".
local function quit_when_nothing_open()
	vim.o.titlestring = ""
	vim.defer_fn(function()
		if is_typing then
			return quit_when_nothing_open()
		end
		if vim.api.nvim_buf_get_name(0) == "" and #vim.api.nvim_list_wins() == 1 then
			vim.cmd.quitall({ bang = true })
		end
	end, 100)
end

-- alt+j and alt+k move the selection while this title shows; see pane.lua.
vim.o.title = true
vim.o.titlestring = "rex picker"

vim.schedule(function()
	require("fzf-lua")[source.picker]({
		winopts = { fullscreen = true, on_close = quit_when_nothing_open },
		actions = { ["ctrl-y"] = { fn = type_into_source, header = "type into pane" } },
	})
end)
