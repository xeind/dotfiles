// Tells resume_rex_harnesses which session OpenCode shows in this Rex pane, so
// ~/.zshrc can start it again after a restart. Rex does not resume OpenCode
// itself: OpenCode reports no resume command to it. See
// ~/.dotfiles/.local/bin/resume_rex_harnesses.
//
// A TUI plugin (OpenCode 2.x loads this folder's tui.js, named in cli.json),
// because OpenCode's server is shared by every pane and only the TUI knows
// which session its own pane shows.
import { execFile } from "node:child_process"

const ROUTE_POLL_INTERVAL_MS = 2000

export default {
  id: "rex.resume-harnesses",
  setup(api) {
    if (!process.env.REX_BLOCK) return
    let recorded
    const record = () => {
      const route = api.ui.router.current()
      // The home screen has no session; keep the last one shown.
      if (route?.type !== "session") return
      // A subagent's session resumes as its root.
      let session = route.sessionID
      for (let parent; (parent = api.data.session.get(session)?.parentID); ) session = parent
      if (typeof session !== "string" || !session || session === recorded) return
      recorded = session
      execFile(
        "/Users/xein/dev/rex-tracks/bin/rex-tracks",
        ["record", "--pid", String(process.pid), "--", "opencode", "--session", session],
        () => {},
      )
    }
    const poll = setInterval(record, ROUTE_POLL_INTERVAL_MS)
    record()
    return () => clearInterval(poll)
  },
}
