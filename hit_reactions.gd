extends RefCounted
## Pure, deterministic hit-reaction plans for DLC3: body zone, side, shot
## direction, movement and turn rate in; a fall/reaction plan out. Crowd
## turns the plan into a short procedural root simulation plus the shader's
## per-zone limb folds. No scene access, so tests can exercise it directly.

const ZONE_HEAD := 0
const ZONE_TORSO := 1
const ZONE_LEGS := 2
const ZONE_ARMS := 3
const ZONE_FEET := 4
const ZONE_NAMES := ["cabeza", "torso", "piernas", "brazos", "pies"]
const DAMAGES := [100, 100, 42, 34, 100]
# Entry layout shared by the five variants of every zone.
const FIELDS := ["fall_off", "stagger", "torque", "impulse", "twist", "roll",
	"drop", "push", "friction", "bounce", "rest_h", "fold", "speed_factor",
	"duration", "follow_vel", "lean"]

static func variant_for(zone: int, serial: int, seq: int) -> int:
	var h := serial * 374761393 + zone * 668265263 + seq * 974634211 + 1013904223
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return absi(h) % 5

# fall_off (rad from the zone reference dir), stagger s, torque, impulse,
# twist, roll, drop m, push m/s, friction, bounce, rest height, fold,
# speed factor when surviving, reaction duration s, follow-velocity, lean rad.
static func _entry(zone: int, variant: int) -> PackedFloat32Array:
	match zone:
		ZONE_HEAD:
			# Head hits are dry and immediate: no wind-up stagger, no push.
			match variant:
				0: return PackedFloat32Array([0.0, 0.01, 21.0, 2.2, 0.10, 0.10, 0.06, 0.35, 3.2, 0.08, 0.17, 1.2, 0.0, 0.55, 0.1, 0.30])
				1: return PackedFloat32Array([2.7, 0.02, 19.0, 1.6, -0.30, 0.70, 0.08, 0.20, 3.8, 0.06, 0.19, 1.1, 0.0, 0.58, 0.0, 0.26])
				2: return PackedFloat32Array([1.4, 0.01, 22.0, 2.0, 0.20, 0.20, 0.07, 0.30, 3.4, 0.10, 0.16, 1.3, 0.0, 0.55, 0.15, 0.32])
				3: return PackedFloat32Array([-2.0, 0.04, 18.0, 1.5, 1.40, 0.50, 0.10, 0.25, 3.0, 0.08, 0.18, 1.0, 0.0, 0.62, 0.25, 0.24])
				_: return PackedFloat32Array([2.9, 0.05, 20.0, 1.8, -0.15, -0.25, 0.16, 0.15, 4.2, 0.05, 0.17, 1.15, 0.0, 0.60, 0.45, 0.28])
		ZONE_LEGS:
			# Progressive unbalance toward the wounded leg (longer stagger,
			# stronger lean); a second hit on the same leg is lethal (crowd).
			match variant:
				0: return PackedFloat32Array([0.15, 0.10, 14.0, 1.5, 0.10, 0.30, 0.44, 0.5, 3.4, 0.12, 0.17, 1.1, 0.55, 1.6, 0.2, 0.46])
				1: return PackedFloat32Array([0.0, 0.22, 13.0, 1.2, -0.20, 0.0, 0.30, 0.8, 3.0, 0.15, 0.17, 1.0, 0.48, 1.8, 1.0, 0.50])
				2: return PackedFloat32Array([-0.3, 0.08, 16.0, 1.8, 0.05, -0.15, 0.50, 0.3, 4.0, 0.06, 0.18, 1.2, 0.58, 1.4, 0.1, 0.38])
				3: return PackedFloat32Array([0.9, 0.18, 12.0, 1.1, 1.10, 0.50, 0.36, 0.7, 2.8, 0.18, 0.16, 0.95, 0.44, 1.9, 0.3, 0.44])
				_: return PackedFloat32Array([2.7, 0.24, 12.0, 1.0, -0.50, -0.30, 0.32, 0.6, 3.2, 0.10, 0.17, 1.05, 0.50, 1.7, 0.15, 0.42])
		ZONE_ARMS:
			match variant:
				0: return PackedFloat32Array([0.2, 0.08, 14.0, 1.4, 0.80, 0.20, 0.14, 0.7, 3.4, 0.12, 0.17, 1.0, 0.82, 1.1, 0.25, 0.30])
				1: return PackedFloat32Array([0.0, 0.12, 12.0, 1.1, -0.40, 0.0, 0.10, 1.0, 3.2, 0.10, 0.17, 0.9, 0.85, 0.9, 0.1, 0.26])
				2: return PackedFloat32Array([-0.5, 0.05, 16.0, 1.7, 0.15, 0.45, 0.30, 0.5, 3.8, 0.16, 0.16, 1.1, 0.78, 1.3, 0.3, 0.40])
				3: return PackedFloat32Array([1.1, 0.16, 11.0, 1.0, -1.40, -0.20, 0.18, 0.8, 2.8, 0.08, 0.18, 0.85, 0.80, 1.2, 0.4, 0.28])
				_: return PackedFloat32Array([2.9, 0.10, 13.0, 1.3, 0.30, -0.10, 0.22, 0.6, 3.6, 0.12, 0.17, 1.0, 0.84, 1.0, 0.6, 0.33])
		ZONE_FEET:
			# Foot hits remove support entirely: knee-buckling collapses,
			# never a mere limp. Always lethal (damage 100).
			match variant:
				0: return PackedFloat32Array([0.0, 0.05, 17.0, 1.9, 0.10, 0.20, 0.50, 0.5, 3.2, 0.10, 0.17, 1.3, 0.0, 0.68, 0.25, 0.45])
				1: return PackedFloat32Array([2.9, 0.16, 12.0, 1.1, -0.20, 0.0, 0.55, 0.4, 3.6, 0.12, 0.18, 1.4, 0.0, 0.84, 0.5, 0.40])
				2: return PackedFloat32Array([-1.5, 0.08, 16.0, 1.6, 1.20, 0.50, 0.45, 0.6, 3.0, 0.15, 0.16, 1.2, 0.0, 0.72, 0.2, 0.42])
				3: return PackedFloat32Array([2.6, 0.12, 13.0, 1.2, -0.40, -0.20, 0.50, 0.9, 2.2, 0.08, 0.19, 1.25, 0.0, 0.80, 0.1, 0.38])
				_: return PackedFloat32Array([0.4, 0.02, 19.0, 2.1, 0.05, -0.30, 0.52, 0.3, 4.0, 0.06, 0.17, 1.35, 0.0, 0.64, 0.3, 0.46])
		_: # Torso.
			match variant:
				0: return PackedFloat32Array([0.0, 0.09, 15.0, 1.8, 0.10, 0.0, 0.12, 1.4, 3.0, 0.14, 0.17, 1.0, 0.0, 0.78, 0.1, 0.30])
				1: return PackedFloat32Array([0.5, 0.14, 13.0, 1.3, -0.90, 0.40, 0.18, 1.0, 3.4, 0.10, 0.18, 0.9, 0.0, 0.84, 0.2, 0.27])
				2: return PackedFloat32Array([-1.2, 0.06, 16.0, 1.6, 0.20, -0.20, 0.24, 0.9, 3.6, 0.12, 0.16, 1.05, 0.0, 0.74, 0.35, 0.32])
				3: return PackedFloat32Array([0.25, 0.20, 11.0, 1.1, -0.30, 0.15, 0.10, 1.9, 1.6, 0.20, 0.19, 0.85, 0.0, 0.92, 0.0, 0.22])
				_: return PackedFloat32Array([2.8, 0.09, 14.0, 1.2, 0.50, -0.40, 0.28, 0.5, 3.8, 0.08, 0.17, 0.95, 0.0, 0.80, 0.8, 0.29])

