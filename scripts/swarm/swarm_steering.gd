class_name SwarmSteering
extends RefCounted
## The per-tick hot loop.
## Pass 1 builds each awake enemy's velocity from the flow field (or a
## straight chase near the player) plus separation from neighbours found in
## the spatial hash. Sleeping or stunned enemies only bleed off knockback, so
## a sleeping camp costs almost nothing.
## Pass 2 integrates positions, keeps enemies out of the player's body and
## inside the arena, and totals the damage from enemies touching the player.
## In a dungeon, wall cells stop movement, and an enemy whose camp has a home
## room (set_homes) is also stopped at that room's edge, so each room fights
## on its own.
##
## Packed arrays and members are pulled into locals because local access is
## far cheaper than member access in GDScript. A local packed array aliases the
## same storage, so writes land in SwarmState directly; the assignments at the
## end only make that explicit.
##
## Separation scans just the hash cells its radius overlaps, visits each
## bucket once, and stops after max_neighbours, which bounds the cost per
## enemy inside dense packs.

const OVERLAP_EPSILON := 0.000001

## Damage per second from enemies touching the player in the last step().
var contact_dps := 0.0
## How many awake enemies touched the player in the last step().
var contact_count := 0

var _state: SwarmState
var _grid: SpatialHash
var _flow: FlowField
var _types: SwarmTypeTable
var _direct_chase_distance: float
var _half_extent: float
var _max_neighbours: int
var _max_attackers: int
## Home room id per camp id (0 or missing: free to roam).
var _homes := PackedInt32Array()


func _init(state: SwarmState, grid: SpatialHash, flow: FlowField, types: SwarmTypeTable,
		direct_chase_distance: float, half_extent: float, max_neighbours: int,
		max_attackers: int = 1 << 30) -> void:
	_state = state
	_grid = grid
	_flow = flow
	_types = types
	_direct_chase_distance = direct_chase_distance
	_half_extent = half_extent
	_max_neighbours = max_neighbours
	_max_attackers = max_attackers


## Inside this distance enemies chase the player straight, ignoring the
## field (kept short in dungeons, so they don't press into walls).
func set_direct_chase(distance: float) -> void:
	_direct_chase_distance = distance


## Each camp's home room (FlowField room id), indexed by camp id; empty
## lets every enemy roam.
func set_homes(homes: PackedInt32Array) -> void:
	_homes = homes


## Enemies stay inside -half_extent..half_extent on X and Z.
func set_bounds(half_extent: float) -> void:
	_half_extent = half_extent


