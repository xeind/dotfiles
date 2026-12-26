-- One fzf list of files and folders; see rex_go_to for what each key does.
local pane = require("pane")

rex.action{
  name  = "go_to",
  title = "Go to File or Folder",
  description = "Enter opens a file or goes to a folder; ctrl+t opens a tab there; ctrl+y types the path into the pane.",
  keywords = "fzf find directory cd zoxide picker",
  run   = function(ctx)
    if not ctx.block_id then error("Go to: no focused pane", 0) end
    if ctx.server then error("Go to: the pane is on another machine", 0) end
    local command = { os.getenv("HOME") .. "/.local/bin/rex_go_to", ctx.session_id, ctx.block_id, pane.program_kind(ctx) }
    return pane.popup("go to", command, { 0.05, 0.05, 0.9, 0.9 }, pane.directory(ctx))
  end,
}