static func plan(zone: int, side: int, serial: int, seq: int, yaw: float,
		shot_dir: Vector3, velocity: Vector2, yaw_rate: float,
		hp_before: int, distance := 6.0) -> Dictionary:
	zone = clampi(zone, 0, 4)
	var variant := variant_for(zone, serial, seq)
	var entry := _entry(zone, variant)
	var out := {}
	for i in FIELDS.size():
		out[FIELDS[i]] = float(entry[i])
	var damage := int(DAMAGES[zone])
	var hp_after := maxi(0, hp_before - damage)
	var shot_h := Vector3(shot_dir.x, 0.0, shot_dir.z)
	if shot_h.length() < 0.01:
		shot_h = Basis(Vector3.UP, yaw).z
	shot_h = shot_h.normalized()
	var ref := shot_h
	if zone == ZONE_LEGS or zone == ZONE_ARMS or zone == ZONE_FEET:
		var side_dir := Basis(Vector3.UP, yaw).x * (1.0 if side >= 0 else -1.0)
		ref = (shot_h * 0.45 + side_dir * 0.85).normalized()
	var fall_dir := ref.rotated(Vector3.UP, float(out.fall_off))
	var speed := velocity.length()
	if speed > 0.25 and float(out.follow_vel) > 0.01:
		var vel_dir := Vector3(velocity.x, 0.0, velocity.y).normalized()
		var weight := clampf(float(out.follow_vel) * clampf(speed / 1.4, 0.0, 1.0), 0.0, 0.85)
		var blended := fall_dir.lerp(vel_dir, weight)
		if blended.length() > 0.1:
			fall_dir = blended.normalized()
		else:
			fall_dir = vel_dir
	fall_dir = fall_dir.rotated(Vector3.UP, clampf(yaw_rate * 0.16, -0.5, 0.5))
	fall_dir.y = 0.0
	fall_dir = fall_dir.normalized()
	var distf := clampf(1.12 - distance * 0.011, 0.82, 1.12)
	out.merge({
		"zone": zone, "variant": variant, "side": side, "damage": damage,
		"hp_after": hp_after, "lethal": hp_after <= 0,
		"fall_dir": fall_dir, "lean_dir": fall_dir,
		"push_vec": shot_h * float(out.push) * distf,
		"impulse": float(out.impulse) * distf,
		"twist": float(out.twist) + clampf(yaw_rate * 0.22, -0.6, 0.6),
		"buckle": clampf(float(out.drop) * 0.5, 0.04, 0.26),
		"code": zone * 10 + variant * 2 + (1 if side > 0 else 0),
		"yaw": yaw,
	}, true)
	if hp_after > 0:
		out["duration"] = float(out.duration)
	else:
		out["duration"] = float(out.stagger) + 0.62
	return out
