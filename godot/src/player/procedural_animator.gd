class_name ProceduralAnimator
extends RefCounted
## Full-body 22-bone procedural Skeleton3D animation engine for Snow Cleaners.
## Uses distance-integrated biomechanical gait (never drags/breaks at 5.4 m/s arcade run speed),
## exact 2-bone analytical leg & arm IK, 2nd-order spring-damper physics with real foot-strike impulses,
## phase-delayed spine/chest/backpack overlap, centrifugal turn banking, and layered idle personality.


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


var _skeleton: Skeleton3D = null
var _bones: Dictionary = {}      # bone_name -> bone_idx
var _rest_rot: Dictionary = {}   # bone_idx -> Quaternion
var _rest_pos: Dictionary = {}   # bone_idx -> Vector3

# Distance-integrated gait state (immune to 5.4 m/s foot-dragging!)
var _time: float = 0.0
var _gait_phase: float = 0.0
var _prev_step_half: int = 0
var _move_blend: float = 0.0
var _effort_blend: float = 0.0
var _local_move_dir: Vector2 = Vector2(0.0, 1.0)  # (x = strafe, y = forward) in visual_root space
var _shovel_effort_phase: float = 0.0

# 2nd-order spring-damper channels for organic weight, overlap & follow-through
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

# Idle personality director
var _idle_timer: float = 0.0
var _fidget_kind: int = 0       # 0 = contrapposto, 1 = glance+tilt, 2 = shovel tap, 3 = cozy stretch
var _fidget_t: float = 0.0
var _fidget_dur: float = 2.6
var _fidget_dir: float = 1.0
var _next_fidget_at: float = 2.2
var _weight_shift_side: float = 1.0
var _weight_shift_smooth: float = 1.0
var _weight_shift_timer: float = 0.0


