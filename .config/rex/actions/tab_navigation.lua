local pane = require("pane")

local function holds_block(window, block_id)
  for _, layer in ipairs(window.layers or {}) do
    for _, block in ipairs(layer.blocks or {}) do
      if block.block_id == block_id then return true end
    end
  end
  return false
end

-- Step through every tab of every session, in sidebar order, wrapping
-- at the ends. The last tab of a session leads to the next session.
-- While an fzf list is in front, the step moves its selection instead.
local function step_tab(ctx, delta)
  if not ctx.server and pane.shows_list(ctx) then
    rex.block.call(pane.terminal, "input", {
      session_id = ctx.session_id, block_id = ctx.block_id,
      parts = { { key = delta > 0 and "down" or "up" } },
    })
    return
  end
  -- In a tab of a Rex host, the calls below reach the host and list its
  -- sessions, and the app cannot go to one of those by ID: "Go to Session
  -- could not be completed". The app's own tab actions work there.
  if ctx.server then
    rex.client.queue(delta > 0 and "client.tab.next" or "client.tab.previous")
    return
  end
  local list, err = rex.call("session.list", {})
  if not list then error(err, 0) end
  local tabs, current = {}, nil
  for _, s in ipairs(list.sessions) do
    -- an action can read only the session it is attached to
    rex.call("session.attach", { session_id = s.session_id })
    local view = rex.call("session.view", { session_id = s.session_id })
    for _, w in ipairs(view and view.windows or {}) do
      tabs[#tabs + 1] = { session_id = s.session_id, window_id = w.window_id }
      -- Not view.active_window_id: a tab that a script opens becomes active on
      -- the server while the app still shows the tab the key was pressed in.
      if s.session_id == ctx.session_id and holds_block(w, ctx.block_id) then
        current = #tabs
      end
    end
  end
  rex.call("session.attach", { session_id = ctx.session_id })
  if #tabs == 0 then return end
  local t = tabs[((current or 1) - 1 + delta) % #tabs + 1]
  rex.client.queue("session.select", { session_id = t.session_id, window_id = t.window_id })
end

rex.action{ name = "tab_next", title = "Next Tab Across Sessions", run = function(ctx) step_tab(ctx, 1) end }
rex.action{ name = "tab_previous", title = "Previous Tab Across Sessions", run = function(ctx) step_tab(ctx, -1) end }
