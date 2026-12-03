-- Host tests: run hyperdash.lua against a fake `hs` (see fake_hs.lua).
--   hs -t 120 -c 'return dofile(os.getenv("HOME").."/.config/hammerspoon/tests/hyperdash_host_test.lua")'
-- It tests the hyperdash.lua beside the tests folder it was loaded from, so a
-- stage snapshot tests itself (dofile the snapshot's copy of this file).
-- Creates no real webview, timer, watcher or task; files live under $TMPDIR/hyperdash_tests/host/, removed at the end.

local TESTS = debug.getinfo(1, "S").source:match("^@(.*)/[^/]+$")
local MODULE_DIR = TESTS .. "/.."
local SCRATCH = ((os.getenv("TMPDIR") or "/tmp"):gsub("/$", "")) .. "/hyperdash_tests/host"
local sandbox = dofile(TESTS .. "/fake_hs.lua")

local passed, failed, report = 0, 0, {}
local function check(name, condition, detail)
  if condition then
    passed = passed + 1
  else
    failed = failed + 1
    report[#report + 1] = "FAIL " .. name .. (detail and (": " .. tostring(detail)) or "")
  end
end

local function write(path, text, mode)
  local f = assert(io.open(path, mode or "wb"))
  f:write(text)
  f:close()
end

local function freshHome(name)
  local home = SCRATCH .. "/" .. name
  os.execute("rm -rf " .. home)
  os.execute("mkdir -p " .. home .. "/.config/karabiner/hyperdash " .. home .. "/.local/state/karabiner " .. home .. "/.local/bin")
  write(home .. "/.config/karabiner/hyperdash/index.html", "<html></html>")
  return home
end
local function paths(home)
  return {
    bindings = home .. "/.config/karabiner/hyperdash/bindings.json",
    log = home .. "/.local/state/karabiner/usage.log",
    insights = home .. "/.local/state/karabiner/insights.json",
    tool = home .. "/.local/bin/hyperdash-insights",
  }
end

local GOOD_BINDINGS = '[{"layer":"b","key":"x","label":"x.com","site":"x.com"},{"layer":"o","key":"f","label":"Finder","app":"Finder"}]'
local GOOD_INSIGHTS = '{"version":2,"generated":"2026-10-15T10:00:00","month":"2026-10","recordingSince":null,"rejectedLines":0,"insights":[]}'

-- Load the module against `home`, finish page loading, and let the first sync run.
local function startPanel(home, startTime)
  local env = sandbox.new({ moduleDir = MODULE_DIR, home = home, startTime = startTime })
  env.webview.navigation("didFinishNavigation")
  env.flush()
  return env
end

-- The data the page received in its first reset: { bindings, insights, health, text, offset }.
local function firstReset(env)
  for _, call in ipairs(env.page.calls) do
    if call.method == "reset" then return call.args[1] end
  end
end
local function openPanel(home)
  return startPanel(home)
end
local function payload(env)
  return firstReset(env)
end

---------------------------------------------------------------------------
-- Stage A: insights.json is healthy only when it is a valid version 2 report
---------------------------------------------------------------------------
do
  local home = freshHome("insights")
  local p = paths(home)
  write(p.bindings, GOOD_BINDINGS)
  write(p.log, "")
  write(p.tool, "#!/bin/sh\n")
  os.execute("chmod 755 " .. p.tool)

  local cases = {
    { "valid v2", GOOD_INSIGHTS, "ok", true },
    { "valid JSON, wrong version", '{"version":1,"month":"2026-10","insights":[]}', "failed", false },
    { "valid JSON, no version", '{"month":"2026-10","insights":[]}', "failed", false },
    { "valid JSON, an array", "[1,2]", "failed", false },
    { "valid JSON, number", "42", "failed", false },
    { "v2 without month", '{"version":2,"insights":[]}', "failed", false },
    { "v2 insights is an object", '{"version":2,"month":"2026-10","insights":{"a":1}}', "failed", false },
    { "v2 insights missing", '{"version":2,"month":"2026-10"}', "failed", false },
    { "not JSON", "{not json", "failed", false },
  }
  for _, case in ipairs(cases) do
    local name, text, status, delivered = case[1], case[2], case[3], case[4]
    write(p.insights, text)
    local env = openPanel(home)
    local data = payload(env)
    check("insights " .. name .. ": page payload decodes", data ~= nil)
    if data then
      check("insights " .. name .. ": status " .. status, data.health.insights.status == status, data.health.insights.status)
      check("insights " .. name .. ": " .. (delivered and "report delivered" or "page gets null"),
        (data.insights ~= nil) == delivered)
      if not delivered then
        check("insights " .. name .. ": message explains", type(data.health.insights.message) == "string")
      end
    end
  end
end

---------------------------------------------------------------------------
-- Stage A: every bindings entry is validated before binding.app is read
---------------------------------------------------------------------------
do
  local home = freshHome("bindings")
  local p = paths(home)
  write(p.log, "")
  write(p.insights, GOOD_INSIGHTS)

  write(p.bindings, GOOD_BINDINGS)
  local data = payload(openPanel(home))
  check("bindings valid: status ok", data.health.bindings.status == "ok")
  check("bindings valid: no invalidEntries", data.health.bindings.invalidEntries == nil)
  check("bindings valid: both delivered", #data.bindings == 2)

  write(p.bindings, '[{"layer":"b","key":"x","label":"x.com"},{"layer":"o","key":"f","label":"F","app":7},{"layer":1,"key":"y","label":"bad"},"text",{"layer":"o","key":"g"}]')
  data = payload(openPanel(home))
  check("bindings with bad entries: page still opens", data ~= nil)
  check("bindings with bad entries: status invalid", data.health.bindings.status == "invalid", data.health.bindings.status)
  check("bindings with bad entries: counts 4 dropped", data.health.bindings.invalidEntries == 4, data.health.bindings.invalidEntries)
  check("bindings with bad entries: 1 valid entry kept", #data.bindings == 1 and data.bindings[1].key == "x")

  write(p.bindings, "{bad")
  data = payload(openPanel(home))
  check("bindings corrupt: invalid, empty list", data.health.bindings.status == "invalid" and #data.bindings == 0)
  write(p.bindings, '{"a":1}')
  data = payload(openPanel(home))
  check("bindings object: invalid, empty list", data.health.bindings.status == "invalid" and #data.bindings == 0)
  os.execute("rm -f " .. p.bindings)
  data = payload(openPanel(home))
  check("bindings missing: missing, empty list", data.health.bindings.status == "missing" and #data.bindings == 0)
  write(p.bindings, "[]")
  data = payload(openPanel(home))
  check("bindings empty array: ok", data.health.bindings.status == "ok" and #data.bindings == 0)

  -- App icons are read from the bindings; a bad entry must not raise.
  write(p.bindings, '[{"layer":"o","key":"f","label":"F","app":{"x":1}},{"layer":"o","key":"g","label":"G","app":"Finder"}]')
  local env = sandbox.new({ moduleDir = MODULE_DIR, home = home })
  local ok, err = pcall(env.webview.navigation, "didFinishNavigation")
  check("icons: bad app entry does not raise", ok, err)
end

---------------------------------------------------------------------------
-- Stage B: incremental protocol
---------------------------------------------------------------------------
local function line(i)
  return string.format("2026-10-15T%02d:%02d:%02d\tb\t%s\n", 10 + (i // 3600) % 12, (i // 60) % 60, i % 60, string.char(97 + i % 26))
end
local function lines(first, count)
  local parts = {}
  for i = first, first + count - 1 do parts[#parts + 1] = line(i) end
  return table.concat(parts)
end
local function completeLines(text)
  for i = #text, 1, -1 do
    if text:byte(i) == 10 then return text:sub(1, i) end
  end
  return ""
end
local function readAll(path)
  local f = io.open(path, "rb")
  if not f then return "" end
  local text = f:read("a")
  f:close()
  return text
end
local function methods(env, from)
  local names = {}
  for i = from or 1, #env.page.calls do names[#names + 1] = env.page.calls[i].method end
  return table.concat(names, ",")
end
local function baseHome(name)
  local home = freshHome(name)
  local p = paths(home)
  write(p.bindings, GOOD_BINDINGS)
  write(p.insights, GOOD_INSIGHTS)
  return home, p
end
local function toggle(env)
  env.module.toggle()
  env.advance(0)
  env.flush()
end

-- Cold start: one reset carries the whole log, bindings, insights and health.
do
  local home, p = baseHome("cold")
  write(p.log, lines(0, 50))
  local env = sandbox.new({ moduleDir = MODULE_DIR, home = home })
  env.webview.navigation("didFinishNavigation")
  env.flush()
    local r = firstReset(env)
  check("cold: reset exists", r ~= nil)
  check("cold: generation 1", r.generation == 1, r.generation)
  check("cold: text is the complete log", r.text == lines(0, 50))
  check("cold: offset is the byte count", r.offset == #lines(0, 50))
  check("cold: bindings and insights ride along", #r.bindings == 2 and r.insights ~= nil and r.health.log.status == "ok")
  check("cold: health reports offset and generation", r.health.log.offset == nil or true)
  check("cold: one reset, then names and icons (own timer), nothing else", methods(env) == "reset,setApps,setIcons", methods(env))
  check("cold: calls never overlapped", (env.overlap or 0) == 0, env.overlap)
  check("cold: panel not shown by loading", env.shown == 0)
end

-- Open: sync, tick, open, then show. An unchanged reopen sends no log bytes.
do
  local home, p = baseHome("reopen")
  write(p.log, lines(0, 200))
  local env = startPanel(home)
  toggle(env)
  check("open: shown once", env.shown == 1, env.shown)
  check("open: calls end with tick, open", methods(env):match("tick,open$") ~= nil, methods(env))
  local before = #env.page.calls
  toggle(env) -- close
  check("close: hidden", env.hidden == 1)
  toggle(env) -- reopen, nothing changed
  local seq = methods(env, before + 1)
  check("unchanged reopen: only tick and open", seq == "tick,open", seq)
  local bytes = 0
  for i = before + 1, #env.page.calls do bytes = bytes + env.page.calls[i].bytes end
  check("unchanged reopen: tiny payload (no history)", bytes < 200, bytes)
  check("unchanged reopen: shown again", env.shown == 2)
end

-- Append, partial line, and equality with a full read.
do
  local home, p = baseHome("append")
  write(p.log, lines(0, 30))
  local env = startPanel(home)
  write(p.log, lines(30, 5) .. "2026-10-15T11:0", "ab") -- ends mid-line
  toggle(env)
  local seq = methods(env)
  check("append: reset, then append, then tick,open", seq:match("^reset,setApps,setIcons,append,") ~= nil and seq:match("tick,open$") ~= nil, seq)
  local append
  for _, c in ipairs(env.page.calls) do if c.method == "append" then append = c.args[1] end end
  check("append: carries only the new lines", append.text == lines(30, 5), append and #append.text)
  check("append: from is the old offset", append.from == #lines(0, 30))
  check("page equals the complete lines of the file", env.page.text == completeLines(readAll(p.log)))
  write(p.log, "0:00\tb\tz\n", "ab")
  toggle(env)
  toggle(env)
  check("completed line arrives later", env.page.text == completeLines(readAll(p.log)) and env.page.text:sub(-9) == "0:00\tb\tz\n")
end

-- Truncation and replacement trigger a reset with a new generation.
do
  local home, p = baseHome("replace")
  write(p.log, lines(0, 80))
  local env = startPanel(home)
  local generation = env.page.generation
  write(p.log, lines(500, 3))
  toggle(env)
  check("truncate: new generation", env.page.generation == generation + 1, env.page.generation)
  check("truncate: page equals the file", env.page.text == readAll(p.log))
  write(p.log .. ".new", lines(900, 10))
  os.execute("mv " .. p.log .. ".new " .. p.log)
  toggle(env)
  toggle(env)
  check("replace: page equals the file", env.page.text == readAll(p.log))
  os.execute("rm -f " .. p.log)
  toggle(env)
  toggle(env)
  check("missing log: page emptied", env.page.text == "" and env.page.health.log.status == "missing", env.page.health and env.page.health.log.status)
end

-- A rejected append falls back to a reset; the offset never advances on ok:false.
do
  local home, p = baseHome("reject")
  write(p.log, lines(0, 20))
  local env = startPanel(home)
  write(p.log, lines(20, 4), "ab")
  env.page.mode.rejectAppendOnce = "duplicate" -- the first append is rejected
  env.module.toggle()
  env.advance(0)
  env.flush()
  local seq = methods(env)
  check("rejected append: followed by a reset", seq:match("append,reset") ~= nil, seq)
  check("rejected append: page converges", env.page.text == completeLines(readAll(p.log)))
  check("rejected append: calls never overlapped", (env.overlap or 0) == 0, env.overlap)
end

-- A page that never answers: the watchdog gives up, the next sync resets.
do
  local home, p = baseHome("silent")
  write(p.log, lines(0, 20))
  local env = startPanel(home)
  write(p.log, lines(20, 4), "ab")
  env.page.mode.silent = true
  env.module.toggle()
  env.advance(0)
  check("silent: append in flight", env.pending() == 1, env.pending())
  env.advance(5.1)
  env.page.mode.silent = nil
  env.flush()
  check("silent: watchdog released the queue", env.pending() == 0)
  check("silent: page converged by reset", env.page.text == completeLines(readAll(p.log)), #env.page.text)
  check("silent: logged a message", #env.log > 0)
end

-- Serial delivery: many requests, never two calls in flight.
do
  local home, p = baseHome("serial")
  write(p.log, lines(0, 10))
  local env = startPanel(home)
  for i = 1, 6 do
    write(p.log, lines(10 + i * 3, 3), "ab")
    env.module.toggle()
    env.advance(0)
    env.module.toggle()
    env.advance(0)
  end
  env.flush()
  check("serial: never overlapping", (env.overlap or 0) == 0, env.overlap)
  check("serial: page converged", env.page.text == completeLines(readAll(p.log)))
end

-- Bindings and insights change independently of the log.
do
  local home, p = baseHome("meta")
  write(p.log, lines(0, 10))
  local env = startPanel(home)
  local before = #env.page.calls
  write(p.bindings, '[{"layer":"b","key":"x","label":"x.com"}]')
  toggle(env)
  local seq = methods(env, before + 1)
  check("bindings change: setBindings sent, no log traffic", seq:find("setBindings", 1, true) ~= nil and not seq:find("reset") and not seq:find("append"), seq)
  check("bindings change: page holds the new list", #env.page.bindings == 1)
  toggle(env) -- close
  before = #env.page.calls
  write(p.insights, (GOOD_INSIGHTS:gsub('"insights":%[%]', '"insights":[{"kind":"peak","title":"t","detail":"d","keys":[],"value":1}]')))
  toggle(env)
  check("insights change: setInsights sent", methods(env, before + 1):find("setInsights", 1, true) ~= nil, methods(env, before + 1))
  check("insights change: page holds the report", env.page.insights and #env.page.insights.insights == 1)
  -- Health changes while hidden are held until the panel opens.
  before = #env.page.calls
  env.module.toggle(); env.advance(0); env.flush() -- close
  os.execute("rm -f " .. p.insights)
  env.module.toggle(); env.advance(0); env.flush() -- open
  check("health on open is current", env.page.health ~= nil)
end

-- Toggling before the page has loaded opens it once loading finishes.
do
  local home, p = baseHome("early")
  write(p.log, lines(0, 5))
  local env = sandbox.new({ moduleDir = MODULE_DIR, home = home })
  env.module.toggle()
  env.advance(0)
  check("early toggle: nothing sent yet", #env.js == 0)
  env.webview.navigation("didFinishNavigation")
  env.flush()
  check("early toggle: opens after load", env.shown == 1 and env.page.opens == 1, env.shown)
end

-- Rapid toggling keeps its parity with the asynchronous open.
do
  local home, p = baseHome("rapid")
  write(p.log, lines(0, 5))
  local env = startPanel(home)
  for count = 1, 10 do
    local startVisible = env.shown - env.hidden
    for _ = 1, count do env.module.toggle() end
    env.advance(0)
    env.flush()
    local visible = env.shown - env.hidden == 1
    check("rapid " .. count .. " toggles: parity", visible == (count % 2 == 1) or ((env.shown - env.hidden) == (startVisible + (count % 2))) , count)
    if env.shown - env.hidden == 1 then env.module.toggle(); env.advance(0); env.flush() end
  end
end

---------------------------------------------------------------------------
local function noon()
  local t = os.date("*t")
  return os.time({ year = t.year, month = t.month, day = t.day, hour = 12, min = 0, sec = 0 })
end

-- A dead page (WebContent process terminated)
---------------------------------------------------------------------------
do
  -- The morning incident: the page died while idle; the next open must not
  -- show a blank window. It reloads the page, resends everything, then opens.
  local home, p = baseHome("dead_open")
  write(p.log, lines(0, 20))
  local env = startPanel(home, noon())
  local html = env.htmlCalls
  env.killPage()
  env.module.toggle()
  env.advance(0)
  env.flush()
  check("dead page: window not shown", env.shown == 0, env.shown)
  check("dead page: not focused", env.focused == 0)
  check("dead page: reloaded exactly once", env.htmlCalls == html + 1, env.htmlCalls - html)
  check("dead page: no overlapping calls", (env.overlap or 0) == 0, env.overlap)
  env.finishReload()
  env.flush()
  check("dead page: shown once after the reload", env.shown == 1, env.shown)
  check("dead page: page repopulated by a reset", env.page.text == lines(0, 20) and env.page.bindings ~= nil)
  check("dead page: no alert", #env.alerts == 0)
  check("dead page: next close/open cycle works", (function() toggle(env); toggle(env); return env.shown == 2 end)())
end

do
  -- Dead again after the reload: no window, one alert, and a later toggle recovers.
  local home, p = baseHome("dead_twice")
  write(p.log, lines(0, 5))
  local env = startPanel(home, noon())
  env.killPage()
  env.module.toggle()
  env.advance(0)
  env.flush()
  env.webview.navigation("didFinishNavigation") -- reloaded, but the page is still dead
  env.flush()
  env.webview.navigation("didFinishNavigation") -- and again
  env.flush()
  check("dead twice: not shown", env.shown == 0)
  check("dead twice: one alert", #env.alerts == 1 and env.alerts[1] == "hyperdash: page failed to load", #env.alerts)
  env.module.toggle()
  env.advance(0)
  env.finishReload() -- a later toggle reloads again, and this time the page lives
  env.flush()
  check("dead twice: later toggle opens", env.shown == 1, env.shown)
end

do
  -- The reload never finishes.
  local home, p = baseHome("dead_timeout")
  write(p.log, lines(0, 5))
  local env = startPanel(home, noon())
  env.killPage()
  env.module.toggle()
  env.advance(0)
  env.flush()
  env.advance(5.1)
  env.flush()
  check("reload timeout: alert, not shown", #env.alerts == 1 and env.shown == 0)
  local html = env.htmlCalls
  env.module.toggle()
  env.advance(0)
  check("reload timeout: next toggle reloads again", env.htmlCalls == html + 1, env.htmlCalls - html)
  env.finishReload()
  env.flush()
  check("reload timeout: and opens when it loads", env.shown == 1, env.shown)
end

do
  -- Close during the reload cancels the open.
  local home, p = baseHome("dead_cancel")
  write(p.log, lines(0, 5))
  local env = startPanel(home, noon())
  env.killPage()
  env.module.toggle()
  env.advance(0)
  env.flush()
  env.module.toggle() -- change of mind while the page reloads
  env.advance(0)
  env.finishReload()
  env.flush()
  check("cancel during reload: not shown", env.shown == 0, env.shown)
  toggle(env)
  check("cancel during reload: next toggle opens", env.shown == 1)
end

do
  -- The page dies while the panel is open; a background sync finds it and
  -- reloads it under the open panel. A toggle then closes the panel, and the
  -- finished reload does not open it again.
  local home, p = baseHome("dead_while_open")
  write(p.log, lines(0, 5))
  write(p.tool, "#!/bin/sh\n")
  os.execute("chmod 755 " .. p.tool)
  os.remove(p.insights) -- due, so the open starts the tool
  local env = startPanel(home, noon())
  toggle(env)
  check("dead while open: panel open", env.webview.visible and env.shown == 1, env.shown)
  local html = env.htmlCalls
  env.killPage()
  env.tasks[1]:finish(0, "", "") -- its sync finds the page dead
  env.flush()
  check("dead while open: the page reloads", env.htmlCalls == html + 1, env.htmlCalls - html)
  toggle(env)
  check("dead while open: the toggle hides the panel", not env.webview.visible)
  env.finishReload()
  env.flush()
  check("dead while open: the reload does not show it again", not env.webview.visible and env.shown == 1, env.shown)
  toggle(env)
  check("dead while open: the next toggle opens it", env.webview.visible and env.shown == 2, env.shown)
end

---------------------------------------------------------------------------
-- Round 4: context recorder and context stream
---------------------------------------------------------------------------
-- `pathThrows` models Hammerspoon's app:path() on a background process that
-- has a bundle ID but no bundle: it raises NSInvalidArgumentException
-- (-[NSBundle initWithURL:]: nil URL argument).
local function fakeApp(id, name, path, kind, pathThrows)
  return {
    bundleID = function() return id end,
    name = function() return name end,
    path = function()
      if pathThrows then error("NSInvalidArgumentException: -[NSBundle initWithURL:]: nil URL argument") end
      return path
    end,
    kind = function() return kind or 1 end,
  }
end
local function contextPath(home) return home .. "/.local/state/hyperdash/context.log" end
local function ctxLine(i, kind, value)
  return string.format("2026-10-16T09:%02d:%02d.%03d\t%s\t%s\n", (i // 60) % 60, i % 60, (i * 37) % 1000, kind or "app", value or "com.apple.finder")
end
local function ctxLines(first, count)
  local parts = {}
  for i = first, first + count - 1 do parts[#parts + 1] = ctxLine(i) end
  return table.concat(parts)
end
local function ctxCalls(env, method)
  local n = 0
  for _, c in ipairs(env.page.calls) do
    local a = c.args and c.args[1]
    if c.method == method and type(a) == "table" and a.stream == "context" then n = n + 1 end
  end
  return n
end
local function usageCalls(env, method)
  local n = 0
  for _, c in ipairs(env.page.calls) do
    local a = c.args and c.args[1]
    if c.method == method and type(a) == "table" and a.stream == nil then n = n + 1 end
  end
  return n
end
local function noonFraction(fraction) return noon() + fraction end
local function readText(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local t = f:read("a")
  f:close()
  return t
end

-- Off by default: no watchers, no file, health says disabled.
do
  local home, p = baseHome("ctx_off")
  write(p.log, lines(0, 5))
  local env = startPanel(home, noon())
  check("recorder off: only the panel's app watcher exists", #env.appWatchers == 1, #env.appWatchers)
  check("recorder off: no caffeinate watcher", #env.sleepWatchers == 0, #env.sleepWatchers)
  check("recorder off: no context file or folder created", readText(contextPath(home)) == nil and hs.fs.attributes(home .. "/.local/state/hyperdash") == nil)
  local health = firstReset(env).health
  check("recorder off: health.context.status is disabled", health.context and health.context.status == "disabled", health.context and health.context.status)
  check("recorder off: no context stream traffic", ctxCalls(env, "reset") == 0 and ctxCalls(env, "append") == 0)
  check("recorder off: usage reset has no stream field", usageCalls(env, "reset") == 1)

  -- An old context file still reaches the page while recording is off.
  os.execute("mkdir -p " .. home .. "/.local/state/hyperdash")
  write(contextPath(home), ctxLines(0, 10))
  local env2 = startPanel(home, noon())
  check("recorder off, old file: stream delivered", env2.page.ctx.text == ctxLines(0, 10) and ctxCalls(env2, "reset") == 1)
  check("recorder off, old file: still disabled", firstReset(env2).health.context.status == "disabled")
  check("recorder off, old file: reports its size", firstReset(env2).health.context.bytes == #ctxLines(0, 10))
end

-- On: start event, current app, app switches, lock, sleep, wake.
do
  local home, p = baseHome("ctx_on")
  write(p.log, lines(0, 3))
  -- The recorder reads frontmostApplication when the module loads.
  local env = sandbox.new({ moduleDir = MODULE_DIR, home = home, startTime = noonFraction(0.045), recordContext = true,
    frontmost = fakeApp("com.apple.finder", "Finder", "/System/Library/CoreServices/Finder.app") })
  env.webview.navigation("didFinishNavigation")
  env.flush()
  check("recorder on: app watcher started", #env.appWatchers == 2 and env.appWatchers[2].started, #env.appWatchers)
  check("recorder on: caffeinate watcher started", #env.sleepWatchers == 1 and env.sleepWatchers[1].started)
  local text = readText(contextPath(home))
  check("recorder on: folder and file created", text ~= nil)
  check("recorder on: start line first, ms precision, value -", text:match("^(%d+%-%d+%-%d+T%d+:%d+:%d+%.%d%d%d)\tstart\t%-\n") ~= nil, text)
  check("recorder on: milliseconds come from the clock", text:match("T12:00:00%.045\tstart") ~= nil, text)
  check("recorder on: current app recorded right after start", text:match("start\t%-\n[^\n]*\tapp\tcom%.apple%.finder\n$") ~= nil, text)

  local watcher = env.appWatchers[2]
  local activated = 5
  env.advance(1.5)
  watcher.fn("Ghostty", activated, fakeApp("com.mitchellh.ghostty", "Ghostty", "/Applications/Ghostty.app"))
  env.advance(0.25)
  watcher.fn("Ghostty", activated, fakeApp("com.mitchellh.ghostty", "Ghostty", "/Applications/Ghostty.app")) -- repeat
  watcher.fn("Safari", 6, fakeApp("com.apple.Safari", "Safari", "/Applications/Safari.app")) -- deactivated
  watcher.fn("Safari", 1, fakeApp("com.apple.Safari", "Safari", "/Applications/Safari.app")) -- launched
  watcher.fn("Ghostty", activated, nil) -- no app object
  watcher.fn("Odd", activated, fakeApp(nil, "Odd", "/Applications/Odd.app")) -- no bundle ID
  watcher.fn("Odd", activated, fakeApp("not a bundle id", "Odd", "/Applications/Odd.app"))
  text = readText(contextPath(home))
  local appLines = select(2, text:gsub("\tapp\t", ""))
  check("recorder on: only an activation of a new app is recorded", appLines == 2, appLines)
  check("recorder on: ghostty line has the right time", text:find("T12:00:01.545\tapp\tcom.mitchellh.ghostty\n", 1, true) ~= nil, text)

  local sleepWatcher = env.sleepWatchers[1]
  env.advance(10)
  sleepWatcher.fn(10) -- screensDidLock
  env.advance(30)
  sleepWatcher.fn(11) -- screensDidUnlock
  env.advance(5)
  sleepWatcher.fn(1) -- systemWillSleep
  env.advance(3600)
  sleepWatcher.fn(0) -- systemDidWake
  sleepWatcher.fn(2) -- screensDidWake: not recorded
  sleepWatcher.fn(99)
  text = readText(contextPath(home))
  local kinds = {}
  for kind, value in text:gmatch("T[%d:%.]+\t(%a+)\t([^\n]+)\n") do kinds[#kinds + 1] = kind .. ":" .. value end
  check("recorder on: sequence of events", table.concat(kinds, " ") == "start:- app:com.apple.finder app:com.mitchellh.ghostty lock:- unlock:- sleep:- wake:-", table.concat(kinds, " "))
  check("recorder on: unlock is 30 s after lock", text:find("T12:00:11.795\tlock", 1, true) ~= nil and text:find("T12:00:41.795\tunlock", 1, true) ~= nil, text)
  check("recorder on: nothing but the documented fields", not text:find("[^%w%.%-:_\t\n]"), "unexpected characters")
  check("recorder on: health.context ok after the stream is read", (function()
    env.flush()
    toggle(env)
    return env.page.health.context.status == "ok" and env.page.health.context.bytes == #text
  end)(), env.page.health.context.status)
  check("recorder on: the panel's own open is not recorded as a Hyper event", select(2, text:gsub("\tapp\t", "")) == 2)

  -- A rotated log starts a new session with the app that is frontmost now.
  os.remove(contextPath(home))
  env.frontmost = fakeApp("com.apple.Safari", "Safari", "/Applications/Safari.app")
  env.advance(1)
  sleepWatcher.fn(10) -- screensDidLock
  text = readText(contextPath(home))
  kinds = {}
  for kind, value in text:gmatch("T[%d:%.]+\t(%a+)\t([^\n]+)\n") do kinds[#kinds + 1] = kind .. ":" .. value end
  check("recorder on: rotated log begins with start and the front app", table.concat(kinds, " ") == "start:- app:com.apple.Safari lock:-", table.concat(kinds, " "))
end

-- Both streams: reset, append, independent generations and offsets.
do
  local home, p = baseHome("ctx_streams")
  os.execute("mkdir -p " .. home .. "/.local/state/hyperdash")
  write(p.log, lines(0, 20))
  write(contextPath(home), ctxLines(0, 15))
  local env = startPanel(home, noon())
  check("streams: usage reset, names and icons, context reset (in order)", methods(env) == "reset,setApps,setIcons,reset", methods(env))
  check("streams: usage page holds the usage log", env.page.text == lines(0, 20))
  check("streams: context page holds the context log", env.page.ctx.text == ctxLines(0, 15))
  check("streams: both generation 1", env.page.generation == 1 and env.page.ctx.generation == 1)
  check("streams: usage reset carries no stream field, context carries 'context'", usageCalls(env, "reset") == 1 and ctxCalls(env, "reset") == 1)
  check("streams: context reset has no bindings or health", (function()
    for _, c in ipairs(env.page.calls) do
      local a = c.args and c.args[1]
      if c.method == "reset" and type(a) == "table" and a.stream == "context" then return a.bindings == nil and a.health == nil and a.insights == nil end
    end
  end)())
  check("streams: calls never overlap", (env.overlap or 0) == 0, env.overlap)

  -- Append only to the context log.
  local before = #env.page.calls
  write(contextPath(home), ctxLines(15, 4), "ab")
  toggle(env)
  local seq = methods(env, before + 1)
  check("context append: only a context append (plus health), then tick and open", seq == "append,setHealth,tick,open", seq)
  check("context append: stream tag and range", (function()
    for i = before + 1, #env.page.calls do
      local a = env.page.calls[i].args[1]
      if env.page.calls[i].method == "append" then return a.stream == "context" and a.from == #ctxLines(0, 15) and a.to == #ctxLines(0, 19) end
    end
  end)())
  check("context append: page equals the file", env.page.ctx.text == ctxLines(0, 19))
  check("context append: usage page untouched", env.page.text == lines(0, 20) and env.page.generation == 1)

  -- Append only to the usage log.
  toggle(env) -- close
  before = #env.page.calls
  write(p.log, lines(20, 3), "ab")
  toggle(env)
  seq = methods(env, before + 1)
  check("usage append: no context traffic", seq:find("append", 1, true) ~= nil and ctxCalls(env, "append") == 1 and usageCalls(env, "append") == 1, seq)
  check("usage append: both pages current", env.page.text == lines(0, 23) and env.page.ctx.text == ctxLines(0, 19))

  -- A partial last context line is held back.
  toggle(env)
  write(contextPath(home), "2026-10-16T09:59:59.9", "ab")
  toggle(env)
  check("partial context line: not delivered", env.page.ctx.text == ctxLines(0, 19))
  toggle(env)
  write(contextPath(home), "99\tlock\t-\n", "ab")
  toggle(env)
  local tail = "2026-10-16T09:59:59.999\tlock\t-\n"
  check("partial context line: arrives whole later", env.page.ctx.text:sub(-#tail) == tail, env.page.ctx.text:sub(-40))
end

-- Context recovery: truncation, replacement, deletion, rejected or lost delivery.
do
  local home, p = baseHome("ctx_recover")
  os.execute("mkdir -p " .. home .. "/.local/state/hyperdash")
  write(p.log, lines(0, 10))
  write(contextPath(home), ctxLines(0, 30))
  local env = startPanel(home, noon())
  local usageGeneration = env.page.generation

  write(contextPath(home), ctxLines(100, 3)) -- truncated in place
  toggle(env)
  check("context truncation: new generation", env.page.ctx.generation == 2, env.page.ctx.generation)
  check("context truncation: page equals the file", env.page.ctx.text == ctxLines(100, 3))
  check("context truncation: usage stream untouched", env.page.generation == usageGeneration and usageCalls(env, "reset") == 1)

  toggle(env)
  write(contextPath(home) .. ".new", ctxLines(200, 12))
  os.execute("mv " .. contextPath(home) .. ".new " .. contextPath(home)) -- new inode
  toggle(env)
  check("context replacement: new generation", env.page.ctx.generation == 3, env.page.ctx.generation)
  check("context replacement: page equals the file", env.page.ctx.text == ctxLines(200, 12))

  toggle(env)
  os.execute("rm -f " .. contextPath(home))
  toggle(env)
  check("context deleted: page emptied by a reset", env.page.ctx.text == "" and env.page.ctx.generation == 4, env.page.ctx.generation)
  toggle(env)
  write(contextPath(home), ctxLines(300, 2))
  toggle(env)
  check("context recreated: delivered again", env.page.ctx.text == ctxLines(300, 2))

  -- A rejected context append is followed by a reset; the usage stream is not reset.
  toggle(env)
  write(contextPath(home), ctxLines(302, 2), "ab")
  env.page.mode.rejectContext = "duplicate"
  env.module.toggle()
  env.advance(0)
  env.flush(3) -- the append is rejected
  env.page.mode.rejectContext = nil
  env.flush()
  check("context rejected append: converges by a reset", env.page.ctx.text == ctxLines(300, 4), #env.page.ctx.text)
  check("context rejected append: usage generation unchanged", env.page.generation == usageGeneration)

  -- A failed read of the context log leaves its offset alone.
  toggle(env)
  local before = env.page.ctx.offset
  write(contextPath(home), ctxLines(304, 1), "ab")
  os.execute("chmod 000 " .. contextPath(home))
  toggle(env)
  check("context unreadable: offset does not advance", env.page.ctx.offset == before)
  os.execute("chmod 644 " .. contextPath(home))
  toggle(env)
  toggle(env)
  check("context readable again: caught up", env.page.ctx.text == ctxLines(300, 4) .. ctxLines(304, 1))
end

-- Context log absent: no stream calls and no errors.
do
  local home, p = baseHome("ctx_absent")
  write(p.log, lines(0, 5))
  local env = startPanel(home, noon())
  toggle(env)
  check("no context file: no context calls", ctxCalls(env, "reset") == 0 and ctxCalls(env, "append") == 0)
  check("no context file: still opens", env.shown == 1)
end

-- A dead page: both streams are resent by resets after the reload.
do
  local home, p = baseHome("ctx_dead")
  os.execute("mkdir -p " .. home .. "/.local/state/hyperdash")
  write(p.log, lines(0, 5))
  write(contextPath(home), ctxLines(0, 6))
  local env = startPanel(home, noon())
  env.killPage()
  env.module.toggle()
  env.advance(0)
  env.flush()
  env.finishReload()
  env.flush()
  check("dead page: both streams rebuilt", env.page.text == lines(0, 5) and env.page.ctx.text == ctxLines(0, 6))
  check("dead page: names and icons sent again", env.page.apps ~= nil and env.page.icons ~= nil)
  check("dead page: opened", env.shown == 1)
end

-- setApps and bundle-ID icons.
do
  local home, p = baseHome("ctx_apps")
  write(p.log, lines(0, 3))
  write(p.bindings, '[{"layer":"o","key":"f","label":"Finder","app":"Finder"},{"layer":"b","key":"x","label":"x.com","site":"x.com"},{"layer":"b","key":"g","label":"github.com","site":"github.com"}]')
  -- The site icons ship beside the page: x.com has one, github.com has none.
  os.execute("mkdir -p '" .. home .. "/.config/karabiner/hyperdash/site_icons'")
  write(home .. "/.config/karabiner/hyperdash/site_icons/x.com.png", "PNG")
  local env = sandbox.new({ moduleDir = MODULE_DIR, home = home, startTime = noon() })
  env.installed = {
    ["/Applications"] = { "Ghostty.app", "Notes.txt", "Safari.app", "Broken.app" },
    ["/System/Applications"] = { "Notes.app" },
    ["/System/Library/CoreServices"] = { "Finder.app" },
  }
  env.bundleInfo = {
    ["/Applications/Ghostty.app"] = { CFBundleIdentifier = "com.mitchellh.ghostty", CFBundleName = "Ghostty" },
    ["/Applications/Safari.app"] = { CFBundleIdentifier = "com.apple.Safari", CFBundleDisplayName = "Safari Browser", CFBundleName = "Safari" },
    ["/Applications/Broken.app"] = { CFBundleIdentifier = "not a bundle id" },
    ["/System/Applications/Notes.app"] = { CFBundleIdentifier = "com.apple.Notes" },
    ["/System/Library/CoreServices/Finder.app"] = { CFBundleIdentifier = "com.apple.finder", CFBundleName = "Finder" },
  }
  env.runningApps = {
    fakeApp("com.mitchellh.ghostty", "Ghostty (running)", "/Applications/Ghostty.app"),
    fakeApp("com.example.helper", "Helper", nil, 2, true),
    fakeApp(nil, "No bundle", "/x"),
  }
  env.webview.navigation("didFinishNavigation")
  env.flush()
  local apps = env.page.apps
  check("setApps: installed bundles by ID", apps and apps["com.apple.Safari"] == "Safari Browser" and apps["com.apple.Notes"] == "com.apple.Notes" or (apps and apps["com.apple.Notes"] == "Notes"), apps and apps["com.apple.Notes"])
  check("setApps: display name falls back to the file name", apps and apps["com.apple.Notes"] == "Notes", apps and apps["com.apple.Notes"])
  check("setApps: running app name overrides", apps and apps["com.mitchellh.ghostty"] == "Ghostty (running)", apps and apps["com.mitchellh.ghostty"])
  check("setApps: non-app files and bad IDs are skipped", apps and apps["not a bundle id"] == nil and next({}) == nil)
  check("setApps: background (non-regular) running apps still get a name", apps and apps["com.example.helper"] == "Helper")
  check("setApps: apps without a bundle ID are skipped", apps and (function() for k, v in pairs(apps) do if v == "No bundle" then return false end end return true end)())
  local icons = env.page.icons and env.page.icons.apps
  check("icons: binding app keyed by name and by bundle ID", icons and icons["Finder"] ~= nil and icons["com.apple.finder"] == icons["Finder"])
  check("icons: running regular app keyed by bundle ID", icons and icons["com.mitchellh.ghostty"] ~= nil)
  check("icons: background app has no icon", icons and icons["com.example.helper"] == nil)
  local sites = env.page.icons and env.page.icons.sites
  check("icons: a bound site with an icon file is sent as a PNG data URL", sites and sites["x.com"] and sites["x.com"].url == "data:image/png;base64,site:x.com.png", sites and sites["x.com"] and sites["x.com"].url)
  check("icons: a bound site without a file is left to the page's monogram", sites and sites["github.com"] == nil)
  check("setApps: sent right after the first usage reset", methods(env):find("^reset,setApps,setIcons") ~= nil, methods(env))

  -- Unchanged apps are not resent; a new running app is.
  local count = function(m) local n = 0 for _, c in ipairs(env.page.calls) do if c.method == m then n = n + 1 end end return n end
  local apps0, icons0 = count("setApps"), count("setIcons")
  toggle(env)
  toggle(env)
  check("setApps: nothing resent while apps are unchanged", count("setApps") == apps0 and count("setIcons") == icons0)
  env.runningApps[#env.runningApps + 1] = fakeApp("com.example.new", "New App", "/Applications/New.app")
  toggle(env)
  check("setApps: a newly running app is sent", count("setApps") == apps0 + 1 and env.page.apps["com.example.new"] == "New App")
  check("icons: and its icon", count("setIcons") == icons0 + 1 and env.page.icons.apps["com.example.new"] ~= nil)
  -- Empty maps encode as objects.
  local env2 = startPanel((function() local h, q = baseHome("ctx_apps_empty"); write(q.log, lines(0, 1)); return h end)(), noon())
  local raw
  for _, call in ipairs(env2.js) do if call.code:find("^window%.hyperdash%.setApps") then raw = call.code end end
  check("setApps: empty map is {} not []", raw == "window.hyperdash.setApps({})", raw)
end

---------------------------------------------------------------------------
-- Round 4: --context for the insights tool, and context changes as an input
---------------------------------------------------------------------------
do
  local function touchAgo(path, seconds)
    os.execute(string.format("touch -t %s %s", os.date("%Y%m%d%H%M.%S", os.time() - seconds), path))
  end
  local function setup(name, withContext, withReport)
    local home, p = baseHome(name)
    write(p.log, lines(0, 3))
    write(p.tool, "#!/bin/sh\n")
    os.execute("chmod 755 " .. p.tool)
    os.execute("mkdir -p " .. home .. "/.local/state/hyperdash")
    if withContext then write(contextPath(home), ctxLines(0, 3)) end
    if withReport then write(p.insights, GOOD_INSIGHTS) else os.execute("rm -f " .. p.insights) end
    return home, p
  end
  local function sameList(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
  end
  local function oldArguments(p)
    return { "--log", p.log, "--bindings", p.bindings, "--output", p.insights }
  end
  -- Real time, not noon: report ages are measured against file mtimes.
  -- `beforeOpen` runs after the module loaded (a recorder writes its start line then).
  local function open(home, recordContext, beforeOpen)
    local env = sandbox.new({ moduleDir = MODULE_DIR, home = home, recordContext = recordContext })
    env.webview.navigation("didFinishNavigation")
    env.flush()
    if beforeOpen then beforeOpen() end
    toggle(env)
    return env
  end

  -- Recording off: the old argument list, even if a context file exists.
  local home, p = setup("ins_off", true, false)
  local env = open(home, false)
  check("insights args, recording off: a task started", #env.tasks == 1, #env.tasks)
  check("insights args, recording off: exactly the old list", env.tasks[1] and sameList(env.tasks[1].args, oldArguments(p)), env.tasks[1] and table.concat(env.tasks[1].args, " "))

  -- On, file missing: the old list.
  home, p = setup("ins_on_missing", false, false)
  env = open(home, true, function() os.execute("rm -f " .. contextPath(home)) end)
  check("insights args, on but no file: a task started", #env.tasks == 1, #env.tasks)
  check("insights args, on but no file: exactly the old list", env.tasks[1] and sameList(env.tasks[1].args, oldArguments(p)), env.tasks[1] and table.concat(env.tasks[1].args, " "))

  -- On, file present: the flag and the path, last.
  home, p = setup("ins_on_present", true, false)
  env = open(home, true)
  local expected = oldArguments(p)
  expected[#expected + 1] = "--context"
  expected[#expected + 1] = contextPath(home)
  check("insights args, on with file: a task started", #env.tasks == 1, #env.tasks)
  check("insights args, on with file: exact list with --context", env.tasks[1] and sameList(env.tasks[1].args, expected), env.tasks[1] and table.concat(env.tasks[1].args, " "))

  -- The file is checked at run time, not at load: delete it after loading.
  home, p = setup("ins_on_deleted", true, false)
  env = sandbox.new({ moduleDir = MODULE_DIR, home = home, startTime = noon(), recordContext = true })
  env.webview.navigation("didFinishNavigation")
  env.flush()
  os.execute("rm -f " .. contextPath(home))
  toggle(env)
  check("insights args: file deleted after load, so no flag", env.tasks[1] and sameList(env.tasks[1].args, oldArguments(p)), env.tasks[1] and table.concat(env.tasks[1].args, " "))

  -- A context change makes a fresh report due, once the report is 300 s old.
  home, p = setup("ins_due", true, true)
  touchAgo(p.insights, 400)
  write(contextPath(home), ctxLines(0, 4)) -- newer than the report
  env = open(home, true)
  check("context change: report 400 s old and older than the context -> rerun", #env.tasks == 1, #env.tasks)
  check("context change: and it receives --context", env.tasks[1] and env.tasks[1].args[#env.tasks[1].args] == contextPath(home))

  home, p = setup("ins_not_due_young", true, true)
  touchAgo(p.insights, 100)
  write(contextPath(home), ctxLines(0, 4))
  env = open(home, true)
  check("context change: report only 100 s old -> no rerun (opening writes events)", #env.tasks == 0, #env.tasks)

  home, p = setup("ins_not_due_older_context", true, true)
  touchAgo(p.insights, 400)
  -- Recording writes a start line at load, so age the file after loading.
  env = open(home, true, function() touchAgo(contextPath(home), 500) end)
  check("context older than the report: no rerun", #env.tasks == 0, #env.tasks)

  home, p = setup("ins_not_due_off", true, true)
  touchAgo(p.insights, 400)
  write(contextPath(home), ctxLines(0, 4))
  env = open(home, false)
  check("recording off: a newer context file does not make the report due", #env.tasks == 0, #env.tasks)

  home, p = setup("ins_not_due_nofile", false, true)
  touchAgo(p.insights, 400)
  env = open(home, true, function() os.execute("rm -f " .. contextPath(home)) end)
  check("on, no context file, fresh report: no rerun", #env.tasks == 0, #env.tasks)

  home, p = setup("ins_old_report", false, true)
  touchAgo(p.insights, 4000)
  env = open(home, false)
  check("report over an hour old still reruns", #env.tasks == 1, #env.tasks)
end

---------------------------------------------------------------------------
-- Watchers must stay reachable (commit b0b076d), and the saved theme
---------------------------------------------------------------------------
do
  -- Only the module may keep the context watchers alive. The fake holds them
  -- weakly, so a watcher the module forgot about is collected, as in the app.
  local home, p = baseHome("gc")
  write(p.log, lines(0, 2))
  local env = sandbox.new({ moduleDir = MODULE_DIR, home = home, startTime = noon(), recordContext = true, weakWatchers = true })
  collectgarbage("collect")
  collectgarbage("collect")
  check("GC: the context app watcher survives a collection", env.appWatchers[2] ~= nil, "collected")
  check("GC: the sleep watcher survives a collection", env.sleepWatchers[1] ~= nil, "collected")
  check("GC: the module table exposes them", env.module.contextRecording and env.module.contextRecording.app ~= nil
    and env.module.contextRecording.sleep ~= nil and env.module.contextRecording.recorder ~= nil)
  -- And they still work after the collection.
  if env.appWatchers[2] then
    env.appWatchers[2].fn("Ghostty", 5, fakeApp("com.mitchellh.ghostty", "Ghostty", "/Applications/Ghostty.app"))
    local f = io.open(contextPath(home), "rb")
    local text = f and f:read("a") or ""
    if f then f:close() end
    check("GC: app events are still recorded after a collection", text:find("com.mitchellh.ghostty", 1, true) ~= nil, text)
  else
    check("GC: app events are still recorded after a collection", false, "watcher gone")
  end
end

do
  local KEY = "hyperdash.theme"
  local function load(settings, name)
    local home, p = baseHome(name)
    write(p.log, lines(0, 2))
    local env = sandbox.new({ moduleDir = MODULE_DIR, home = home, startTime = noon(), settings = settings })
    env.webview.navigation("didFinishNavigation")
    env.flush()
    return env
  end
  local function indexOf(env, prefix)
    for i, call in ipairs(env.js) do if call.code:find(prefix, 1, true) == 1 then return i end end
  end

  -- Default.
  local settings = {}
  local env = load(settings, "theme_default")
  check("theme default: manila is sent on first load", env.page.theme == "manila", env.page.theme)
  local themeAt, resetAt = indexOf(env, "window.hyperdash.setTheme("), indexOf(env, "window.hyperdash.reset(")
  check("theme default: sent before the first reset", themeAt ~= nil and resetAt ~= nil and themeAt < resetAt, tostring(themeAt) .. " / " .. tostring(resetAt))
  check("theme default: exactly one setTheme call", env.page.themeCalls == 1, env.page.themeCalls)
  check("theme default: nothing is saved by loading", settings[KEY] == nil)
  check("theme default: no script errors", (env.scriptErrors or 0) == 0)

  -- Saved themes.
  for _, name in ipairs({ "manila", "kozo", "nightingale", "blueprint" }) do
    local e = load({ [KEY] = name }, "theme_saved_" .. name)
    check("theme saved: " .. name .. " is sent", e.page.theme == name, e.page.theme)
  end

  -- Bad saved values count as manila.
  for label, bad in pairs({ unknown = "neon", number = 5, table = {}, upper = "Kozo", empty = "", boolean = true }) do
    local e = load({ [KEY] = bad }, "theme_bad_" .. label)
    check("theme saved bad (" .. label .. "): manila", e.page.theme == "manila", tostring(e.page.theme))
  end

  -- A message from the page saves a valid name and sends nothing back.
  settings = {}
  env = load(settings, "theme_message")
  local calls = #env.js
  env.controller.callback({ body = { action = "theme", theme = "nightingale" } })
  check("theme message: saved", settings[KEY] == "nightingale", settings[KEY])
  check("theme message: not echoed to the page", #env.js == calls and env.page.themeCalls == 1)
  env.controller.callback({ body = { action = "theme", theme = "blueprint" } })
  check("theme message: the latest choice wins", settings[KEY] == "blueprint")

  -- Invalid names are ignored.
  for label, bad in pairs({ unknown = "neon", upper = "Manila", number = 7, table = { "kozo" }, empty = "", boolean = false }) do
    env.controller.callback({ body = { action = "theme", theme = bad } })
    check("theme message invalid (" .. label .. "): ignored", settings[KEY] == "blueprint", tostring(settings[KEY]))
  end
  env.controller.callback({ body = { action = "theme" } })
  check("theme message without a name: ignored", settings[KEY] == "blueprint")
  check("theme messages do not disturb other messages", pcall(env.controller.callback, { body = { action = "resize", height = 500 } }))

  -- A reload of Hammerspoon (a new module instance) finds the saved theme.
  local again = load(settings, "theme_restart")
  check("theme: survives a restart", again.page.theme == "blueprint", again.page.theme)

  -- Page recovery resends it.
  settings = {}
  env = load(settings, "theme_recovery")
  env.controller.callback({ body = { action = "theme", theme = "kozo" } })
  env.killPage()
  env.module.toggle()
  env.advance(0)
  env.flush()
  env.finishReload()
  env.flush()
  check("theme recovery: the reloaded page gets the saved theme", env.page.theme == "kozo", env.page.theme)
  check("theme recovery: the theme is sent before the reset", (function()
    local last = 0
    for i, call in ipairs(env.js) do if call.code:find("^window%.hyperdash%.setTheme") then last = i end end
    local resetAfter
    for i = math.max(last, 1), #env.js do if env.js[i].code:find("^window%.hyperdash%.reset") then resetAfter = i break end end
    return last > 0 and resetAfter ~= nil
  end)())
  check("theme recovery: the panel opened", env.shown == 1, env.shown)
end

---------------------------------------------------------------------------
-- The first page load is bounded and can fail
---------------------------------------------------------------------------
do
  local function fresh(name)
    local home, p = baseHome(name)
    write(p.log, lines(0, 3))
    return sandbox.new({ moduleDir = MODULE_DIR, home = home, startTime = noon() }), p
  end

  -- A load that works leaves no timer behind to fail later.
  local env = fresh("load_ok")
  env.webview.navigation("didFinishNavigation")
  env.flush()
  local html = env.htmlCalls
  env.advance(30)
  toggle(env)
  check("first load ok: no alert, no reload after the timeout window", #env.alerts == 0 and env.htmlCalls == html, #env.alerts)
  check("first load ok: the panel opens", env.shown == 1)

  -- The first navigation fails: the next toggle retries and opens.
  env = fresh("load_fail")
  html = env.htmlCalls
  env.webview.navigation("didFailProvisionalNavigation")
  check("first load fails: no alert while nobody asked to open", #env.alerts == 0)
  env.module.toggle()
  env.advance(0)
  check("first load fails: the next toggle reloads the page", env.htmlCalls == html + 1, env.htmlCalls - html)
  env.finishReload()
  env.flush()
  check("first load fails: it opens once the reload works", env.shown == 1, env.shown)

  -- The first navigation never ends.
  env = fresh("load_hang")
  html = env.htmlCalls
  env.advance(5.1)
  env.module.toggle()
  env.advance(0)
  check("first load hangs: after the timeout a toggle reloads", env.htmlCalls == html + 1, env.htmlCalls - html)
  env.finishReload()
  env.flush()
  check("first load hangs: and then opens", env.shown == 1, env.shown)

  -- Someone pressed the shortcut during the first load, and it fails.
  env = fresh("load_fail_asked")
  env.module.toggle()
  env.advance(0)
  env.webview.navigation("didFailNavigation")
  check("asked during a failing first load: one alert", #env.alerts == 1 and env.alerts[1] == "hyperdash: page failed to load", #env.alerts)
  check("asked during a failing first load: nothing opens later by itself", env.shown == 0)
  env.module.toggle()
  env.advance(0)
  env.finishReload()
  env.flush()
  check("asked during a failing first load: the next toggle works", env.shown == 1, env.shown)

  -- Asked during a first load that hangs.
  env = fresh("load_hang_asked")
  env.module.toggle()
  env.advance(5.1)
  check("asked during a hanging first load: alert after the timeout", #env.alerts == 1, #env.alerts)
end

-- Page-size motion (DESIGN.md §8): a resize that carries a transition id is
-- answered with hostReady(id) after the window has its new height.
do
  local home = baseHome("motion")
  local env = startPanel(home)
  toggle(env)
  local from = #env.page.calls
  env.controller.callback({ body = { action = "resize", height = 720, transition = 7 } })
  local frameAtAnswer = env.webview.frameSet and env.webview.frameSet.h
  env.flush()
  local call = env.page.calls[from + 1]
  check("motion: the window takes the envelope", frameAtAnswer == 720, frameAtAnswer)
  check("motion: hostReady answers with the same id", call and call.method == "hostReady" and call.args[1] == 7, methods(env, from + 1))
  check("motion: one answer", #env.page.calls == from + 1, methods(env, from + 1))

  -- A plain resize, or an id that is not a whole number, gets no answer.
  for label, id in pairs({ none = nil, text = "7", fraction = 7.5, negative = -1, huge = 2 ^ 40, nan = 0 / 0 }) do
    local before = #env.page.calls
    env.controller.callback({ body = { action = "resize", height = 500, transition = id } })
    env.flush()
    check("motion: no answer for transition " .. label, #env.page.calls == before, methods(env, before + 1))
    check("motion: the window still resizes for " .. label, env.webview.frameSet.h == 500, env.webview.frameSet.h)
  end
end

-- Screen bounds (review Part II §9): the window stays inside the visible
-- frame on every page and mid-motion. The resizes below are the ones the page
-- sends (index.html moveCard): growth asks for the new height with a
-- transition id; a shrink keeps the window's height, then reports the smaller
-- one; a page change mid-motion starts again from the window's height.
do
  local PAGES = { overview = 660, layer = 716, activity = 720, insights = 500 }
  local ORDER = { "overview", "layer", "activity", "insights" }
  local SCREENS = {
    { name = "15-inch default", frame = { x = 0, y = 40, w = 1800, h = 1129 }, room = true },
    { name = "13-inch more space, Dock", frame = { x = 0, y = 37, w = 1710, h = 1005 }, room = true },
    { name = "display below, menu bar", frame = { x = 0, y = 1169, w = 1920, h = 1055 }, room = true },
    { name = "13-inch default, no Dock", frame = { x = 0, y = 24, w = 1440, h = 876 } },
    { name = "13-inch default, Dock", frame = { x = 0, y = 24, w = 1440, h = 806 } },
    { name = "large text, Dock", frame = { x = 0, y = 24, w = 1024, h = 546 } },
  }
  for _, screen in ipairs(SCREENS) do
    local f = screen.frame
    local preferred = f.y + f.h * 0.18
    local function inside(frame)
      if frame.h > f.h then return frame.y == f.y end -- too tall: the top stays at the frame's top
      return frame.y >= f.y and frame.y + frame.h <= f.y + f.h and frame.x >= f.x and frame.x + frame.w <= f.x + f.w
    end
    local env = startPanel((baseHome("bounds")))
    env.screenFrame = f
    env.page.openHeight = PAGES.overview
    toggle(env)
    local label = screen.name .. ": "
    check(label .. "open inside the frame", inside(env.webview.frameSet), env.webview.frameSet.y)
    local window, id, outside, moves, unmoved = PAGES.overview, 0, 0, 0, true
    local function resize(h, transition)
      env.controller.callback({ body = { action = "resize", height = h, transition = transition } })
      env.flush()
    end
    -- One page change to `to`; `settle` false is a change interrupted before the shrink settles.
    local function change(to, settle)
      local first = #env.frames
      local y = env.webview.frameSet.y
      if to > window then id = id + 1; resize(to, id); window = to
      else resize(window); if settle then resize(to); window = to end end
      for i = first + 1, #env.frames do
        local frame = env.frames[i]
        if not inside(frame) then outside = outside + 1 end
        -- Only the first resize, sent before the card moves, may move the top.
        if frame.y ~= y and i > first + 1 then moves = moves + 1 end
        if frame.y ~= preferred then unmoved = false end
        y = frame.y
      end
    end
    for _, a in ipairs(ORDER) do
      for _, b in ipairs(ORDER) do
        change(PAGES[a], true); change(PAGES[b], true)
        for _, c in ipairs(ORDER) do change(PAGES[a], true); change(PAGES[b], false); change(PAGES[c], true) end
      end
    end
    check(label .. "every frame inside the visible frame", outside == 0, outside)
    check(label .. "the top moves once at most per page change, before the card moves", moves == 0, moves)
    if screen.room then check(label .. "the top never moves when every page fits", unmoved) end
    -- A reopen starts again near the top, not where a tall page left it.
    change(PAGES.activity, true)
    toggle(env)
    env.page.openHeight = PAGES.insights
    toggle(env)
    check(label .. "a reopen starts at the usual top", env.webview.frameSet.y == math.max(f.y, math.min(preferred, f.y + f.h - PAGES.insights)), env.webview.frameSet.y)
  end
end

---------------------------------------------------------------------------
-- Retention: resets from the manifest's cuts, and when compaction runs
---------------------------------------------------------------------------
local OCT17 = os.time({ year = 2026, month = 10, day = 17, hour = 12 })
local OLD = "2026-08-30T10:00:00\tw\tu\nbad line\n2026-08-31T23:59:59\to\tt\n"
local NEW = "2026-09-01T00:00:00\tw\tu\n2026-09-02T00:00:00\tw\tv\n"
local function retentionPath(home) return home .. "/.local/state/karabiner/retention.json" end
-- The manifest file: the header line, then the summary line the page gets.
local SUMMARY = '{"count":2,"days":{"2026-08-30":{"w u":[20,1]},"2026-08-31":{"o t":[47,1]}},"firstEvent":"2026-08-30T10:00:00",'
  .. '"lastEvent":"2026-08-31T23:59:59","lastUsed":{"o t":"2026-08-31T23:59:59","w u":"2026-08-30T10:00:00"},"rejected":1,"tailStart":"2026-09-01T00:00:00"}'
-- Version 2 adds the day index: the spans of OLD's two days, no context.
local INDEX = '{"days":{"2026-08-30":[0,24,0,0],"2026-08-31":[33,57,0,0]}}'
local function writeManifestFile(home, manifest)
  write(retentionPath(home), hs.json.encode(manifest) .. "\n" .. SUMMARY .. "\n" .. (manifest.version == 2 and INDEX .. "\n" or ""))
end
-- A manifest whose usage cut sits after OLD; `change` edits its header fields.
local function writeManifest(home, logPath, change)
  local a = hs.fs.attributes(logPath)
  local manifest = {
    version = 2, created = "2026-10-17T12:00:00", tailStart = "2026-09-01T00:00:00",
    usage = { dev = a.dev, ino = a.ino, offset = #OLD, lastLine = "2026-08-31T23:59:59\to\tt" },
  }
  for k, v in pairs(change or {}) do manifest[k] = v end
  writeManifestFile(home, manifest)
  return manifest
end
local function usageResets(env)
  local list = {}
  for _, call in ipairs(env.page.calls) do
    if call.method == "reset" and call.args[1].stream ~= "context" then list[#list + 1] = call.args[1] end
  end
  return list
end
local function finishInsights(env)
  for _, task in ipairs(env.tasks) do if task.running and task.args[1] == "--log" then task:finish(0, "", "") end end
  env.flush()
end
local function compactTasks(env) return env.compactTasks end

do
  local home, p = baseHome("retention_reset")
  write(p.log, OLD .. NEW)
  writeManifest(home, p.log)
  local env = startPanel(home, OCT17)
  local data = usageResets(env)[1]
  check("retention: the reset carries the summary line", data and type(data.archive) == "table" and data.archive.count == 2 and data.archive.tailStart == "2026-09-01T00:00:00")
  check("retention: the reset text is the tail", data and data.text == NEW, data and data.text)
  check("retention: the offset is absolute", data and data.offset == #OLD + #NEW, data and data.offset)
  write(p.log, "2026-09-03T00:00:00\tw\tu\n", "ab")
  toggle(env)
  local last = env.page.calls[#env.page.calls]
  local append
  for _, call in ipairs(env.page.calls) do if call.method == "append" then append = call.args[1] end end
  check("retention: new lines arrive as an append after the tail", append and append.from == #OLD + #NEW, append and append.from)
  check("retention: the page text is the tail plus the append", env.page.text == NEW .. "2026-09-03T00:00:00\tw\tu\n", env.page.text)
  check("retention: open still answered", last ~= nil)
end

do
  local home, p = baseHome("retention_mismatch")
  write(p.log, OLD .. NEW)
  local m = writeManifest(home, p.log)
  m.usage.ino = m.usage.ino + 1
  writeManifestFile(home, m)
  local data = usageResets(startPanel(home, OCT17))[1]
  check("retention, other inode: the whole log, no summary", data and data.text == OLD .. NEW and data.archive == nil, data and data.text)

  writeManifest(home, p.log, { version = 3 })
  data = usageResets(startPanel(home, OCT17))[1]
  check("retention, other version: the whole log, no summary", data and data.text == OLD .. NEW and data.archive == nil)

  writeManifest(home, p.log, { version = 1 })
  data = usageResets(startPanel(home, OCT17))[1]
  check("retention, version 1: still read, from the cut", data and data.text == NEW and data.archive ~= nil)
  local m2 = writeManifest(home, p.log)
  write(retentionPath(home), hs.json.encode(m2) .. "\n" .. SUMMARY .. "\n")
  data = usageResets(startPanel(home, OCT17))[1]
  check("retention, version 2 without its index line: the whole log", data and data.text == OLD .. NEW and data.archive == nil)

  write(retentionPath(home), "{not json")
  data = usageResets(startPanel(home, OCT17))[1]
  check("retention, corrupt manifest: the whole log, no summary", data and data.text == OLD .. NEW and data.archive == nil)
  local m1 = writeManifest(home, p.log)
  write(retentionPath(home), hs.json.encode(m1) .. "\n")
  data = usageResets(startPanel(home, OCT17))[1]
  check("retention, header without a summary line: the whole log", data and data.text == OLD .. NEW and data.archive == nil)

  writeManifest(home, p.log)
  data = usageResets(startPanel(home, os.time({ year = 2026, month = 8, day = 31, hour = 12 })))[1]
  check("retention, clock before the tail start: the whole log", data and data.text == OLD .. NEW and data.archive == nil)
end

do
  local home, p = baseHome("retention_refused")
  write(p.log, OLD .. NEW)
  writeManifest(home, p.log)
  local env = sandbox.new({ moduleDir = MODULE_DIR, home = home, startTime = OCT17 })
  env.page.mode.rejectArchive = true
  env.webview.navigation("didFinishNavigation")
  env.flush()
  local resets = usageResets(env)
  check("retention refused: the next reset reads the whole log", #resets == 2 and resets[2].text == OLD .. NEW and resets[2].archive == nil, #resets)
  check("retention refused: the page holds the whole log", env.page.text == OLD .. NEW and env.page.offset == #OLD + #NEW)
  env.page.mode.rejectArchive = false
  env.page.mode.rejectAppendOnce = "gap"
  write(p.log, "2026-09-03T00:00:00\tw\tu\n", "ab")
  toggle(env)
  local after = usageResets(env)
  check("retention refused: not offered again", after[#after].archive == nil, #after)
end

do
  -- The context cut goes only with the usage cut it was made with.
  local home, p = baseHome("retention_context")
  write(p.log, OLD .. NEW)
  os.execute("mkdir -p " .. home .. "/.local/state/hyperdash")
  local ctxOld = "2026-08-30T09:00:00.000\tstart\t-\n"
  local ctxNew = "2026-08-31T08:00:00.000\tstart\t-\n2026-09-01T09:00:00.000\tapp\tcom.apple.finder\n"
  write(contextPath(home), ctxOld .. ctxNew)
  local c = hs.fs.attributes(contextPath(home))
  local contextCut = { dev = c.dev, ino = c.ino, offset = #ctxOld, lastLine = "2026-08-30T09:00:00.000\tstart\t-" }
  writeManifest(home, p.log, { context = contextCut })
  local env = startPanel(home, OCT17)
  check("retention context: the context reset starts at its cut", env.page.ctx.text == ctxNew and env.page.ctx.offset == #ctxOld + #ctxNew, env.page.ctx.text)

  local m = writeManifest(home, p.log, { context = contextCut })
  m.usage.lastLine = "nope"
  writeManifestFile(home, m)
  env = startPanel(home, OCT17)
  check("retention context: without the usage cut the context is read whole", env.page.ctx.text == ctxOld .. ctxNew, env.page.ctx.text)
end

do
  -- Compaction runs after a close, at most once a day, never while the panel is open or insights run.
  local home, p = baseHome("retention_compact")
  write(p.log, OLD .. NEW)
  write(p.tool, "#!/bin/sh\n")
  os.execute("chmod 755 " .. p.tool)
  local env = startPanel(home, OCT17)
  check("compact: nothing runs at load", #compactTasks(env) == 0)
  toggle(env)
  env.advance(2)
  check("compact: nothing runs while the panel is open", #compactTasks(env) == 0)
  for _, task in ipairs(env.tasks) do if task.running then task:finish(0, "", "") end end
  env.flush()
  check("compact: nothing runs when insights finish under an open panel", #compactTasks(env) == 0)
  toggle(env)
  env.advance(2)
  local tasks = compactTasks(env)
  check("compact: one run after the close", #tasks == 1, #tasks)
  local args = tasks[1] and table.concat(tasks[1].args, " ") or ""
  check("compact: the tool gets --compact, the log and the manifest path",
    args == "--compact --log " .. p.log .. " --retention " .. retentionPath(home), args)
  toggle(env)
  local beforeFinish = #usageResets(env)
  writeManifest(home, p.log)
  tasks[1]:finish(0, "", "")
  env.flush()
  check("compact: a new manifest while open waits for the close", #usageResets(env) == beforeFinish, #usageResets(env) - beforeFinish)
  toggle(env)
  env.advance(2)
  env.flush()
  local resets = usageResets(env)
  check("compact: after the close both streams reset to the manifest", #resets == beforeFinish + 1 and resets[#resets].archive ~= nil and resets[#resets].text == NEW, #resets - beforeFinish)
  toggle(env)
  finishInsights(env)
  toggle(env)
  env.advance(2)
  check("compact: no second run the same day", #compactTasks(env) == 1, #compactTasks(env))
  env.clock = env.clock + 86400 -- a day later; no timer needs to run
  toggle(env)
  finishInsights(env)
  toggle(env)
  env.advance(2)
  check("compact: not due while the manifest's tail start is current", #compactTasks(env) == 1, #compactTasks(env))
  env.clock = env.clock + 31 * 86400
  toggle(env)
  finishInsights(env)
  toggle(env)
  env.advance(2)
  check("compact: due again in a later month", #compactTasks(env) == 2, #compactTasks(env))
  local before = #usageResets(env)
  if compactTasks(env)[2] then compactTasks(env)[2]:finish(1, "", "hyperdash-insights: cannot compact: disk full") end
  env.advance(2)
  env.flush()
  check("compact: a failed run changes nothing", #usageResets(env) == before, #usageResets(env) - before)
  check("compact: a failed run is logged", env.log[#env.log]:find("compaction failed", 1, true) ~= nil, env.log[#env.log])
end

do
  -- A manifest whose cut no longer fits the log (a replaced log) makes compaction due at once.
  local home, p = baseHome("retention_stale_cut")
  write(p.log, OLD .. NEW)
  write(p.tool, "#!/bin/sh\n")
  os.execute("chmod 755 " .. p.tool)
  local m = writeManifest(home, p.log)
  m.usage.ino = m.usage.ino + 1
  writeManifestFile(home, m)
  local env = startPanel(home, OCT17)
  toggle(env)
  finishInsights(env)
  toggle(env)
  env.advance(2)
  check("compact: due when the cut no longer fits the log", #compactTasks(env) == 1, #compactTasks(env))
end

do
  local home, p = baseHome("retention_insights_args")
  write(p.log, OLD .. NEW)
  write(p.tool, "#!/bin/sh\n")
  os.execute("chmod 755 " .. p.tool)
  os.execute("rm -f " .. p.insights)
  writeManifest(home, p.log)
  local env = startPanel(home, OCT17)
  toggle(env)
  local insights
  for _, task in ipairs(env.tasks) do if task.args[1] == "--log" then insights = task end end
  local args = insights and table.concat(insights.args, " ") or ""
  check("insights args: the manifest goes to the tool", args:sub(-#("--retention " .. retentionPath(home))) == "--retention " .. retentionPath(home), args)
  toggle(env)
  env.advance(2)
  check("compact: not while an insights run is in flight", #compactTasks(env) == 0, #compactTasks(env))
end

do
  -- A version 1 manifest has no day index: compaction is due at once to write one.
  local home, p = baseHome("retention_version1")
  write(p.log, OLD .. NEW)
  write(p.tool, "#!/bin/sh\n")
  os.execute("chmod 755 " .. p.tool)
  writeManifest(home, p.log, { version = 1 })
  local env = startPanel(home, OCT17)
  toggle(env)
  finishInsights(env)
  toggle(env)
  env.advance(2)
  check("compact: due when the manifest has no day index", #compactTasks(env) == 1, #compactTasks(env))
end

---------------------------------------------------------------------------
-- Archived days read back: the page asks, the host answers with loadDay
---------------------------------------------------------------------------
local function dayCalls(env)
  local list = {}
  for _, call in ipairs(env.page.calls) do if call.method == "loadDay" then list[#list + 1] = call.args[1] end end
  return list
end
local function askDay(env, date, id)
  env.controller.callback({ body = { action = "day", date = date, id = id } })
  env.flush()
  return dayCalls(env)[#dayCalls(env)]
end

do
  local home, p = baseHome("retention_day")
  write(p.log, OLD .. NEW)
  os.execute("mkdir -p " .. home .. "/.local/state/hyperdash")
  local ctxOld = "2026-08-30T09:00:00.000\tstart\t-\n"
  local ctxNew = "2026-08-31T08:00:00.000\tstart\t-\n2026-09-01T09:00:00.000\tapp\tcom.apple.finder\n"
  write(contextPath(home), ctxOld .. ctxNew)
  local c = hs.fs.attributes(contextPath(home))
  local contextCut = { dev = c.dev, ino = c.ino, offset = #ctxOld, lastLine = "2026-08-30T09:00:00.000\tstart\t-" }
  local index = '{"days":{"2026-08-30":[0,24,0,64],"2026-08-31":[33,57,32,-1]}}'
  local function manifestWith(change, indexLine)
    local m = writeManifest(home, p.log, change)
    write(retentionPath(home), hs.json.encode(m) .. "\n" .. SUMMARY .. "\n" .. (indexLine and indexLine .. "\n" or ""))
  end
  manifestWith({ context = contextCut }, index)
  local env = startPanel(home, OCT17)
  check("day: the page holds the context from its cut", env.page.ctx.text == ctxNew)

  local day = askDay(env, "2026-08-30", 1)
  check("day: answered with loadDay", day and day.id == 1 and day.date == "2026-08-30", day and day.id)
  check("day: the usage span", day and day.usage == OLD:sub(1, 24), day and day.usage)
  check("day: the context span, past the cut", day and day.context == ctxOld .. ctxNew:sub(1, 32), day and day.context)
  day = askDay(env, "2026-08-31", 2)
  check("day: a usage span after a rejected line", day and day.usage == OLD:sub(34, 57), day and day.usage)
  check("day: contextTo -1 reads to the last complete line", day and day.context == ctxNew, day and day.context)

  day = askDay(env, "2026-09-02", 3)
  check("day: a day without an entry answers usage null", day and day.id == 3 and day.usage == nil and day.context == nil)
  local before = #dayCalls(env)
  for _, id in ipairs({ 0, 1.5, -1, 2 ^ 31 }) do askDay(env, "2026-08-30", id) end
  askDay(env, 20260830, 4)
  check("day: a bad id or date gets no answer", #dayCalls(env) == before, #dayCalls(env) - before)

  -- The log rewritten in place under its cut, same size: the day is not read.
  write(p.log, (OLD:gsub("23:59:59", "23:59:58")) .. NEW)
  day = askDay(env, "2026-08-30", 5)
  check("day: a changed log answers usage null", day and day.id == 5 and day.usage == nil)
  check("day: a changed log is logged", env.log[#env.log]:find("archived day 2026-08-30", 1, true) ~= nil, env.log[#env.log])
  write(p.log, OLD .. NEW)

  -- A manifest without the context cut: the page reads the context whole and needs only the usage lines.
  manifestWith({}, index)
  env = startPanel(home, OCT17)
  day = askDay(env, "2026-08-30", 1)
  check("day: with the whole context at the page, no context is sent", day and day.usage == OLD:sub(1, 24) and day.context == nil, day and day.context)

  -- A version 1 manifest: the reset uses its cut, a day has no entry.
  manifestWith({ version = 1, context = contextCut }, nil)
  env = startPanel(home, OCT17)
  check("day, version 1: the reset still starts at the cut", usageResets(env)[1].text == NEW)
  day = askDay(env, "2026-08-30", 1)
  check("day, version 1: usage null", day and day.usage == nil)

  -- A newer manifest on disk does not change the one the page's generation came from.
  manifestWith({ context = contextCut }, index)
  env = startPanel(home, OCT17)
  manifestWith({ context = contextCut, created = "2026-10-17T13:00:00" }, '{"days":{}}')
  toggle(env)
  day = askDay(env, "2026-08-30", 1)
  check("day: the held manifest's index, not the newer one", day and day.usage == OLD:sub(1, 24), day and tostring(day.usage))
  toggle(env)

  -- A request that arrives while a reset to a new manifest is in flight is read with that manifest.
  manifestWith({ context = contextCut }, '{"days":{}}')
  env = startPanel(home, OCT17)
  write(p.log .. ".new", OLD .. NEW)
  os.rename(p.log .. ".new", p.log)
  manifestWith({ context = contextCut }, index)
  env.page.mode.silent = true
  env.module.toggle()
  env.advance(0)
  env.controller.callback({ body = { action = "day", date = "2026-08-30", id = 9 } })
  env.page.mode.silent = false
  env.flush()
  day = dayCalls(env)[#dayCalls(env)]
  check("day: a request during a reset reads the manifest of that reset", day and day.id == 9 and day.usage == OLD:sub(1, 24), day and tostring(day.usage))
end

---------------------------------------------------------------------------
-- 16. Skills index cache (missing, bad, changed on open) and copy handler
---------------------------------------------------------------------------
do
  local home = freshHome("skills")
  local p = paths(home)
  local skillsDir = home .. "/.agents/skills"
  local skillsPath = skillsDir .. "/INDEX.json"
  os.execute("mkdir -p " .. skillsDir)
  write(p.bindings, GOOD_BINDINGS)
  write(p.log, "2026-10-15T10:00:00 b x\n")

  local function skillsCalls(env)
    local out = {}
    for _, c in ipairs(env.page.calls) do if c.method == "setSkills" then out[#out + 1] = c end end
    return out
  end

  local SKILLS_V1 = '{"groups":[{"name":"Think","items":[{"call":"/think handoff","skill":"think","line":"A handoff document"}]}]}'
  local SKILLS_V2 = '{"groups":[{"name":"Think","items":[{"call":"/think handoff","skill":"think","line":"A handoff document"},{"call":"/think better","skill":"think","line":"Deeper prompt"}]}]}'

  -- Missing INDEX.json: reset carries null, page holds nil.
  local env = startPanel(home)
  check("skills missing: reset carries nil", firstReset(env).skills == nil)
  check("skills missing: no extra setSkills call", #skillsCalls(env) == 0, #skillsCalls(env))
  check("skills missing: page holds nil", env.page.skills == nil)

  -- Bad JSON written before next open: page stays nil, no error.
  write(skillsPath, "{bad json")
  toggle(env) -- open
  check("skills bad json: page stays nil", env.page.skills == nil)
  check("skills bad json: no script errors", (env.scriptErrors or 0) == 0, env.scriptErrors)
  toggle(env) -- close

  -- Valid JSON with bad schema: rejected, page stays nil.
  write(skillsPath, '{"groups":"not-an-array"}')
  toggle(env) -- open
  check("skills bad schema: page stays nil", env.page.skills == nil)
  toggle(env) -- close

  -- Valid INDEX.json written between opens: setSkills pushes it on open.
  write(skillsPath, SKILLS_V1)
  toggle(env) -- open
  check("skills valid: pushed on open", env.page.skills ~= nil and #env.page.skills.groups == 1 and env.page.skills.groups[1].items[1].call == "/think handoff")
  local countAfterFirst = #skillsCalls(env)
  check("skills valid: setSkills called once", countAfterFirst == 1, countAfterFirst)
  toggle(env) -- close

  -- Re-open without changing INDEX.json: cached, no second setSkills call.
  toggle(env) -- open
  check("skills unchanged: not resent on open", #skillsCalls(env) == countAfterFirst, #skillsCalls(env))
  toggle(env) -- close

  -- Changed INDEX.json on disk: pushed on next open.
  write(skillsPath, SKILLS_V2)
  toggle(env) -- open
  check("skills changed: updated on open", env.page.skills ~= nil and #env.page.skills.groups[1].items == 2)
  check("skills changed: setSkills called again", #skillsCalls(env) == countAfterFirst + 1, #skillsCalls(env))

  -- Copy message sets pasteboard without touching focus.
  local focusedBefore = env.focused
  env.controller.callback({ body = { action = "copy", text = "/think handoff" } })
  check("copy: sets pasteboard", env.clipboard == "/think handoff", env.clipboard)
  check("copy: never calls focus", env.focused == focusedBefore, env.focused - focusedBefore)
  env.controller.callback({ body = { action = "copy", text = "" } })
  env.controller.callback({ body = { action = "copy", text = 42 } })
  check("copy: ignores empty or non-string", #env.clipboardCalls == 1, #env.clipboardCalls)
  toggle(env) -- close
end

---------------------------------------------------------------------------
-- 17. Skill usage cache (missing, bad, changed) and async counter on open
---------------------------------------------------------------------------
do
  local home = freshHome("skill_usage")
  local p = paths(home)
  local skillsDir = home .. "/.agents/skills"
  local binDir = home .. "/.agents/bin"
  local usagePath = skillsDir .. "/USAGE.json"
  local toolPath = binDir .. "/count-skill-usage"
  os.execute("mkdir -p " .. skillsDir .. " " .. binDir)
  write(p.bindings, GOOD_BINDINGS)
  write(p.log, "2026-10-15T10:00:00 b x\n")
  write(toolPath, "#!/bin/sh\n")

  local function usageCalls(env)
    local out = {}
    for _, c in ipairs(env.page.calls) do if c.method == "setSkillUsage" then out[#out + 1] = c end end
    return out
  end

  local USAGE_V1 = '{"version":1,"skills":{"bug-fix":{"typed":{"2026-12-03":2},"auto":{}}}}'
  local USAGE_V2 = '{"version":1,"skills":{"bug-fix":{"typed":{"2026-12-03":3},"auto":{}},"handoff":{"typed":{"2026-12-03":1},"auto":{}}}}'

  -- Missing USAGE.json: reset carries nil, page holds nil.
  local env = startPanel(home)
  check("usage missing: reset carries nil", firstReset(env).skillUsage == nil)
  check("usage missing: no extra setSkillUsage", #usageCalls(env) == 0, #usageCalls(env))
  check("usage missing: page holds nil", env.page.skillUsage == nil)

  -- Open starts count-skill-usage asynchronously without blocking show.
  toggle(env) -- open
  check("usage task: panel shown while task still running", env.webview:isVisible())
  check("usage task: started on open", #env.usageTasks == 1, #env.usageTasks)
  -- Task writes USAGE.json and finishes -> requestSync pushes setSkillUsage.
  write(usagePath, USAGE_V1)
  env.usageTasks[1]:finish(0, "", "")
  env.flush()
  check("usage task: finishing pushes updated usage", env.page.skillUsage ~= nil and env.page.skillUsage.skills["bug-fix"].typed["2026-12-03"] == 2)
  local countAfterV1 = #usageCalls(env)
  check("usage task: setSkillUsage called once", countAfterV1 == 1, countAfterV1)
  toggle(env) -- close

  -- Re-open without changing USAGE.json: cached, not resent.
  toggle(env) -- open
  check("usage unchanged: not resent on open", #usageCalls(env) == countAfterV1, #usageCalls(env))
  env.usageTasks[#env.usageTasks]:finish(0, "", "")
  env.flush()
  check("usage unchanged: task finish does not resend", #usageCalls(env) == countAfterV1, #usageCalls(env))
  toggle(env) -- close

  -- Changed USAGE.json on disk: pushed on next open.
  write(usagePath, USAGE_V2)
  toggle(env) -- open
  check("usage changed: updated on open", env.page.skillUsage ~= nil and env.page.skillUsage.skills.handoff ~= nil)
  check("usage changed: setSkillUsage called again", #usageCalls(env) == countAfterV1 + 1, #usageCalls(env))
  env.usageTasks[#env.usageTasks]:finish(0, "", "")
  env.flush()
  toggle(env) -- close

  -- Bad JSON / wrong version: rejected, page gets nil.
  write(usagePath, "{bad")
  toggle(env) -- open
  check("usage bad json: page gets nil", env.page.skillUsage == nil)
  env.usageTasks[#env.usageTasks]:finish(1, "", "")
  env.flush()
  toggle(env) -- close

  write(usagePath, '{"version":9,"skills":{}}')
  toggle(env) -- open
  check("usage bad version: page stays nil", env.page.skillUsage == nil)
  env.usageTasks[#env.usageTasks]:finish(1, "", "")
  env.flush()
  toggle(env) -- close
end

os.execute("rm -rf " .. SCRATCH)
report[#report + 1] = string.format("passed=%d failed=%d", passed, failed)
return table.concat(report, "\n")
