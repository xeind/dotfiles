#!/bin/bash
# Runs an AppleScript and prints its result, like osascript.
# Usage: run_applescript.sh 'script'
#        run_applescript.sh -f file.applescript
# Hammerspoon is already running, so it answers in 10-40 ms where a new
# osascript takes 85-120 ms. osascript runs the script only when
# Hammerspoon is closed or its message port is gone, the two cases where
# the script cannot have run, so a toggle never runs twice.
# Only scripts from these config files come here: the text goes into Lua
# between [==[ and ]==].
# Absolute binary paths: Karabiner and Tinycast start this without PATH.

HS=/opt/homebrew/bin/hs
OSASCRIPT=/usr/bin/osascript
LSAPPINFO=/usr/bin/lsappinfo

if [ "$1" = -f ]; then
  script=$(<"$2") || exit 1
else
  script=$1
fi

if [ -n "$("$LSAPPINFO" find bundleid=org.hammerspoon.Hammerspoon)" ]; then
  errors=$(mktemp -t run_applescript) || exit 1
  "$HS" -q -t 5 -c "local ok, r, e = hs.osascript.applescript([==[$script]==]); if not ok then error(e and e.OSAScriptErrorBriefMessageKey or hs.inspect(e), 0) end; if r ~= nil then return r end" </dev/null 2>"$errors"
  status=$?
  message=$(<"$errors")
  rm -f "$errors"
  # hs exits 69 both when it cannot reach Hammerspoon and when an answer
  # times out; only the first leaves the script unrun.
  if [ "$status" -ne 69 ] || [[ $message != *"message port"* ]]; then
    [ -n "$message" ] && printf '%s\n' "$message" >&2
    exit "$status"
  fi
fi
exec "$OSASCRIPT" -e "$script"
