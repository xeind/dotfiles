-- The context size of every coding agent, and a fresh session for a full one.
-- ~/.agents/bin/session-handoff does the work; handoff_watch.lua beside
-- init.lua runs it by itself when an agent passes the limit.
local script = os.getenv("HOME") .. "/.agents/bin/session-handoff"

local function run(...)
  local result, err = rex.exec({ script, ... }, { timeout = 25 })
  if result == nil then error(err, 0) end
  if not result.ok then error((result.stderr:gsub("%s+$", "")), 0) end
  return result.stdout
end

local function size_of(agent)
  -- JSON null is not Lua nil, so test for a number
  local parts = {}
  if type(agent.tokens) == "number" then parts[1] = string.format("%dk", math.floor(agent.tokens / 1000)) end
  if type(agent.percent) == "number" then parts[#parts + 1] = string.format("%g%%", agent.percent) end
  return #parts > 0 and table.concat(parts, " · ") or "size not shown"
end

local function pick_agent()
  local items = {}
  for _, agent in ipairs(rex.json.decode(run("list", "--json"))) do
    items[#items + 1] = {
      id = agent.block_id,
      title = agent.title ~= "" and agent.title or agent.program,
      subtitle = agent.program .. " · " .. agent.state,
      detail = size_of(agent) .. (agent.over_limit and " · full" or ""),
      icon = "terminal",
    }
  end
  local block = rex.ui.pick{ title = "Hand off which agent?", placeholder = "Filter agents", items = items }
  if block then run("request", block) end
end

-- The palette shows the size in a prompt; `rex do context` prints it,
-- for a script or for the agent in the pane itself.
rex.action{
  name  = "context",
  title = "Agent: Context Size",
  description = "How full the agent in this pane is, whichever program it is.",
  keywords = "context window tokens usage full claude pi opencode antigravity codex",
  run   = function(ctx)
    if not ctx.block_id then error("Context: no focused pane", 0) end
    if ctx.server then error("Context: the pane is on another machine", 0) end
    local agent = rex.json.decode(run("show", ctx.block_id, "--json"))
    if ctx.origin == "api" then return agent end
    local items = {}
    if agent.hands_off then
      items[1] = { id = "handoff", title = "Hand off to a fresh session", detail = agent.over_limit and "full" or "", icon = "plus" }
    end
    items[#items + 1] = { id = "list", title = "Show every agent", icon = "terminal" }
    local choice = rex.ui.pick{ title = agent.program .. " · " .. size_of(agent), items = items }
    if choice == "handoff" then run("request", ctx.block_id)
    elseif choice == "list" then pick_agent() end
  end,
}

rex.action{
  name  = "session_handoff",
  title = "Agent: Hand Off to a Fresh Session",
  description = "The agent in this pane writes its notes; a fresh session in the same pane continues from them.",
  keywords = "context window compact clear full continue claude pi opencode antigravity",
  run   = function(ctx)
    if not ctx.block_id then error("Hand off: no focused pane", 0) end
    if ctx.server then error("Hand off: the pane is on another machine", 0) end
    run("request", ctx.block_id)
  end,
}

rex.action{
  name  = "agent_context",
  title = "Agents: Context Size…",
  description = "Every agent with its context size, the fullest first. Choose one to hand it off.",
  keywords = "context window tokens full handoff compact",
  run   = function(ctx)
    if ctx.server then error("Agents: the pane is on another machine", 0) end
    pick_agent()
  end,
}
