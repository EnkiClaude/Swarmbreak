class_name EnemyShots
extends Node3D
## Pooled monster shots. Casters (EnemyType.shot_damage > 0) that are awake
## and within shot_range of the player fire about every shot_interval
## seconds; checking them in turns (scan_slices) keeps the cost a fraction
## of the swarm per frame, with no per-enemy timers. A shot flies straight
## at where the player stood, and hurts the player if it touches their body
## (dodging and evasion apply, as for any hit). Walls and the world edge
## stop it. Each shot carries its damage, so elites' power sticks to it.

## A shot hit the player for damage (before armor).
signal player_hit(damage: float)

var _config: EnemyShotConfig
var _pool: ProjectilePool
var _damage := PackedFloat32Array()
var _lifetime := PackedFloat32Array()
var _colors := PackedColorArray()
var _batch: InstanceBatch
var _effects: EffectSystem
var _hit_effect := -1
var _half_extent := 1e9
var _scan := 0
var _rng := RandomNumberGenerator.new()
## Per type, from EnemyType.
var _shot_damage := PackedFloat32Array()
var _range_sq := PackedFloat32Array()
var _interval := PackedFloat32Array()
var _speed := PackedFloat32Array()
var _range := PackedFloat32Array()
var _type_colors := PackedColorArray()


func setup(config: EnemyShotConfig, types: Array[EnemyType], effects: EffectSystem) -> void:
	_config = config
	_effects = effects
	_pool = ProjectilePool.new(config.capacity)
	_damage.resize(config.capacity)
	_lifetime.resize(config.capacity)
	_colors.resize(config.capacity)
	for t in types:
		_shot_damage.append(t.shot_damage)
		_range.append(t.shot_range)
		_range_sq.append(t.shot_range * t.shot_range)
		_interval.append(maxf(t.shot_interval, 0.05))
		_speed.append(maxf(t.shot_speed, 0.1))
		_type_colors.append(t.shot_color)
	_hit_effect = effects.register(config.hit_effect) if effects != null else -1
	_batch = InstanceBatch.new()
	_batch.name = "EnemyShots"
	_batch.setup(_make_mesh(), config.capacity)
	add_child(_batch)
	_rng.randomize()


func set_bounds(half_extent: float) -> void:
	_half_extent = half_extent


## Removes every shot (changing space).
func clear() -> void:
	_pool.count = 0
	_draw()


func active_count() -> int:
	return _pool.count


## Fires from casters in range, moves shots and hits the player. damage_scale
## is the place's monster damage (SwarmManager.damage_multiplier). Returns
## the damage the player took.
func tick(delta: float, swarm: SwarmManager, player_pos: Vector2, player_radius: float,
		vitals: PlayerVitals, damage_scale: float) -> float:
	_fire(delta, swarm, player_pos, damage_scale)
	var taken := 0.0
	var now := swarm.now()
	var h := _half_extent
	var reach := player_radius + _config.hit_radius
	_pool.advance(delta)
	for i in range(_pool.count - 1, -1, -1):
		var p: Vector2 = _pool.positions[i]
		if absf(p.x) > h or absf(p.y) > h or _pool.ages[i] >= _lifetime[i] or swarm.is_wall(p):
			_remove(i)
			continue
		if p.distance_squared_to(player_pos) <= reach * reach:
			if vitals != null:
				taken += vitals.take_damage(_damage[i], now)
			player_hit.emit(_damage[i])
			if _effects != null:
				_effects.spawn(_hit_effect, Vector3(p.x, 0.0, p.y), 0.6)
			_remove(i)
	_draw()
	return taken


## Checks one slice of the swarm: each caster in it fires with the chance
## that averages one shot per shot_interval.
func _fire(delta: float, swarm: SwarmManager, player_pos: Vector2, damage_scale: float) -> void:
	var state := swarm.state
	var slices := maxi(_config.scan_slices, 1)
	var start := _scan
	_scan = (_scan + 1) % slices
	var type_ids := state.type_ids
	var positions := state.positions
	var awake := state.awake
	var power := state.power
	var stun_until := state.stun_until
	var now := swarm.now()
	var shot_damage := _shot_damage
	var range_sq := _range_sq
	var window := delta * slices
	for i in range(start, state.count, slices):
		var t: int = type_ids[i]
		if shot_damage[t] <= 0.0 or awake[i] == 0 or stun_until[i] > now:
			continue
		var p: Vector2 = positions[i]
		var to_player: Vector2 = player_pos - p
		if to_player.length_squared() > range_sq[t]:
			continue
		if _rng.randf() >= window / _interval[t]:
			continue
		var dir := to_player.normalized()
		if not _pool.spawn(p + dir * 0.5, dir * _speed[t]):
			return
		var k := _pool.count - 1
		_damage[k] = shot_damage[t] * power[i] * damage_scale
		_lifetime[k] = _range[t] / _speed[t] * _config.lifetime_margin
		_colors[k] = _type_colors[t]


## Fires count shots outward in a ring from center (a boss's shot nova).
func fire_ring(center: Vector2, count: int, speed: float, damage: float, reach: float,
		color: Color) -> void:
	var offset := _rng.randf() * TAU
	for k in count:
		var dir := Vector2.from_angle(offset + TAU * k / maxi(count, 1))
		if not _pool.spawn(center + dir * 0.8, dir * speed):
			return
		var n := _pool.count - 1
		_damage[n] = damage
		_lifetime[n] = reach / maxf(speed, 0.1)
		_colors[n] = color


## Swap-removes shot i, keeping the parallel arrays in step with the pool.
func _remove(i: int) -> void:
	var last := _pool.count - 1
	_damage[i] = _damage[last]
	_lifetime[i] = _lifetime[last]
	_colors[i] = _colors[last]
	_pool.remove(i)


func _draw() -> void:
	var y := _config.height
	var scale_xyz := Vector3.ONE * _config.size
	_batch.begin()
	for i in _pool.count:
		var p: Vector2 = _pool.positions[i]
		_batch.add(Vector3(p.x, y, p.y), scale_xyz, _colors[i])
	_batch.commit()


func _make_mesh() -> Mesh:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	sphere.material = material
	return sphere
