#!/bin/bash
# Bind Rectangle actions to ⌃⌥⌘ + key. rectangle() in utils.ts sends these
# chords from the Hyper w layer. Keep the two lists in step.
# Usage: quit Rectangle, run this script, then open Rectangle.
set -euo pipefail

DOMAIN=com.knollsoft.Rectangle
MODIFIERS=1835008 # ⌃ 262144 + ⌥ 524288 + ⌘ 1048576

# Rectangle action, macOS virtual key code
BINDINGS=(
  "previousDisplay 16"    # y
  "nextDisplay 31"        # o
  "topHalf 40"            # k
  "bottomHalf 38"         # j
  "leftHalf 4"            # h
  "rightHalf 37"          # l
  "maximize 3"            # f
  "topRight 14"           # e
  "topLeft 12"            # q
  "bottomLeft 0"          # a
  "bottomRight 2"         # d
  "center 1"              # s
  "specified 7"           # x
  "moveUp 35"             # p
  "moveDown 44"           # /
  "moveRight 47"          # .
  "moveLeft 43"           # ,
  "bottomLeftSixth 6"     # z
  "bottomRightSixth 8"    # c
  "almostMaximize 36"     # return
  "restore 51"            # delete
  "larger 5"              # g
  "smaller 9"             # v
)

for binding in "${BINDINGS[@]}"; do
  read -r action key_code <<< "$binding"
  defaults write "$DOMAIN" "$action" -dict keyCode -int "$key_code" modifierFlags -int "$MODIFIERS"
done

defaults delete "$DOMAIN" topLeftSixth 2>/dev/null || true
defaults delete "$DOMAIN" topRightSixth 2>/dev/null || true
