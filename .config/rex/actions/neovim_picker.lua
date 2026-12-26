-- Neovim's fzf-lua pickers in a floating pane, for the folder of the focused
-- pane. ../neovim_picker.lua runs inside that Neovim.
local pane = require("pane")

local script = os.getenv("HOME") .. "/.config/rex/neovim_picker.lua"

local function open_picker(ctx, picker)
  if not ctx.block_id then error("Neovim picker: no focused pane", 0) end
  if ctx.server then error("Neovim picker: the pane is on another machine", 0) end
  local command = {
    "env",
    "REX_PICKER=" .. picker,
    "REX_PICKER_SESSION=" .. ctx.session_id,
    "REX_PICKER_BLOCK=" .. ctx.block_id,
    "REX_PICKER_AGENT=" .. (pane.program_kind(ctx) == "agent" and "1" or "0"),
    "nvim", "-c", "luafile " .. script,
  }
  return pane.popup(picker, command, { 0.05, 0.05, 0.9, 0.9 }, pane.directory(ctx))
end

rex.action{
  name  = "neovim_files",
  title = "Find Files in Neovim",
  description = "Enter opens the file; ctrl+y types its path into the pane.",
  keywords = "fzf picker open mention agent",
  run   = function(ctx) return open_picker(ctx, "files") end,
}

rex.action{
  name  = "neovim_grep",
  title = "Search Text in Neovim",
  description = "Enter opens the match; ctrl+y types its path and line into the pane.",
  keywords = "fzf live grep picker mention agent",
  run   = function(ctx) return open_picker(ctx, "live_grep") end,
}

rex.action{
  name  = "neovim_old_files",
  title = "Find Old Files in Neovim",
  description = "Files opened before, in any folder. Enter opens one; ctrl+y types its path into the pane.",
  keywords = "fzf recent history picker mention agent",
  run   = function(ctx) return open_picker(ctx, "oldfiles") end,
}
