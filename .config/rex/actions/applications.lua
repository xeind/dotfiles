-- Programs that open in a floating pane.
local pane = require("pane")

local large = { 0.1, 0.1, 0.8, 0.8 }

rex.action{
  name  = "lazygit",
  title = "Open lazygit",
  run   = function(ctx) return pane.popup("lazygit", { "lazygit" }, large, pane.directory(ctx)) end,
}

-- Hunk, the diff viewer: this folder's uncommitted changes, redrawn as
-- files change. The float is for a review; the split sits beside an agent.
local hunk = { "/opt/homebrew/bin/hunk", "diff", "--watch" }

rex.action{
  name  = "hunk",
  title = "Open Hunk Diff",
  keywords = "diff review changes",
  run   = function(ctx) return pane.popup("hunk", hunk, large, pane.directory(ctx)) end,
}

rex.action{
  name  = "hunk_beside",
  title = "Open Hunk Diff Beside Pane",
  keywords = "diff review changes split watch",
  run   = function(ctx)
    local _, err = rex.session.new_split{
      anchor_id = ctx.block_id,
      direction = "horizontal",
      side      = "after",
      ratio     = 0.3, -- the pane keeps 30%, Hunk gets 70%
      focus     = false,
      layout    = rex.layout.block{
        flavor  = pane.terminal .. ".shell",
        label   = "hunk",
        options = { command = hunk, cwd = pane.directory(ctx), exit = { on_completion = true } },
      },
    }
    if err ~= nil then error(err, 0) end
  end,
}

-- Pick a folder zoxide knows and go to its session; see rex_session_finder.
rex.action{
  name  = "finder",
  title = "Open Session for Folder",
  keywords = "session project zoxide",
  run   = function(ctx)
    return pane.popup("sessions", { os.getenv("HOME") .. "/.local/bin/rex_session_finder" }, { 0.15, 0.3, 0.7, 0.4 })
  end,
}
