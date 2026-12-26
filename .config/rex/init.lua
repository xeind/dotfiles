-- Rex reads this on `rex config reload`. The actions show in the command
-- palette and run with `rex do NAME`. Keys follow herdr: ctrl+b prefix.
require("actions.applications")
require("actions.copy_mode")
require("actions.tab_navigation")
require("actions.fingers")
require("actions.neovim_picker")
require("actions.go_to")
require("actions.remote_session")
require("key_bindings")
-- rex-undo begin
do
  local ok, err = pcall(function()
    dofile("/Users/xein/.local/share/rex-undo-extension/rex-undo/undo.lua").setup{
      dir = "/Users/xein/.local/share/rex-undo-extension/rex-undo",
      rex = "/Users/xein/.local/bin/rex",
      key = "cmd+shift+t",
      history = 50,
    }
  end)
  if not ok then rex.log("rex-undo: not loaded: " .. tostring(err)) end
end
-- rex-undo end
-- rex-tracks: resume any agent's past session for this folder (~/dev/rex-tracks)
do
  local ok, err = pcall(function()
    local home = os.getenv("HOME")
    dofile(home .. "/dev/rex-tracks/lua/rex-tracks/init.lua").setup{
      binary = home .. "/dev/rex-tracks/bin/rex-tracks",
    }
  end)
  if not ok then rex.log("rex-tracks: not loaded: " .. tostring(err)) end
end
-- rex-tracks reports agy's resume command; Rex ships no rule to trust it.
rex.set("resume.trust.agy", { command = { "agy", "--conversation", rex.match.uuid } })

-- rex-pack begin
do
  local ok, err = pcall(function()
    local home = os.getenv("HOME")
    dofile(home .. "/dev/rex-pack/lua/rex-pack/init.lua").setup{
      binary = home .. "/dev/rex-pack/bin/rex-pack",
      ratio = 0.5,
    }
  end)
  if not ok then rex.log("warn", "rex-pack: not loaded: " .. tostring(err)) end
end
-- The dashboard's launcher reports itself; this rule lets Rex start it
-- again after a restart. It allows that one path with no arguments.
rex.set("resume.trust.rex-pack", { command = { (os.getenv("HOME") or "") .. "/dev/rex-pack/bin/rex-pack" } })
-- rex-pack end
