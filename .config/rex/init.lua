-- Rex reads this on `rex config reload`. The actions show in the command
-- palette and run with `rex do NAME`. Keys follow herdr: ctrl+b prefix.
require("actions.applications")
require("actions.copy_mode")
require("actions.tab_navigation")
require("actions.fingers")
require("actions.neovim_picker")
require("actions.go_to")
require("actions.remote_session")
require("actions.session_handoff")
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
-- rex-tracks: resume any agent's past session for this folder (~/dev/rex/rex-tracks)
do
  local ok, err = pcall(function()
    local home = os.getenv("HOME")
    dofile(home .. "/dev/rex/rex-tracks/lua/rex-tracks/init.lua").setup{
      binary = home .. "/dev/rex/rex-tracks/bin/rex-tracks",
    }
  end)
  if not ok then rex.log("rex-tracks: not loaded: " .. tostring(err)) end
end
-- rex-tracks reports agy's resume command; Rex ships no rule to trust it.
rex.set("resume.trust.agy", { command = { "agy", "--conversation", rex.match.uuid } })

-- rex-otto begin
do
  local ok, err = pcall(function()
    local home = os.getenv("HOME")
    dofile(home .. "/dev/rex/rex-otto/lua/rex-otto/init.lua").setup{
      binary = home .. "/dev/rex/rex-otto/bin/rex-otto",
      ratio = 0.5,
    }
  end)
  if not ok then rex.log("warn", "rex-otto: not loaded: " .. tostring(err)) end
end
-- The dashboard's launcher reports itself; this rule lets Rex start it
-- again after a restart. It allows that one path with no arguments.
rex.set("resume.trust.rex-otto", { command = { (os.getenv("HOME") or "") .. "/dev/rex/rex-otto/bin/rex-otto" } })
-- rex-otto end
-- rex-motion: begin (scripts/install)
-- To remove it, run scripts/install/uninstall.sh in the folder named here.
if rex.plugin then -- needs Rex server 1.1
  local root = "/Users/xein/.local/share/rex-motion"
  local theme = "/Users/xein/.config/rex/themes/nightingale"
  local path = package.path
  package.path = root .. "/blocks/?/init.lua;" .. root .. "/blocks/?.lua;"
    .. root .. "/scripts/install/?/init.lua;" .. path
  rex.plugin { name = "toast", module = "toast", settings = { theme = theme } }
  rex.plugin { name = "inbox", module = "inbox", settings = { theme = theme } }
  rex.plugin { name = "bridge", module = "bridge",
    settings = { script = root .. "/blocks/toast/bridge.lua" } }
  package.path = path
end
-- rex-motion: end (scripts/install)
-- rex-ui catalogue: begin
-- A frozen copy of rex-ui. To remove it, delete this section and the folder named here.
if rex.plugin then -- needs Rex server 1.1
  local root = "/Users/xein/.local/share/rex-ui"
  local theme = "/Users/xein/.config/rex/themes/nightingale"
  local path = package.path
  package.path = root .. "/?/init.lua;" .. root .. "/?.lua;" .. path
  rex.plugin { name = "catalogue", module = "catalogue", settings = { theme = theme } }
  package.path = path
end
-- rex-ui catalogue: end

-- Rex's own undo returns the closed pane with its program still running.
-- It stands last because rex-undo above binds the same key; see ctrl+b u.
rex.bind("cmd+shift+t", "session.undo_close")