## now is swarm time (for lure boosts); boost_multiplier scales boosted speed.
func step(player_pos: Vector2, player_radius: float, delta: float, now: float = 0.0,
		boost_multiplier: float = 1.0) -> void:
	contact_dps = 0.0
	contact_count = 0
	var count := _state.count
	if count == 0:
		return
	var positions := _state.positions
	var velocities := _state.velocities
	var headings := _state.headings
	var type_ids := _state.type_ids
	var awake := _state.awake
	var boost_until := _state.boost_until
	var stun_until := _state.stun_until
	var speed_scale := _state.speed_scale
	var slow_until := _state.slow_until
	var slow_factor := _state.slow_factor
	var camps := _state.camp_ids
	var power := _state.power

	var max_speed := _types.max_speed
	var acceleration := _types.acceleration
	var body_radius := _types.body_radius
	var sep_radius := _types.separation_radius
	var sep_strength := _types.separation_strength
	var contact := _types.contact_dps
	var reach := _types.attack_reach
	var charge_mult := _types.charge_multiplier
	var charge_period := _types.charge_period
	var charge_time := _types.charge_time
	var charge_sq := _types.charge_range_sq
	var hold_sq := _types.hold_range_sq

	var bucket_start := _grid.bucket_start
	var sorted_ids := _grid.sorted_ids
	var stamp := _grid.visit_stamp
	var mask := _grid.bucket_mask
	var g_inv := _grid.inv_cell_size
	var hash_x := SpatialHash.HASH_X
	var hash_z := SpatialHash.HASH_Z

	var flow_dirs := _flow.directions
	var f_cols := _flow.cols
	var f_rows := _flow.rows
	var f_inv := _flow.inv_cell_size
	var f_origin := _flow.origin

	var chase_sq := _direct_chase_distance * _direct_chase_distance
	var max_neighbours := _max_neighbours
	# Visit ids for this step: one per enemy, reserved up front.
	var visit := _grid.visit_id
	if visit + count >= 1 << 30:
		stamp.fill(0)
		visit = 0
	_grid.visit_id = visit + count

	# Pass 1: velocities.
	for i in count:
		var v: Vector2 = velocities[i]
		var t: int = type_ids[i]
		if awake[i] == 0 or stun_until[i] > now:
			velocities[i] = v.move_toward(Vector2.ZERO, acceleration[t] * delta)
			continue
		var p: Vector2 = positions[i]

		var to_player: Vector2 = player_pos - p
		var tp_sq: float = to_player.length_squared()
		var seek: Vector2
		if tp_sq < chase_sq:
			seek = to_player.normalized()
		else:
			var fx: int = clampi(int((p.x - f_origin.x) * f_inv), 0, f_cols - 1)
			var fz: int = clampi(int((p.y - f_origin.y) * f_inv), 0, f_rows - 1)
			seek = flow_dirs[fz * f_cols + fx]
		if tp_sq < hold_sq[t]:
			# A caster in range: holds its ground, facing the player.
			headings[i] = to_player.normalized()
			seek = Vector2.ZERO
		else:
			headings[i] = seek

		var r: float = sep_radius[t]
		var r_sq: float = r * r
		var sep := Vector2.ZERO
		var found := 0
		visit += 1
		var x1: int = floori((p.x + r) * g_inv)
		var z1: int = floori((p.y + r) * g_inv)
		for cz in range(floori((p.y - r) * g_inv), z1 + 1):
			if found >= max_neighbours:
				break
			for cx in range(floori((p.x - r) * g_inv), x1 + 1):
				if found >= max_neighbours:
					break
				var b: int = ((cx * hash_x) ^ (cz * hash_z)) & mask
				if stamp[b] == visit:
					continue
				stamp[b] = visit
				for k in range(bucket_start[b], bucket_start[b + 1]):
					var j: int = sorted_ids[k]
					if j == i:
						continue
					var away: Vector2 = p - positions[j]
					var d_sq: float = away.length_squared()
					if d_sq >= r_sq:
						continue
					found += 1
					if found > max_neighbours:
						break
					if d_sq < OVERLAP_EPSILON:
						# Exactly stacked: push the pair apart along opposite directions.
						var nudge := Vector2.from_angle(float(mini(i, j) * 7 + maxi(i, j)))
						sep += nudge if i < j else -nudge
						continue
					var d: float = sqrt(d_sq)
					sep += away * ((r - d) / (r * d))

		var top: float = max_speed[t] * speed_scale[i]
		var cm: float = charge_mult[t]
		if cm > 1.0 and tp_sq < charge_sq[t] and fmod(now + float(camps[i]) * 0.73,
				charge_period[t]) < charge_time[t]:
			# Charging: a straight rush at the player.
			top *= cm
			seek = to_player.normalized()
		if slow_until[i] > now:
			top *= slow_factor[i]
		if boost_until[i] > now:
			top *= boost_multiplier
		var desired: Vector2 = (seek * top + sep * sep_strength[t]).limit_length(top)
		velocities[i] = v.move_toward(desired, acceleration[t] * delta)

	# Pass 2: positions and contact damage.
	var h := _half_extent
	var attackers := 0
	var dps := 0.0
	var max_attackers := _max_attackers
	# Dungeon walls: a move into a wall cell keeps whichever axis is free.
	var walls := _flow.blocked
	var has_walls := _flow.has_rooms()
	# Leashed enemies treat every cell outside their home room as wall.
	var rooms := _flow.room_ids()
	var homes := _homes
	var home_count := homes.size()
	for i in count:
		var t: int = type_ids[i]
		var p: Vector2 = positions[i] + velocities[i] * delta
		if has_walls:
			var home := 0
			var camp: int = camps[i]
			if camp >= 0 and camp < home_count:
				home = homes[camp]
			var old: Vector2 = positions[i]
			var wx: int = clampi(int((p.x - f_origin.x) * f_inv), 0, f_cols - 1)
			var wz: int = clampi(int((p.y - f_origin.y) * f_inv), 0, f_rows - 1)
			var cell: int = wz * f_cols + wx
			if walls[cell] != 0 or (home > 0 and rooms[cell] != home):
				var oz: int = clampi(int((old.y - f_origin.y) * f_inv), 0, f_rows - 1)
				var ox: int = clampi(int((old.x - f_origin.x) * f_inv), 0, f_cols - 1)
				var keep_z: int = oz * f_cols + wx
				var keep_x: int = wz * f_cols + ox
				if walls[keep_z] == 0 and (home <= 0 or rooms[keep_z] == home):
					p = Vector2(p.x, old.y)
				elif walls[keep_x] == 0 and (home <= 0 or rooms[keep_x] == home):
					p = Vector2(old.x, p.y)
				else:
					p = old
				velocities[i] = Vector2.ZERO
		var from_player: Vector2 = p - player_pos
		var min_d: float = player_radius + body_radius[t]
		var d_sq: float = from_player.length_squared()
		if d_sq < min_d * min_d and d_sq > OVERLAP_EPSILON:
			p = player_pos + from_player * (min_d / sqrt(d_sq))
			d_sq = min_d * min_d
		if awake[i] != 0:
			var hit_d: float = min_d + reach[t]
			if d_sq <= hit_d * hit_d:
				attackers += 1
				if attackers <= max_attackers:
					dps += contact[t] * power[i]
		positions[i] = Vector2(clampf(p.x, -h, h), clampf(p.y, -h, h))

	contact_count = attackers
	contact_dps = dps
	_state.velocities = velocities
	_state.positions = positions
	_state.headings = headings
