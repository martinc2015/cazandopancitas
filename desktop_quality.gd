extends RefCounted
## Conservative initial classification of the active rendering adapter. No
## network or hardware identifier is stored or sent. Unknown/hidden = low.
var seconds := 0.0
var frames := 0
var weak_windows := 0
var warm := 4.0

static func matches(text: String, pattern: String) -> bool:
	var regex := RegEx.new()
	return regex.compile(pattern) == OK and regex.search(text) != null

static func start_level(renderer: String, cores: int, ram_gb: float) -> int:
	var gpu := renderer.to_upper()
	var tier := 0
	if matches(gpu, "SWIFTSHADER|LLVMPIPE|SOFTWARE|BASIC RENDER|MICROSOFT BASIC|VIRTUALBOX|VMWARE|SVGA|VIRGL"):
		return 0
	# Only clearly identified, relatively strong dedicated GPUs get Alto.
	if matches(gpu, "RTX\\s*(20[789]0|[345]0[6789]0)|RX\\s*([67][6789]00|9060|9070)|ARC\\s*B580|APPLE M[345].*(PRO|MAX|ULTRA)"):
		tier = 2
	elif matches(gpu, "RTX\\s*[2-5]0[456789]0|GTX\\s*(9[678]0|10[5678]0|16[567]0)|RX\\s*([45][56789]0|5[567]00|6[45]00)|ARC\\s*[AB][357][0-9]0|RADEON.*(680M|780M|880M|890M)|IRIS XE|APPLE M[1-5]"):
		tier = 1
	# A weak CPU or limited system RAM can bottleneck even a discrete adapter.
	if (cores > 0 and cores <= 2) or (ram_gb > 0.0 and ram_gb <= 4.0):
		return 0
	if (cores > 0 and cores < 6) or (ram_gb > 0.0 and ram_gb < 8.0):
		tier = mini(tier,1)
	return tier

# Check actual frame delivery in Auto. Only reduce the selected profile after
# sustained poor performance; never promote an unidentified GPU to Alto.
func should_reduce(dt: float) -> bool:
	if dt <= 0.0:
		return false
	if dt >= 0.85:
		seconds = 0.0
		frames = 0
		weak_windows = 0
		warm = 4.0
		return false
	if warm > 0.0:
		warm -= dt
		return false
	seconds += dt
	frames += 1
	if seconds < 3.0:
		return false
	var fps := float(frames)/seconds
	seconds = 0.0
	frames = 0
	weak_windows = weak_windows + 1 if fps < 43.0 else 0
	if weak_windows >= 2 or fps < 24.0:
		weak_windows = 0
		warm = 3.0
		return true
	return false
