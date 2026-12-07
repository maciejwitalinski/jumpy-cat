class_name DebugMode
extends RefCounted
## Developer tools (stage skipping, skull button). Off by default; `--debug` turns them on.


static func enabled() -> bool:
	return OS.get_cmdline_user_args().has("--debug")


## Debug: the respawn shield never runs out (to test high stages). `--infinite-shield` (needs `--debug`).
static func infinite_shield() -> bool:
	return enabled() and OS.get_cmdline_user_args().has("--infinite-shield")