-- herdr's keys, prefix ctrl+b. A herdr workspace is a Rex session.
local p = "ctrl+b>"
rex.bind(p .. "ctrl+b", "pane.send_key", { key = "ctrl+b" })

rex.bind(p .. "c", "new_tab")
rex.bind(p .. "n", "client.tab.next")
rex.bind(p .. "p", "client.tab.previous")
-- As in browsers, and what the Hyper+W shortcuts for tabs send. Rex moves
-- tabs on ctrl+shift+pageup and pagedown by itself.
rex.bind("ctrl+tab", "client.tab.next")
rex.bind("ctrl+shift+tab", "client.tab.previous")
rex.bind(p .. "shift+7", "client.tab.close")
rex.bind(p .. ",", "client.tab.rename")
rex.bind(p .. "shift+,", "client.tab.move.backward")
rex.bind(p .. "shift+.", "client.tab.move.forward")
-- Tab N on alt+N, beside alt+hjkl below; Rex's own cmd+N still works.
for i = 1, 9 do
  rex.bind("alt+" .. i, "client.tab.goto", { index = i })
end
rex.bind(p .. "shift+\\", "split_pane", { direction = "right" })
rex.bind(p .. "-", "split_pane", { direction = "down" })
rex.bind(p .. "x", "pane.close")
rex.bind(p .. "z", "pane.zoom")
-- As in tmux. Rex's copy mode keeps its own vim keys: v, V, y, q.
rex.bind(p .. "[", "pane.copy_mode.enter")
-- vim keys Rex's copy mode lacks. No y>y: a sequence in copy mode opens
-- the key hints panel, and no setting hides it (Rex Discord, 2026-11-18).
rex.bind("copy/shift+y", "copy_line")
rex.bind("copy/p", "copy_paste")
rex.bind(p .. "f", "rex_fingers")
-- Every pane of the window. Window scope uses the key mode, so Rex shows
-- its key list popup while the hints are up.
rex.bind(p .. "shift+f", "rex_fingers", { scope = "window" })
-- Find previous on shift+cmd+g, as in every Mac app; Rex had Go to
-- Directory there, so it moves to ctrl+b d.
rex.bind("shift+cmd+g", "client.find.previous")
rex.bind(p .. "d", "pane.go_to_directory")
-- As in Ghostty: jump between shell prompts in the scrollback.
rex.bind("cmd+up", "client.prompt.previous")
rex.bind("cmd+down", "client.prompt.next")
rex.bind(p .. "tab", "pane.focus_next")
rex.bind(p .. "shift+tab", "pane.focus_previous")
for key, dir in pairs{ h = "left", j = "down", k = "up", l = "right" } do
  rex.bind(p .. key, "pane.focus", { direction = dir })
  rex.bind("resize/" .. key, "pane.resize", { direction = dir })
end
rex.mode("resize", { exclusive = true })
rex.bind(p .. "r", "client.mode.enter", { name = "resize" })

rex.bind(p .. "w", "session.switch")
rex.bind(p .. "s", "session.switch")
rex.bind(p .. "shift+n", "session.new")
rex.bind(p .. "shift+w", "session.rename")
rex.bind("alt+j", "tab_next")
rex.bind("alt+k", "tab_previous")
rex.bind("alt+h", "session.previous")
rex.bind("alt+l", "session.next")

rex.bind(p .. "g", "lazygit")
rex.bind(p .. "v", "hunk")
rex.bind(p .. "shift+v", "hunk_beside")
rex.bind(p .. "shift+d", "finder")
-- As in Neovim, with ctrl+b space for its leader: <leader>ff, fg and fo.
-- <leader>, lists buffers there; here rex-otto lists agents, as on ctrl+b a.
rex.bind(p .. "space>space", "go_to")
rex.bind(p .. "space>f>f", "neovim_files")
rex.bind(p .. "space>f>g", "neovim_grep")
rex.bind(p .. "space>f>o", "neovim_old_files")
rex.bind(p .. "space>,", "rex_otto_float")
-- As ctrl+o and ctrl+i in vim: the panes you were in, across sessions.
rex.bind(p .. "o", "client.navigate.back")
rex.bind(p .. "i", "client.navigate.forward")
-- rex-undo, for closes that Rex's own undo no longer holds; see init.lua.
rex.bind(p .. "u", "undo_close")
rex.bind(p .. "b", "client.sidebar.toggle")
rex.bind(p .. "shift+;", "client.palette.toggle")
rex.bind(p .. "shift+r", "client.config.reload")
