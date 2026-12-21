extends RefCounted
## Tier 0 is economy. 1/2/3 are low/medium/high respectively.
const WARMUP := 4.0
const WINDOW := 3.0
var ceiling := 3
var tier := 1
var warm := WARMUP
var seconds := 0.0
var frames := 0
var slow := 0
var weak_windows := 0
var strong_windows := 0

static func start_tier(cores: int, ram: float) -> int:
	if (ram > 0.0 and ram <= 2.0) or (cores > 0 and cores <= 2):
		return 0
	if (ram > 0.0 and ram < 4.0) or (cores > 0 and cores <= 4):
		return 1
	if cores >= 8 and ram >= 8.0:
		return 3
	return 2 if cores >= 6 else 1

func reset_window() -> void:
	seconds = 0.0
	frames = 0
	slow = 0

func update_frame(dt: float) -> bool:
	if dt <= 0.0:
		return false
	if dt >= 0.85:
		# Tab was likely hidden. Don't score a stall on first frame back.
		warm = WARMUP
		weak_windows = 0
		strong_windows = 0
		reset_window()
		return false
	if warm > 0.0:
		warm -= dt
		return false
	seconds += dt
	frames += 1
	slow += int(dt > 0.030)
	if seconds < WINDOW:
		return false
	var fps := float(frames) / seconds
	var late := float(slow) / frames
	weak_windows = weak_windows + 1 if fps < 41.0 or late > 0.33 else 0
	strong_windows = strong_windows + 1 if fps >= 54.0 and late < 0.07 else 0
	reset_window()
	var previous := tier
	if tier > 0 and (weak_windows >= 2 or fps < 24.0):
		tier -= 1
	elif tier < ceiling and strong_windows >= 5:
		tier += 1
	if tier == previous:
		return false
	weak_windows = 0
	strong_windows = 0
	warm = 2.0
	return true
