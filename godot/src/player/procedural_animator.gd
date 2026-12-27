class_name ProceduralAnimator
extends RefCounted
## Full-body 22-bone procedural Skeleton3D animation engine for Snow Cleaners.
## Architecture:
##   1. 2nd-order spring-damper physics (Spring1D / Spring3D) with real impulse injection
##   2. World-space foot-locking step machine (zero foot-sliding, predictive stride, turn-in-place pivots,
##      landing impact impulses into hips/chest/backpack, heel-strike -> flat -> toe-off ankle/toe roll)
##   3. Phase-delayed spine wave propagation (Hips -> Spine -> Chest -> UpperChest -> Neck -> Head)
##      with start anticipation, stop follow-through, centrifugal turn banking, and deep-snow crouch
##   4. Layered idle personality director (contrapposto weight transfer, ribcage+clavicle breathing,
##      curious glance & head tilt, playful shovel check-tap, cozy winter shrug/stretch)
##   5. Live tool-locked 2-bone analytical arm IK + clavicle protraction + dynamic elbow poles + wrist curl.


class Spring1D:
	var val: float = 0.0
	var vel: float = 0.0

	func reset(v: float = 0.0) -> void:
		val = v
		vel = 0.0

	func impulse(dv: float) -> void:
		vel += dv

	func step(target: float, stiffness: float, damping: float, dt: float) -> float:
		var accel: float = (target - val) * stiffness - vel * damping
		vel += accel * dt
		val += vel * dt
		return val


class FootState:
	var side: float = 1.0  # +1.0 = Left, -1.0 = Right
	var planted_world: Vector3 = Vector3.ZERO
	var start_world: Vector3 = Vector3.ZERO
	var target_world: Vector3 = Vector3.ZERO
	var current_world: Vector3 = Vector3.ZERO
	var planted_yaw: float = 0.0
	var start_yaw: float = 0.0
	var stepping: bool = false
	var step_t: float = 1.0
	var step_duration: float = 0.22
	var step_lift: float = 0.14
	var last_step_len: float = 0.0

	func _init(p_side: float) -> void:
		side = p_side


var _skeleton: Skeleton3D = null
var _bones: Dictionary = {}      # bone_name -> bone_idx
var _rest_rot: Dictionary = {}   # bone_idx -> Quaternion
var _rest_pos: Dictionary = {}   # bone_idx -> Vector3
var _initialized_world: bool = false

# Foot-locking stepper state (index 0 = Left, index 1 = Right)
var _feet: Array[FootState] = []
var _last_step_foot: int = 1
var _step_impulse_side: float = 1.0

# Time & locomotion blending
var _time: float = 0.0
var _move_blend: float = 0.0
var _effort_blend: float = 0.0
var _stride_cycle: float = 0.0
var _shovel_effort_phase: float = 0.0

# 2nd-order physics springs for organic weight, overlap & follow-through
var _hips_y := Spring1D.new()
var _hips_x := Spring1D.new()
var _hips_z := Spring1D.new()
var _hips_yaw := Spring1D.new()
var _hips_roll := Spring1D.new()

var _spine_pitch := Spring1D.new()
var _spine_roll := Spring1D.new()
var _chest_pitch := Spring1D.new()
var _chest_yaw := Spring1D.new()
var _chest_roll := Spring1D.new()

var _head_yaw := Spring1D.new()
var _head_pitch := Spring1D.new()
var _head_roll := Spring1D.new()

var _shovel_x := Spring1D.new()
var _shovel_y := Spring1D.new()
var _shovel_z := Spring1D.new()
var _shovel_pitch := Spring1D.new()
var _shovel_yaw := Spring1D.new()

# Idle personality director (cycles through charming organic behaviors!)
var _idle_timer: float = 0.0
var _fidget_kind: int = 0       # 0 = contrapposto, 1 = glance+tilt, 2 = shovel tap, 3 = cozy stretch
var _fidget_t: float = 0.0
var _fidget_dur: float = 2.6
var _fidget_dir: float = 1.0
var _next_fidget_at: float = 2.4
var _weight_shift_side: float = 1.0
var _weight_shift_timer: float = 0.0