func bind(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_bones.clear()
	_rest_rot.clear()
	_rest_pos.clear()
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


func reset(_visual_root: Node3D = null) -> void:
	_gait_phase = 0.0
	_prev_step_half = 0
	_move_blend = 0.0
	_effort_blend = 0.0
	_local_move_dir = Vector2(0.0, 1.0)
	_shovel_effort_phase = 0.0
	_idle_timer = 0.0
	_fidget_kind = 0
	_fidget_t = 0.0
	_next_fidget_at = 2.2
	_weight_shift_side = 1.0
	_weight_shift_smooth = 1.0
	_weight_shift_timer = 0.0
	for sp: Spring1D in [
		_hips_y, _hips_x, _hips_z, _hips_yaw, _hips_roll,
		_spine_pitch, _spine_roll, _chest_pitch, _chest_yaw, _chest_roll,
		_head_yaw, _head_pitch, _head_roll,
		_shovel_x, _shovel_y, _shovel_z, _shovel_pitch, _shovel_yaw
	]:
		sp.reset(0.0)


func trigger_wall_bump(bump_side: float) -> void:
	_spine_pitch.impulse(-3.0)
	_chest_pitch.impulse(-3.8)
	_spine_roll.impulse(bump_side * 2.6)
	_hips_y.impulse(-0.50)
	_shovel_z.impulse(-1.2)
	_shovel_pitch.impulse(-2.5)


static func _eval_gait_foot(phase: float, stride_half: float, step_h: float) -> Vector4:
	## Clean biomechanical stride cycle guaranteed to stay symmetric around hips at ANY speed.
	## Returns Vector4(stride_offset, y_lift, foot_pitch_rad, heel_lift_stance).
	var u: float = fposmod(phase / TAU, 1.0)
	if u < 0.46:
		# Swing phase (0.0 -> 0.46): snappy knee lift from -stride_half (back) to +stride_half (front)
		var t: float = u / 0.46
		var q: float = t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
		var s_off: float = lerpf(-stride_half, stride_half, q)
		var lift: float = pow(sin(t * PI), 0.78) * step_h
		# Right-hand rule around +X: +pitch = toe DOWN (plantarflex), -pitch = toe UP (dorsiflex)
		var pitch: float = lerpf(0.36, -0.26, q) * sin(t * PI * 0.88 + 0.12)
		return Vector4(s_off, lift, pitch, 0.0)
	else:
		# Stance phase (0.46 -> 1.0): planted firmly on snow, linear backward sweep +stride_half -> -stride_half
		var t: float = (u - 0.46) / 0.54
		var s_off: float = lerpf(stride_half, -stride_half, t)
		var pitch: float = 0.0
		var heel_lift: float = 0.0
		if t < 0.18:
			# Heel-strike: toes start UP (-0.26 rad) and roll smoothly flat to 0.0
			pitch = lerpf(-0.26, 0.0, t / 0.18)
		elif t > 0.68:
			# Toe-off: heel rises, toes push DOWN (+0.42 rad)
			var push_t: float = (t - 0.68) / 0.32
			pitch = push_t * 0.42
			heel_lift = push_t * 0.042
		return Vector4(s_off, 0.0, pitch, heel_lift)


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

	# Track local movement direction in visual_root space so turns/diagonals step cleanly along velocity!
	if horiz_speed > 0.15:
		var local_v: Vector3 = visual_root.global_transform.basis.inverse() * flat_vel
		var lv2 := Vector2(local_v.x, local_v.z)
		if lv2.length_squared() > 0.001:
			lv2 = lv2.normalized()
			# Keep primary stride mostly forward (+Z) with subtle lateral tracking during sharp turns
			lv2.x = clampf(lv2.x, -0.45, 0.45)
			lv2.y = maxf(lv2.y, 0.70)
			_local_move_dir = _local_move_dir.lerp(lv2.normalized(), minf(14.0 * dt, 1.0))
	else:
		_local_move_dir = _local_move_dir.lerp(Vector2(0.0, 1.0), minf(10.0 * dt, 1.0))

	# ------------------------------------------------------------------
	# 1. DISTANCE-INTEGRATED GAIT PHASE & REAL FOOT-STRIKE IMPULSES
	# ------------------------------------------------------------------
	if horiz_speed > 0.08:
		# 1 full 2-step cycle = 1.38m at walk -> 1.72m at full 5.4 m/s run (~3.1 cycles/s = crisp anime jog!)
		var cycle_dist: float = lerpf(1.38, 1.72, clampf(speed_norm, 0.0, 1.0))
		var step_dist: float = horiz_speed * dt
		_gait_phase += (step_dist / cycle_dist) * TAU
		# Detect exact foot-strike landings (u = 0.46 for Left, u = 0.96 for Right) -> inject physical weight!
		var cur_half: int = int(floor((_gait_phase / TAU - 0.46) * 2.0))
		if cur_half != _prev_step_half:
			_prev_step_half = cur_half
			var landing_side: float = 1.0 if (cur_half % 2 == 0) else -1.0
			var impact: float = clampf(0.28 + speed_norm * 0.48 + _effort_blend * 0.22, 0.25, 1.05)
			_hips_y.impulse(-0.48 * impact)
			_hips_x.impulse(landing_side * 0.18 * impact)
			_hips_roll.impulse(landing_side * 0.45 * impact)
			_chest_pitch.impulse(0.42 * impact)
			_shovel_y.impulse(-0.14 * impact)
	else:
		# Smoothly settle _gait_phase toward a grounded double-support rest angle when stopping
		var nearest_rest: float = roundf((_gait_phase - PI * 0.72) / PI) * PI + PI * 0.72
		_gait_phase = lerpf(_gait_phase, nearest_rest, minf(6.0 * dt, 1.0))

	# ------------------------------------------------------------------
	# 2. IDLE PERSONALITY DIRECTOR (organic breathing, weight shift, fidgets)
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
			var pick: int = int(floor(_time * 1.37)) % 3
			_fidget_kind = pick + 1
			_fidget_t = 0.0
			_fidget_dir = 1.0 if (int(floor(_time * 0.73)) % 2 == 0) else -1.0
			_fidget_dur = 2.8 if _fidget_kind == 1 else (2.4 if _fidget_kind == 2 else 2.2)
		if _fidget_kind > 0:
			_fidget_t += dt
			var u: float = clampf(_fidget_t / maxf(_fidget_dur, 0.1), 0.0, 1.0)
			var env: float = pow(clampf(sin(u * PI), 0.0, 1.0), 0.75) * idle_w
			if _fidget_kind == 1:
				fidget_head_yaw = _fidget_dir * 0.42 * env
				fidget_head_roll = -_fidget_dir * 0.15 * env
				fidget_head_pitch = -0.06 * env
			elif _fidget_kind == 2:
				var tap: float = sin(u * TAU * 2.0) * env
				fidget_shovel_x = _fidget_dir * 0.065 * env
				fidget_shovel_y = 0.032 * env + 0.022 * tap
				fidget_shovel_pitch = -0.10 * env - 0.08 * tap
				fidget_head_pitch = 0.14 * env
				fidget_head_yaw = _fidget_dir * 0.14 * env
			elif _fidget_kind == 3:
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

	_weight_shift_smooth = lerpf(_weight_shift_smooth, _weight_shift_side, minf(2.4 * dt, 1.0))
	var breath: float = sin(_time * 2.25)
	var breath_lag: float = sin(_time * 2.25 - 0.50)

	# ------------------------------------------------------------------
	# 3. EVALUATE SYMMETRIC GROUNDED FOOT TARGETS IN SKELETON SPACE
	# ------------------------------------------------------------------
	var stride_half: float = (0.29 + 0.06 * clampf(speed_norm, 0.0, 1.0) + 0.02 * _effort_blend) * _move_blend
	var step_h: float = (0.115 + 0.050 * clampf(speed_norm, 0.0, 1.0) + 0.055 * _effort_blend) * _move_blend
	var stance_x: float = 0.088 + 0.022 * _move_blend + 0.022 * _effort_blend

	var gl: Vector4 = _eval_gait_foot(_gait_phase, stride_half, step_h)
	var gr: Vector4 = _eval_gait_foot(_gait_phase + PI, stride_half, step_h)

	var idle_z_l: float = 0.036
	var idle_z_r: float = -0.036

	var foot_l_pos := Vector3(
		stance_x + gl.x * _local_move_dir.x,
		0.089 + (gl.y + gl.w) * _move_blend,
		lerpf(idle_z_l, gl.x * _local_move_dir.y, _move_blend)
	)
	var foot_r_pos := Vector3(
		-stance_x + gr.x * _local_move_dir.x,
		0.089 + (gr.y + gr.w) * _move_blend,
		lerpf(idle_z_r, gr.x * _local_move_dir.y, _move_blend)
	)

	var stride_signal: float = clampf((foot_l_pos.z - foot_r_pos.z) / 0.58, -1.0, 1.0)
	_shovel_effort_phase += dt * (4.4 + speed_norm * 4.0 + _effort_blend * 2.2)

	# ------------------------------------------------------------------
	# 4. LIVE SHOVEL KINEMATICS (2nd-order spring physics!)
	# ------------------------------------------------------------------
	var shovel_thrust: float = 0.0
	if shovel_visual != null and shovel_visual.visible:
		var idle_sway_x: float = sin(_time * 0.95) * 0.024 * idle_w
		var idle_bob_y: float = breath * 0.015 * idle_w
		var idle_bob_z: float = cos(_time * 2.25) * 0.014 * idle_w

		var effort_wave: float = sin(_shovel_effort_phase)
		var gait_bounce: float = sin(_gait_phase * 2.0) * _move_blend
		var scoop_push: float = (effort_wave + 0.25 * sin(_shovel_effort_phase * 2.0)) * (0.032 * _move_blend + 0.068 * _effort_blend)
		var step_drive_z: float = stride_signal * 0.068 * _move_blend
		var step_sweep_x: float = stride_signal * 0.065 * _move_blend + clampf(-turn_rate * 0.025, -0.08, 0.08)
		var step_dip_y: float = (gait_bounce * 0.032 - absf(stride_signal) * 0.018 - _effort_blend * 0.030) * _move_blend

		shovel_thrust = scoop_push + step_drive_z
		var tgt_sx: float = idle_sway_x + step_sweep_x + fidget_shovel_x
		var tgt_sy: float = idle_bob_y + step_dip_y + fidget_shovel_y
		var tgt_sz: float = maxf(idle_bob_z + shovel_thrust - wall_bump_wave * 0.070, -0.032)
		var tgt_sp: float = -_effort_blend * 0.18 - scoop_push * 1.45 - gait_bounce * 0.085 - wall_bump_wave * 0.17 + breath * 0.030 * idle_w + fidget_shovel_pitch
		var tgt_syaw: float = stride_signal * 0.14 * _move_blend + clampf(-turn_rate * 0.045, -0.16, 0.16) + fidget_shovel_x * 1.4

		shovel_visual.position.x = _shovel_x.step(tgt_sx, 95.0, 13.0, dt)
		shovel_visual.position.y = shovel_rest_y + _shovel_y.step(tgt_sy, 110.0, 14.0, dt)
		shovel_visual.position.z = shovel_rest_z + _shovel_z.step(tgt_sz, 105.0, 13.5, dt)
		shovel_visual.rotation.x = _shovel_pitch.step(tgt_sp, 95.0, 12.5, dt)
		shovel_visual.rotation.y = _shovel_yaw.step(tgt_syaw, 90.0, 12.5, dt)

	# ------------------------------------------------------------------
	# 5. FULL-BODY SPRING-DAMPER SPINE CHAIN (Hips -> Spine -> Chest -> Head)
	# ------------------------------------------------------------------
	var foot_spread: float = absf(foot_l_pos.z - foot_r_pos.z)
	# Tall, springy anime jog: subtle vault upward at passing phase, natural dip at full stride & landing!
	var gait_vault: float = (0.026 * (1.0 - clampf(foot_spread / 0.65, 0.0, 1.0))) * _move_blend
	var crouch_from_spread: float = -foot_spread * 0.052
	var tgt_hips_y: float = crouch_from_spread + gait_vault - 0.008 * _move_blend - 0.042 * _effort_blend + (-0.010 + breath * 0.009) * idle_w
	var tgt_hips_x: float = stride_signal * 0.038 * _move_blend + (_weight_shift_smooth * 0.036) * idle_w
	var tgt_hips_z: float = 0.024 * _move_blend + 0.032 * _effort_blend
	var tgt_hips_yaw: float = stride_signal * 0.26 * _move_blend + (_weight_shift_smooth * 0.078) * idle_w
	var tgt_hips_roll: float = -stride_signal * 0.095 * _move_blend + (_weight_shift_smooth * 0.065) * idle_w

	var hy_val: float = _hips_y.step(tgt_hips_y, 130.0, 13.5, dt)
	var hx_val: float = _hips_x.step(tgt_hips_x, 85.0, 11.5, dt)
	var hz_val: float = _hips_z.step(tgt_hips_z, 95.0, 12.5, dt)
	var hyaw_val: float = _hips_yaw.step(tgt_hips_yaw, 95.0, 12.0, dt)
	var hroll_val: float = _hips_roll.step(tgt_hips_roll, 95.0, 12.0, dt)

	var accel_lean: float = clampf(fwd_accel * 0.015, -0.16, 0.18)
	var tgt_spine_pitch: float = (0.12 if is_blower else 0.19) * _move_blend + _effort_blend * 0.20 + accel_lean + breath * 0.028 * idle_w + fidget_chest_lift * 0.4
	var tgt_spine_roll: float = clampf(-turn_rate * 0.055 + stride_signal * 0.070 * _move_blend - (_weight_shift_smooth * 0.048) * idle_w, -0.28, 0.28)
	var sp_pitch: float = _spine_pitch.step(tgt_spine_pitch, 105.0, 12.0, dt)
	var sp_roll: float = _spine_roll.step(tgt_spine_roll, 105.0, 12.0, dt)

	var tgt_chest_pitch: float = sp_pitch + _effort_blend * 0.07 + fidget_chest_lift * 0.8
	var tgt_chest_yaw: float = -hyaw_val * 1.15 + (0.08 if not is_blower else 0.0) - clampf(turn_rate * 0.055, -0.20, 0.20) + fidget_head_yaw * 0.18
	var tgt_chest_roll: float = sp_roll * 0.85
	var ch_pitch: float = _chest_pitch.step(tgt_chest_pitch, 64.0, 9.2, dt)
	var ch_yaw: float = _chest_yaw.step(tgt_chest_yaw, 68.0, 9.6, dt)
	var ch_roll: float = _chest_roll.step(tgt_chest_roll, 64.0, 9.2, dt)

	var tgt_head_yaw: float = clampf(-turn_rate * 0.15, -0.42, 0.42) - ch_yaw * 0.36 + fidget_head_yaw + sin(_time * 0.62) * 0.07 * idle_w
	var tgt_head_pitch: float = -ch_pitch * 0.56 + clampf(-_hips_y.vel * 0.14, -0.10, 0.10) + breath * 0.028 * idle_w + fidget_head_pitch
	var tgt_head_roll: float = -sp_roll * 0.52 + fidget_head_roll + sin(_time * 0.88 + 0.5) * 0.04 * idle_w
	var hd_yaw: float = _head_yaw.step(tgt_head_yaw, 58.0, 9.5, dt)
	var hd_pitch: float = _head_pitch.step(tgt_head_pitch, 62.0, 10.0, dt)
	var hd_roll: float = _head_roll.step(tgt_head_roll, 54.0, 9.2, dt)

	if _bones.has("Hips"):
		var h_idx: int = _bones["Hips"]
		_skeleton.set_bone_pose_position(h_idx, _rest_pos[h_idx] + Vector3(hx_val, hy_val, hz_val))
		_set_bone_euler_offset("Hips", Vector3(0.045 * _move_blend + 0.055 * _effort_blend, hyaw_val, hroll_val))

	_set_bone_euler_offset("Spine", Vector3(sp_pitch * 0.35, ch_yaw * 0.36, sp_roll * 0.34))
	_set_bone_euler_offset("Chest", Vector3(sp_pitch * 0.35 + breath * 0.030 * idle_w, ch_yaw * 0.34, ch_roll * 0.34))
	_set_bone_euler_offset("UpperChest", Vector3(ch_pitch * 0.30 + breath_lag * 0.020 * idle_w, ch_yaw * 0.30, ch_roll * 0.32))

	# Clavicles (Shoulder_L / Shoulder_R)
	var sh_lift: float = breath_lag * 0.045 * idle_w + fidget_shrug + wall_bump_wave * 0.09
	var sh_pro_l: float = 0.08 * _move_blend + shovel_thrust * 1.45 + stride_signal * 0.15 * _move_blend
	var sh_pro_r: float = 0.08 * _move_blend + shovel_thrust * 1.45 - stride_signal * 0.15 * _move_blend
	_set_bone_skel_euler("Shoulder_L", Vector3(0.0, sh_pro_l, sh_lift))
	_set_bone_skel_euler("Shoulder_R", Vector3(0.0, -sh_pro_r, -sh_lift))

	_set_bone_euler_offset("Neck", Vector3(hd_pitch * 0.38, hd_yaw * 0.38, hd_roll * 0.36))
	_set_bone_euler_offset("Head", Vector3(hd_pitch * 0.62, hd_yaw * 0.62, hd_roll * 0.64))

	# ------------------------------------------------------------------
	# 6. SOLVE 2-BONE LEG IK + ANKLE / TOE ARTICULATION (guaranteed clean!)
	# ------------------------------------------------------------------
	var knee_pole_l := Vector3(foot_l_pos.x + 0.075 + hyaw_val * 0.25, 0.46, 0.75)
	var knee_pole_r := Vector3(foot_r_pos.x - 0.075 + hyaw_val * 0.25, 0.46, 0.75)
	_solve_two_bone_ik("UpperLeg_L", "LowerLeg_L", "Foot_L", foot_l_pos, knee_pole_l)
	_solve_two_bone_ik("UpperLeg_R", "LowerLeg_R", "Foot_R", foot_r_pos, knee_pole_r)

	var foot_l_pitch: float = gl.z * _move_blend
	var foot_r_pitch: float = gr.z * _move_blend
	_solve_foot_orientation("Foot_L", "Toe_L", foot_l_pitch, 0.10 * idle_w, clampf(-foot_l_pitch * 0.75, -0.40, 0.20))
	_solve_foot_orientation("Foot_R", "Toe_R", foot_r_pitch, -0.14 * idle_w, clampf(-foot_r_pitch * 0.75, -0.40, 0.20))

	# ------------------------------------------------------------------
	# 7. SOLVE EXPRESSIVE 2-BONE ARM IK + WRIST ALIGNMENT ON LIVE TOOL
	# ------------------------------------------------------------------
	var elbow_breath: float = breath * 0.042 * idle_w + fidget_shrug * 0.42
	var elbow_pump: float = stride_signal * 0.095 * _move_blend + _effort_blend * 0.085
	var pole_l := Vector3(0.56 + elbow_breath + _effort_blend * 0.08, 0.86 + elbow_pump, 0.02)
	var pole_r := Vector3(-0.56 - elbow_breath - _effort_blend * 0.08, 0.92 - elbow_pump, -0.08)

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
