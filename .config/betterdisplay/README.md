# MH-246 monitor through the adapter

The adapter hides the monitor's EDID. macOS then sees a "Non-PnP"
display capped at 1024x768. The fix gives BetterDisplay the real MH-246
EDID, edited to advertise RGB only.

## Symptoms and causes

| Symptom | Cause | Fix |
| --- | --- | --- |
| "Non-PnP", 1024x768 | No EDID override on the current tagID | Steps 1-3 below |
| Monitor says OUT OF RANGE | 75 Hz mode | Use 60 Hz |
| Text looks jagged, not anti-aliased | Plain (LoDPI) 1080p | Use HiDPI mode |
| Flicker in HiDPI | YCbCr signal (likely, not proven) | RGB-only EDID |

Do not set `AppleFontSmoothing`. It made text worse.

## Restore the setup

The monitor sometimes connects under a new tagID. Then the override no
longer applies.

```sh
B=/Applications/BetterDisplay.app/Contents/MacOS/BetterDisplay

# 0. Find the tagID of the "Non-PnP" display.
$B get -identifiers

# 1. Build the RGB-only EDID from the saved MH-246 EDID.
NEW=$(python3 -I ~/.config/betterdisplay/edid_rgb_only.py \
  "$(defaults read pro.betterdisplay.BetterDisplay 'EDIDOverrideData@Display:22')")

# 2. Store it, turn on auto-apply, apply it. Replace 23 with the tagID.
$B set -tagID=23 -customEDID="$NEW"
$B set -tagID=23 -autoApplyCustomEDID=on
$B perform -tagID=23 -applyCustomEDID

# 3. Choose 1920x1080 HiDPI 60 Hz. Mode numbers can change: check the list.
$B get -tagID=23 -displayModeList | grep '1920x1080'
$B set -tagID=23 -displayModeNumber=70
```

If `EDIDOverrideData@Display:22` is ever gone, `edid_mh246.b64` in this
folder holds a copy of the original MH-246 EDID.

## Modes (tagID 23, November 2026)

- 70: 1920x1080 HiDPI 60 Hz. Use this one.
- 45: 1920x1080 60 Hz. Stable fallback; text looks rough.
- 44, 68: 75 Hz modes. OUT OF RANGE.

## Undo

```sh
$B perform -tagID=23 -applyFactoryEDID
```

## edid_rgb_only.py

Takes a Base64 EDID and prints it RGB-only. It clears the YCbCr bits
in byte 0x18 (base block) and byte 0x83 (CEA block), then recomputes
each block's checksum.
