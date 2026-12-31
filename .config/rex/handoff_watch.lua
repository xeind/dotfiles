-- Hands an agent off by itself when it ends a turn above the context limit.
-- Rex sends no events to init.lua, so this runs as its own script. launchd
-- keeps it running (~/Library/LaunchAgents/com.xein.rex-handoff-watch.plist):
--
--   rex do ~/.config/rex/handoff_watch.lua --all
--
-- session-handoff check decides: it reads the pane's context size and does
-- nothing below the limit.
local script = os.getenv("HOME") .. "/.agents/bin/session-handoff"

-- The agents in the middle of a turn. Only the end of a turn starts a
-- handoff, so an agent that sits idle is left as it is.
local working = {}
local started = rex.exec({ script, "list", "--json" }, { timeout = 25 })
if started and started.ok then
  for _, agent in ipairs(rex.json.decode(started.stdout)) do
    if agent.state == "working" then working[agent.block_id] = true end
  end
end

rex.on("terminal.program_status_changed", function(ctx, ev)
  if (ev.id or "") ~= "" or not ev.record then return end -- a subagent's record
  local block, state = ctx.block_id, ev.record.state
  if state == "working" then
    working[block] = true
  elseif (state == "done" or state == "idle") and working[block] then
    working[block] = nil
    -- The size on screen changes a moment after the state.
    rex.after(2, function()
      local result, err = rex.exec({ script, "check", block }, { timeout = 25 })
      if result == nil then print(block, err)
      elseif not result.ok then print(block, (result.stderr:gsub("%s+$", ""))) end
    end)
  end
end)