func bind(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_bones.clear()
	_rest_rot.clear()
	_rest_pos.clear()
	_feet.clear()
	_feet.append(FootState.new(1.0))
	_feet.append(FootState.new(-1.0))
	if _skeleton == null:
		return
	for bname: String in [
		"Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
		"Shoulder_L", "UpperArm_L", "LowerArm_L", "Hand_L",
		"Shoulder_R", "UpperArm_R", "LowerArm_R", "Hand_R",
		"UpperLeg_L", "LowerLeg_L", "Foot_L", "Toe_L",
		"UpperLeg_R", "LowerLeg_R", "Foot_R", "Toe_R"
	]:
		var idx: int = _skeleton.find_bone(bname)
		if idx >= 0:
			_bones[bname] = idx
			var rest_t: Transform3D = _skeleton.get_bone_rest(idx)
			_rest_rot[idx] = rest_t.basis.get_rotation_quaternion()
			_rest_pos[idx] = rest_t.origin


func get_bone_names() -> PackedStringArray:
	var out := PackedStringArray()
	for bname: String in _bones.keys():
		out.append(bname)
	return out


func reset(visual_root: Node3D = null) -> void:
	_initialized_world = false
	_move_blend = 0.0
	_effort_blend = 0.0
	_stride_cycle = 0.0
	_shovel_effort_phase = 0.0
	_idle_timer = 0.0
	_fidget_kind = 0
	_fidget_t = 0.0
	_next_fidget_at = 2.4
	_weight_shift_side = 1.0
	_weight_shift_timer = 0.0
	for sp: Spring1D in [
		_hips_y, _hips_x, _hips_z, _hips_yaw, _hips_roll,
		_spine_pitch, _spine_roll, _chest_pitch, _chest_yaw, _chest_roll,
		_head_yaw, _head_pitch, _head_roll,
		_shovel_x, _shovel_y, _shovel_z, _shovel_pitch, _shovel_yaw
	]:
		sp.reset(0.0)
	if visual_root != null:
		_snap_feet_to_visual_root(visual_root)


func trigger_wall_bump(bump_side: float) -> void:
	_spine_pitch.impulse(-3.2)
	_chest_pitch.impulse(-4.0)
	_spine_roll.impulse(bump_side * 2.8)
	_hips_y.impulse(-0.55)
	_shovel_z.impulse(-1.4)
	_shovel_pitch.impulse(-2.8)


func _snap_feet_to_visual_root(visual_root: Node3D) -> void:
	var vr_yaw: float = visual_root.global_rotation.y
	for i in range(_feet.size()):
		var f: FootState = _feet[i]
		var idle_z: float = 0.042 if f.side > 0.0 else -0.052
		var world_p: Vector3 = visual_root.to_global(Vector3(f.side * 0.088, 0.089, idle_z))
		f.planted_world = world_p
		f.start_world = world_p
		f.target_world = world_p
		f.current_world = world_p
		f.planted_yaw = vr_yaw
		f.start_yaw = vr_yaw
		f.stepping = false
		f.step_t = 1.0
	_initialized_world = true


static func _quintic(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


func update(
	delta: float,
	visual_root: Node3D,
	velocity: Vector3,
	move_speed: float,
	fwd_accel: float,
	turn_rate: float,
	snow_effort: float,
	wall_bump_wave: float,
	is_blower: bool,
	shovel_visual: Node3D,
	shovel_rest_y: float,
	shovel_rest_z: float,
	blower_visual: Node3D,
	blower_vib: float
) -> void:
	if _skeleton == null or visual_root == null:
		return
	var dt: float = clampf(delta, 0.001, 0.033)
	_time += dt

	var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
	var horiz_speed: float = flat_vel.length()
	var speed_norm: float = clampf(horiz_speed / maxf(move_speed, 0.1), 0.0, 1.25)
	_move_blend = lerpf(_move_blend, clampf(speed_norm, 0.0, 1.0), minf(12.0 * dt, 1.0))
	_effort_blend = lerpf(_effort_blend, clampf(snow_effort, 0.0, 1.0), minf(9.0 * dt, 1.0))
	var idle_w: float = 1.0 - _move_blend

	if not _initialized_world:
		_snap_feet_to_visual_root(visual_root)
	else:
		# Snap cleanly if player teleported across districts
		var dist_from_feet: float = visual_root.global_position.distance_to(_feet[0].current_world)
		if dist_from_feet > 2.2:
			_snap_feet_to_visual_root(visual_root)

	# ------------------------------------------------------------------
	# 1. IDLE PERSONALITY DIRECTOR (organic breathing, weight shift, fidgets)
	# ------------------------------------------------------------------
	var fidget_head_yaw: float = 0.0
	var fidget_head_pitch: float = 0.0
	var fidget_head_roll: float = 0.0
	var fidget_shrug: float = 0.0
	var fidget_chest_lift: float = 0.0
	var fidget_shovel_x: float = 0.0
	var fidget_shovel_y: float = 0.0
	var fidget_shovel_pitch: float = 0.0

	if idle_w > 0.72:
		_idle_timer += dt
		_weight_shift_timer += dt
		if _weight_shift_timer > 3.6:
			_weight_shift_timer = 0.0
			_weight_shift_side = -_weight_shift_side
		if _fidget_kind == 0 and _idle_timer >= _next_fidget_at:
			# Pick next charming idle micro-behavior deterministically but naturally varied
			var pick: int = int(floor(_time * 1.37)) % 3
			_fidget_kind = pick + 1
			_fidget_t = 0.0
			_fidget_dir = 1.0 if (int(floor(_time * 0.73)) % 2 == 0) else -1.0
			_fidget_dur = 2.8 if _fidget_kind == 1 else (2.4 if _fidget_kind == 2 else 2.2)
		if _fidget_kind > 0:
			_fidget_t += dt
			var u: float = clampf(_fidget_t / maxf(_fidget_dur, 0.1), 0.0, 1.0)
			# Smooth envelope (fast ease-in, natural hold, gentle ease-out)
			var env: float = sin(u * PI)
			env = pow(clampf(env, 0.0, 1.0), 0.75) * idle_w
			if _fidget_kind == 1:
				# Curious glance & charming head tilt
				fidget_head_yaw = _fidget_dir * 0.42 * env
				fidget_head_roll = -_fidget_dir * 0.15 * env
				fidget_head_pitch = -0.06 * env
			elif _fidget_kind == 2:
				# Playful shovel check-tap (double bob of the handle while glancing at blade)
				var tap: float = sin(u * TAU * 2.0) * env
				fidget_shovel_x = _fidget_dir * 0.065 * env
				fidget_shovel_y = 0.032 * env + 0.022 * tap
				fidget_shovel_pitch = -0.10 * env - 0.08 * tap
				fidget_head_pitch = 0.14 * env
				fidget_head_yaw = _fidget_dir * 0.14 * env
			elif _fidget_kind == 3:
				# Cozy winter deep breath / shoulder shrug-stretch
				fidget_shrug = 0.14 * env
				fidget_chest_lift = -0.11 * env
				fidget_head_pitch = -0.10 * env
				fidget_head_roll = _fidget_dir * 0.07 * env
			if _fidget_t >= _fidget_dur:
				_fidget_kind = 0
				_next_fidget_at = _idle_timer + 2.4 + fmod(_time * 1.13, 2.2)
	else:
		_idle_timer = 0.0
		_fidget_kind = 0

	var breath: float = sin(_time * 2.25)
	var breath_lag: float = sin(_time * 2.25 - 0.50)

	# ------------------------------------------------------------------
	# 2. WORLD-SPACE FOOT-LOCKING STEP MACHINE (zero foot-sliding!)
	# ------------------------------------------------------------------
	var vr_yaw: float = visual_root.global_rotation.y
	var ground_y: float = visual_root.global_position.y
	var stance_x: float = 0.086 + 0.024 * _move_blend + 0.026 * _effort_blend
	var predict_t: float = 0.135 + 0.035 * _move_blend
	var vel_predict: Vector3 = flat_vel * predict_t
	if vel_predict.length() > 0.34:
		vel_predict = vel_predict.normalized() * 0.34

	var ideal_world: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for i in range(2):
		var f: FootState = _feet[i]
		# Relaxed asymmetric contrapposto stance when idle; centered dynamic stride when moving
		var idle_z: float = (0.048 * _weight_shift_side) if f.side > 0.0 else (-0.048 * _weight_shift_side)
		var local_ideal := Vector3(f.side * stance_x, 0.089, lerpf(idle_z, 0.015, _move_blend))
		var base_world: Vector3 = visual_root.to_global(local_ideal)
		base_world.y = ground_y + 0.089
		ideal_world[i] = base_world + vel_predict

	# Check whether either foot should trigger a new world-space step
	var f0: FootState = _feet[0]
	var f1: FootState = _feet[1]
	for i in range(2):
		var f: FootState = _feet[i]
		var other: FootState = _feet[1 - i]
		if f.stepping:
			continue
		# Allow next step only when the other foot is planted (or >82% done during fast sprint)
		var other_ready: bool = (not other.stepping) or (speed_norm > 0.75 and other.step_t > 0.82)
		if not other_ready:
			continue
		var err_xz := Vector2(f.planted_world.x - ideal_world[i].x, f.planted_world.z - ideal_world[i].z).length()
		var err_yaw: float = absf(wrapf(vr_yaw - f.planted_yaw, -PI, PI))
		var trigger_dist: float = lerpf(0.085, 0.175, _move_blend)
		# Prefer alternating legs when both are close to threshold
		if i == _last_step_foot and err_xz < trigger_dist * 1.35 and err_yaw < 0.65:
			continue
		if err_xz > trigger_dist or err_yaw > 0.56:
			f.stepping = true
			f.step_t = 0.0
			f.start_world = f.planted_world
			f.start_yaw = f.planted_yaw
			f.target_world = ideal_world[i]
			f.last_step_len = err_xz
			f.step_duration = clampf(lerpf(0.24, 0.165, _move_blend) + _effort_blend * 0.04, 0.15, 0.28)
			f.step_lift = clampf(0.095 + err_xz * 0.28 + _effort_blend * 0.075, 0.09, 0.22)
			_last_step_foot = i
			_step_impulse_side = f.side
			# Push-off upward impulse as the foot launches into swing
			_hips_y.impulse(0.18 * _move_blend)
			break

	# Advance stepping feet & detect real foot-strike landings!
	var foot_local_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var foot_pitch: Array[float] = [0.0, 0.0]
	var foot_yaw_local: Array[float] = [0.0, 0.0]
	var stride_signal: float = 0.0  # -1..+1 continuous hip/shoulder counter-swing derived from real foot Z!

	for i in range(2):
		var f: FootState = _feet[i]
		if f.stepping:
			f.step_t += dt / maxf(f.step_duration, 0.05)
			# Continuously track predictive landing spot during first 65% of swing so turns feel razor-responsive
			if f.step_t < 0.65:
				f.target_world = f.target_world.lerp(ideal_world[i], minf(14.0 * dt, 1.0))
			if f.step_t >= 1.0:
				# REAL FOOT-STRIKE LANDING! Inject weight into hips, torso & backpack!
				f.step_t = 1.0
				f.stepping = false
				f.planted_world = f.target_world
				f.planted_world.y = ground_y + 0.089
				f.current_world = f.planted_world
				f.planted_yaw = vr_yaw
				var impact: float = clampf(0.30 + speed_norm * 0.50 + _effort_blend * 0.25, 0.25, 1.1)
				_hips_y.impulse(-0.52 * impact)
				_hips_x.impulse(f.side * 0.20 * impact)
				_hips_roll.impulse(f.side * 0.55 * impact)
				_chest_pitch.impulse(0.55 * impact)
				_shovel_y.impulse(-0.18 * impact)
			else:
				var q: float = _quintic(f.step_t)
				var pos: Vector3 = f.start_world.lerp(f.target_world, q)
				# Early-peaking asymmetric lift arc (crisp knee-driven step!)
				var lift: float = sin(pow(f.step_t, 0.78) * PI) * f.step_lift
				pos.y = ground_y + 0.089 + lift
				f.current_world = pos
				# Toe-off -> mid-swing relax -> heel-strike anticipation
				if f.step_t < 0.28:
					foot_pitch[i] = lerpf(-0.34, -0.14, f.step_t / 0.28)
				else:
					foot_pitch[i] = lerpf(-0.14, 0.26, (f.step_t - 0.28) / 0.72)
				var cur_yaw: float = lerp_angle(f.start_yaw, vr_yaw, q)
				foot_yaw_local[i] = wrapf(cur_yaw - vr_yaw, -PI, PI)
		else:
			f.planted_world.y = ground_y + 0.089
			f.current_world = f.planted_world
			foot_yaw_local[i] = wrapf(f.planted_yaw - vr_yaw, -PI, PI)

		var loc: Vector3 = visual_root.to_local(f.current_world)
		# Clamp horizontal offset inside anatomical leg reach so legs NEVER hyper-extend
		var hip_x: float = f.side * 0.069
		var rel_xz := Vector2(loc.x - hip_x, loc.z)
		if rel_xz.length() > 0.44:
			rel_xz = rel_xz.normalized() * 0.44
			loc.x = hip_x + rel_xz.x
			loc.z = rel_xz.y
		foot_local_pos[i] = loc

		# Grounded stance roll: heel-strike settle when ahead, push-off toe-roll when trailing behind!
		if not f.stepping:
			if loc.z > 0.08:
				foot_pitch[i] = clampf((loc.z - 0.08) * 0.9, 0.0, 0.18)
			elif loc.z < -0.06:
				foot_pitch[i] = clampf((loc.z + 0.06) * 1.45, -0.36, 0.0)
				# Natural heel lift as the back foot rolls onto its toes during push-off!
				foot_local_pos[i].y += clampf((-loc.z - 0.06) * 0.18, 0.0, 0.045)

	# Derive true biomechanically synced stride signal directly from actual Left vs Right foot separation!
	stride_signal = clampf((foot_local_pos[0].z - foot_local_pos[1].z) / 0.44, -1.0, 1.0)
	_shovel_effort_phase += dt * (4.6 + speed_norm * 4.2 + _effort_blend * 2.4)

	# ------------------------------------------------------------------
	# 3. LIVE SHOVEL / SNOWBLOWER KINEMATICS (driven by 2nd-order springs!)
	# ------------------------------------------------------------------
	var shovel_thrust: float = 0.0
	if shovel_visual != null and shovel_visual.visible:
		# Rhythmic anticipation -> drive thrust -> follow-through synced to real steps & snow effort!
		var idle_sway_x: float = sin(_time * 0.95) * 0.025 * idle_w
		var idle_bob_y: float = breath * 0.016 * idle_w
		var idle_bob_z: float = cos(_time * 2.25) * 0.014 * idle_w

		var effort_wave: float = sin(_shovel_effort_phase)
		# Asymmetric scoop curve: snappy forward push, smoother pull-back anticipation
		var scoop_push: float = (effort_wave + 0.25 * sin(_shovel_effort_phase * 2.0)) * (0.045 * _move_blend + 0.068 * _effort_blend)
		var step_drive_z: float = stride_signal * 0.048 * _move_blend
		var step_sweep_x: float = stride_signal * 0.052 * _move_blend + clampf(-turn_rate * 0.022, -0.075, 0.075)
		var step_dip_y: float = (-absf(stride_signal) * 0.022 - _effort_blend * 0.032) * _move_blend

		shovel_thrust = scoop_push + step_drive_z
		var tgt_sx: float = idle_sway_x + step_sweep_x + fidget_shovel_x
		var tgt_sy: float = idle_bob_y + step_dip_y + fidget_shovel_y
		var tgt_sz: float = idle_bob_z + shovel_thrust - wall_bump_wave * 0.075
		var tgt_sp: float = -_effort_blend * 0.17 - scoop_push * 1.4 - wall_bump_wave * 0.18 + breath * 0.025 * idle_w + fidget_shovel_pitch
		var tgt_syaw: float = stride_signal * 0.11 * _move_blend + clampf(-turn_rate * 0.04, -0.15, 0.15) + fidget_shovel_x * 1.4

		shovel_visual.position.x = _shovel_x.step(tgt_sx, 95.0, 13.0, dt)
		shovel_visual.position.y = shovel_rest_y + _shovel_y.step(tgt_sy, 110.0, 14.0, dt)
		shovel_visual.position.z = shovel_rest_z + _shovel_z.step(tgt_sz, 105.0, 13.5, dt)
		shovel_visual.rotation.x = _shovel_pitch.step(tgt_sp, 95.0, 12.5, dt)
		shovel_visual.rotation.y = _shovel_yaw.step(tgt_syaw, 90.0, 12.5, dt)

	# ------------------------------------------------------------------
	# 4. FULL-BODY SPRING-DAMPER SPINE CHAIN (Hips -> Spine -> Chest -> Head)
	# ------------------------------------------------------------------
	# Hips height drops naturally with stride spread (pelvic triangle!), deep snow crouch, and landing impulses!
	var foot_spread: float = absf(foot_local_pos[0].z - foot_local_pos[1].z)
	var crouch_from_spread: float = -foot_spread * 0.11
	var tgt_hips_y: float = crouch_from_spread - 0.022 * _move_blend - 0.055 * _effort_blend + (-0.018 + breath * 0.009) * idle_w
	var tgt_hips_x: float = stride_signal * 0.035 * _move_blend + (_weight_shift_side * 0.032) * idle_w
	var tgt_hips_z: float = 0.032 * _move_blend + 0.038 * _effort_blend
	var tgt_hips_yaw: float = stride_signal * 0.22 * _move_blend + (_weight_shift_side * 0.075) * idle_w
	var tgt_hips_roll: float = -stride_signal * 0.095 * _move_blend + (_weight_shift_side * 0.068) * idle_w

	var hy_val: float = _hips_y.step(tgt_hips_y, 130.0, 13.5, dt)
	var hx_val: float = _hips_x.step(tgt_hips_x, 85.0, 11.5, dt)
	var hz_val: float = _hips_z.step(tgt_hips_z, 95.0, 12.5, dt)
	var hyaw_val: float = _hips_yaw.step(tgt_hips_yaw, 95.0, 12.0, dt)
	var hroll_val: float = _hips_roll.step(tgt_hips_roll, 95.0, 12.0, dt)

	# Torso & UpperChest secondary follow-through springs (anticipation on start, settle on stop, bank on turns!)
	var accel_lean: float = clampf(fwd_accel * 0.016, -0.18, 0.20)
	var tgt_spine_pitch: float = (0.13 if is_blower else 0.20) * _move_blend + _effort_blend * 0.22 + accel_lean + breath * 0.030 * idle_w + fidget_chest_lift * 0.4
	var tgt_spine_roll: float = clampf(-turn_rate * 0.058 + stride_signal * 0.075 * _move_blend - (_weight_shift_side * 0.045) * idle_w, -0.30, 0.30)
	var sp_pitch: float = _spine_pitch.step(tgt_spine_pitch, 105.0, 12.0, dt)
	var sp_roll: float = _spine_roll.step(tgt_spine_roll, 105.0, 12.0, dt)

	# UpperChest lags softly behind Spine carrying the wicker backpack's mass!
	var tgt_chest_pitch: float = sp_pitch + _effort_blend * 0.08 + fidget_chest_lift * 0.8
	var tgt_chest_yaw: float = -hyaw_val * 1.18 + (0.09 if not is_blower else 0.0) - clampf(turn_rate * 0.06, -0.22, 0.22) + fidget_head_yaw * 0.18
	var tgt_chest_roll: float = sp_roll * 0.85
	var ch_pitch: float = _chest_pitch.step(tgt_chest_pitch, 64.0, 9.2, dt)
	var ch_yaw: float = _chest_yaw.step(tgt_chest_yaw, 68.0, 9.6, dt)
	var ch_roll: float = _chest_roll.step(tgt_chest_roll, 64.0, 9.2, dt)

	# Head & Neck living stabilization + turn look-ahead + idle curious gaze
	var tgt_head_yaw: float = clampf(-turn_rate * 0.16, -0.45, 0.45) - ch_yaw * 0.38 + fidget_head_yaw + sin(_time * 0.62) * 0.08 * idle_w
	var tgt_head_pitch: float = -ch_pitch * 0.62 + breath * 0.025 * idle_w + fidget_head_pitch
	var tgt_head_roll: float = -sp_roll * 0.55 + fidget_head_roll + sin(_time * 0.88 + 0.5) * 0.04 * idle_w
	var hd_yaw: float = _head_yaw.step(tgt_head_yaw, 58.0, 9.5, dt)
	var hd_pitch: float = _head_pitch.step(tgt_head_pitch, 62.0, 10.0, dt)
	var hd_roll: float = _head_roll.step(tgt_head_roll, 54.0, 9.2, dt)

	# Apply Hips & Spine chain to Skeleton3D
	if _bones.has("Hips"):
		var h_idx: int = _bones["Hips"]
		_skeleton.set_bone_pose_position(h_idx, _rest_pos[h_idx] + Vector3(hx_val, hy_val, hz_val))
		_set_bone_euler_offset("Hips", Vector3(0.05 * _move_blend + 0.06 * _effort_blend, hyaw_val, hroll_val))

	_set_bone_euler_offset("Spine", Vector3(sp_pitch * 0.35, ch_yaw * 0.36, sp_roll * 0.34))
	_set_bone_euler_offset("Chest", Vector3(sp_pitch * 0.35 + breath * 0.032 * idle_w, ch_yaw * 0.34, ch_roll * 0.34))
	_set_bone_euler_offset("UpperChest", Vector3(ch_pitch * 0.30 + breath_lag * 0.022 * idle_w, ch_yaw * 0.30, ch_roll * 0.32))

	# Clavicles (Shoulder_L / Shoulder_R): organic breathing rise, winter shrug & shoveling protraction!
	var sh_lift: float = breath_lag * 0.048 * idle_w + fidget_shrug + wall_bump_wave * 0.09
	var sh_pro_l: float = 0.08 * _move_blend + shovel_thrust * 1.35 + stride_signal * 0.11 * _move_blend
	var sh_pro_r: float = 0.08 * _move_blend + shovel_thrust * 1.35 - stride_signal * 0.11 * _move_blend
	_set_bone_skel_euler("Shoulder_L", Vector3(0.0, sh_pro_l, sh_lift))
	_set_bone_skel_euler("Shoulder_R", Vector3(0.0, -sh_pro_r, -sh_lift))

	# Neck & Head
	_set_bone_euler_offset("Neck", Vector3(hd_pitch * 0.38, hd_yaw * 0.38, hd_roll * 0.36))
	_set_bone_euler_offset("Head", Vector3(hd_pitch * 0.62, hd_yaw * 0.62, hd_roll * 0.64))

	# ------------------------------------------------------------------
	# 5. SOLVE WORLD-LOCKED 2-BONE LEG IK + ANKLE / TOE ARTICULATION
	# ------------------------------------------------------------------
	var knee_pole_l := Vector3(foot_local_pos[0].x + 0.075 + hyaw_val * 0.28, 0.46, 0.75)
	var knee_pole_r := Vector3(foot_local_pos[1].x - 0.075 + hyaw_val * 0.28, 0.46, 0.75)
	_solve_two_bone_ik("UpperLeg_L", "LowerLeg_L", "Foot_L", foot_local_pos[0], knee_pole_l)
	_solve_two_bone_ik("UpperLeg_R", "LowerLeg_R", "Foot_R", foot_local_pos[1], knee_pole_r)

	var idle_turnout_l: float = 0.10 * idle_w
	var idle_turnout_r: float = -0.14 * idle_w
	_solve_foot_orientation("Foot_L", "Toe_L", foot_pitch[0], foot_yaw_local[0] + idle_turnout_l, clampf(-foot_pitch[0] * 0.85, -0.18, 0.46))
	_solve_foot_orientation("Foot_R", "Toe_R", foot_pitch[1], foot_yaw_local[1] + idle_turnout_r, clampf(-foot_pitch[1] * 0.85, -0.18, 0.46))

	# ------------------------------------------------------------------
	# 6. SOLVE EXPRESSIVE 2-BONE ARM IK + WRIST ALIGNMENT ON LIVE TOOL
	# ------------------------------------------------------------------
	var elbow_breath: float = breath * 0.045 * idle_w + fidget_shrug * 0.45
	var elbow_pump: float = stride_signal * 0.10 * _move_blend + _effort_blend * 0.09
	var pole_l := Vector3(0.48 + elbow_breath + _effort_blend * 0.08, 0.84 + elbow_pump, -0.04)
	var pole_r := Vector3(-0.50 - elbow_breath - _effort_blend * 0.08, 0.90 - elbow_pump, -0.12)

	if is_blower and blower_visual != null:
		var bl_tf: Transform3D = blower_visual.transform
		var grip_l: Vector3 = bl_tf * Vector3(0.18, 0.92 + blower_vib, -0.38 + stride_signal * 0.03 * _move_blend)
		var grip_r: Vector3 = bl_tf * Vector3(-0.18, 0.92 - blower_vib, -0.38 - stride_signal * 0.03 * _move_blend)
		_solve_two_bone_ik("UpperArm_L", "LowerArm_L", "Hand_L", grip_l, pole_l)
		_solve_two_bone_ik("UpperArm_R", "LowerArm_R", "Hand_R", grip_r, pole_r)
		_set_bone_euler_offset("Hand_L", Vector3(0.18, 0.0, -0.10))
		_set_bone_euler_offset("Hand_R", Vector3(0.18, 0.0, 0.10))
	elif shovel_visual != null:
		var sh_tf: Transform3D = shovel_visual.transform
		var grip_r: Vector3 = sh_tf * Vector3(-0.022, 0.865, -0.420)
		var grip_l: Vector3 = sh_tf * Vector3(0.018, 0.710, -0.325)
		_solve_two_bone_ik("UpperArm_R", "LowerArm_R", "Hand_R", grip_r, pole_r)
		_solve_two_bone_ik("UpperArm_L", "LowerArm_L", "Hand_L", grip_l, Vector3(0.46 + elbow_breath + _effort_blend * 0.07, 0.78 + elbow_pump, 0.08))
		_set_bone_euler_offset("Hand_R", Vector3(0.24, -0.12, 0.16))
		_set_bone_euler_offset("Hand_L", Vector3(0.18, 0.18, -0.18))


func _set_bone_euler_offset(bname: String, euler_rad: Vector3) -> void:
	if _skeleton == null or not _bones.has(bname):
		return
	var idx: int = _bones[bname]
	var base_q: Quaternion = _rest_rot[idx]
	_skeleton.set_bone_pose_rotation(idx, (base_q * Quaternion.from_euler(euler_rad)).normalized())


func _set_bone_skel_euler(bname: String, euler_skel_rad: Vector3) -> void:
	if _skeleton == null or not _bones.has(bname):
		return
	var idx: int = _bones[bname]
	var parent_idx: int = _skeleton.get_bone_parent(idx)
	var parent_gq: Quaternion = _skeleton.get_bone_global_pose(parent_idx).basis.get_rotation_quaternion() if parent_idx >= 0 else Quaternion.IDENTITY
	var parent_rest_gq: Quaternion = _skeleton.get_bone_global_rest(parent_idx).basis.get_rotation_quaternion() if parent_idx >= 0 else Quaternion.IDENTITY
	var rest_gq: Quaternion = _skeleton.get_bone_global_rest(idx).basis.get_rotation_quaternion()
	var inherited_gq: Quaternion = (parent_gq * parent_rest_gq.inverse()) * rest_gq
	var delta_q: Quaternion = Quaternion.from_euler(euler_skel_rad)
	_skeleton.set_bone_pose_rotation(idx, (parent_gq.inverse() * (delta_q * inherited_gq)).normalized())


func _solve_two_bone_ik(upper_name: String, lower_name: String, end_name: String, target_skel: Vector3, pole_skel: Vector3) -> void:
	if _skeleton == null or not _bones.has(upper_name) or not _bones.has(lower_name) or not _bones.has(end_name):
		return
	var u_idx: int = _bones[upper_name]
	var l_idx: int = _bones[lower_name]
	var e_idx: int = _bones[end_name]
	_skeleton.set_bone_pose_rotation(u_idx, _rest_rot[u_idx])
	_skeleton.set_bone_pose_rotation(l_idx, _rest_rot[l_idx])

	var p_root: Vector3 = _skeleton.get_bone_global_pose(u_idx).origin
	var p_mid: Vector3 = _skeleton.get_bone_global_pose(l_idx).origin
	var p_end: Vector3 = _skeleton.get_bone_global_pose(e_idx).origin
	var l1: float = p_root.distance_to(p_mid)
	var l2: float = p_mid.distance_to(p_end)
	if l1 < 0.01 or l2 < 0.01:
		return

	var to_t: Vector3 = target_skel - p_root
	var raw_dist: float = to_t.length()
	if raw_dist < 0.001:
		return
	var dir_t: Vector3 = to_t / raw_dist
	var dist: float = clampf(raw_dist, absf(l1 - l2) + 0.025, (l1 + l2) - 0.008)
	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))

	var pole_vec: Vector3 = (pole_skel - p_root) - dir_t * (pole_skel - p_root).dot(dir_t)
	if pole_vec.length_squared() < 0.0001:
		pole_vec = Vector3.FORWARD
	else:
		pole_vec = pole_vec.normalized()
	var target_mid: Vector3 = p_root + dir_t * (l1 * cos_a) + pole_vec * (l1 * sin_a)

	# Aim upper bone -> target_mid
	var cur_u_dir: Vector3 = (p_mid - p_root).normalized()
	var des_u_dir: Vector3 = (target_mid - p_root).normalized()
	var q_u_delta := Quaternion(cur_u_dir, des_u_dir)
	var u_parent: int = _skeleton.get_bone_parent(u_idx)
	var u_parent_q: Quaternion = _skeleton.get_bone_global_pose(u_parent).basis.get_rotation_quaternion() if u_parent >= 0 else Quaternion.IDENTITY
	var u_cur_gq: Quaternion = _skeleton.get_bone_global_pose(u_idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(u_idx, (u_parent_q.inverse() * (q_u_delta * u_cur_gq)).normalized())

	# Aim lower bone -> target_skel
	var p_mid2: Vector3 = _skeleton.get_bone_global_pose(l_idx).origin
	var p_end2: Vector3 = _skeleton.get_bone_global_pose(e_idx).origin
	var cur_l_dir: Vector3 = (p_end2 - p_mid2).normalized()
	var des_l_dir: Vector3 = (target_skel - p_mid2).normalized()
	var q_l_delta := Quaternion(cur_l_dir, des_l_dir)
	var l_parent_q: Quaternion = _skeleton.get_bone_global_pose(u_idx).basis.get_rotation_quaternion()
	var l_cur_gq: Quaternion = _skeleton.get_bone_global_pose(l_idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(l_idx, (l_parent_q.inverse() * (q_l_delta * l_cur_gq)).normalized())


func _solve_foot_orientation(foot_name: String, toe_name: String, desired_pitch: float, desired_yaw: float, toe_flex: float) -> void:
	if _skeleton == null or not _bones.has(foot_name):
		return
	var f_idx: int = _bones[foot_name]
	var f_parent: int = _skeleton.get_bone_parent(f_idx)
	var parent_gq: Quaternion = _skeleton.get_bone_global_pose(f_parent).basis.get_rotation_quaternion() if f_parent >= 0 else Quaternion.IDENTITY
	var rest_gq: Quaternion = _skeleton.get_bone_global_rest(f_idx).basis.get_rotation_quaternion()
	var desired_gq: Quaternion = (Quaternion(Vector3.UP, desired_yaw) * Quaternion(Vector3.RIGHT, desired_pitch)) * rest_gq
	_skeleton.set_bone_pose_rotation(f_idx, (parent_gq.inverse() * desired_gq).normalized())
	if _bones.has(toe_name):
		_set_bone_euler_offset(toe_name, Vector3(toe_flex, 0.0, 0.0))
