extends Node
## Per-platform config, picked once at boot. Desktop / editor runs can override the id with
## `-- --platform=<id>`. Lives and the debug tools are OFF by default (the indie web experience);
## opt in with `--lives` / `--debug`.

const DESKTOP: String = "desktop"

var id: String = DESKTOP
## Lives regenerate over time and the pool persists between sessions.
var lives_regen_enabled: bool = false
var regen_minutes: int = LivesSystem.REGEN_MINUTES
## Interstitial pacing. Off unless asked (`--interstitials`).
var interstitials_enabled: bool = false
var interstitial_every_n: int = 3
var interstitial_min_seconds: int = 90
## Lives off by default (the indie web build): a fall ends the run at once, no paw bar, no ad
## placements. `--lives` turns them on - 5 per run with respawn, padlock and revive. The lives code stays.
var lives_enabled: bool = false


func _ready() -> void:
	id = _detect()
	if OS.get_cmdline_user_args().has("--interstitials"):
		interstitials_enabled = true
	if OS.get_cmdline_user_args().has("--lives"):
		lives_enabled = true


func _detect() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--platform="):
			return arg.trim_prefix("--platform=")
	return DESKTOP