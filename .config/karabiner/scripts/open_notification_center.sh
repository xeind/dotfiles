#!/bin/bash
# Opens Notification Center by pressing the menu bar clock (Hyper s n).
# pgrep decides which process owns the clock: asking System Events about
# a process that is not running takes about 3 s.

RUN_APPLESCRIPT=$(dirname "$0")/run_applescript.sh

if /usr/bin/pgrep -qx MenuBarAgent; then
  # MenuBarAgent puts the clock inside one of its groups.
  "$RUN_APPLESCRIPT" 'tell application "System Events"
	tell process "MenuBarAgent"
		repeat with g in every group of menu bar 1
			set mi to menu bar item 1 of g
			if (value of attribute "AXIdentifier" of mi) is "com.apple.menuextra.clock" then perform action "AXPress" of mi
		end repeat
	end tell
end tell'
else
  "$RUN_APPLESCRIPT" 'tell application "System Events"
	tell process "ControlCenter"
		perform action "AXPress" of (first menu bar item of menu bar 1 whose value of attribute "AXIdentifier" is "com.apple.menuextra.clock")
	end tell
end tell'
fi
