class_name BossSystem
extends RefCounted
## Runs camp bosses. A boss is an ordinary swarm enemy in a boss slot
## (SwarmState.boss_index tracks where it currently lives). Once awake, a
## boss that gets close starts a ground slam: it stops, a red ring grows
## for slam_windup seconds, then everything inside takes the hit. Dodging
## out of the ring, or through it with i-frames, avoids it. Between slams a
## boss with a second move (BossConfig.Move, given to add()) uses it every
## move_cooldown: summoning adds, a charge, eruptions under the player or a
## ring of shots. The moves' damage scales with the place's monster damage.

signal slam_started(center: Vector2)
## inside: the player stood in the ring. damage: what it actually took
## (0 while dodging or otherwise invulnerable).
signal slammed(center: Vector2, inside: bool, damage: float)
signal boss_killed(slot: int, at: Vector2)
## A boss started its second move.
signal move_started(slot: int, move: int, center: Vector2)

## Eruption spots per boss.
const MAX_ERUPTIONS := 4
## Move phases.
const IDLE := 0
const BRACING := 1
const CHARGING := 2

## Monster shots, for SHOT_NOVA (null: that move fires nothing).
var shots: EnemyShots

var _config: BossConfig
var _swarm: SwarmManager
var _effects: EffectSystem
var _telegraph := -1
var _count := 0
var _alive: PackedByteArray = []
var _last_pos: PackedVector2Array = []
var _max_health: PackedFloat32Array = []
var _cooldown: PackedFloat32Array = []
var _windup: PackedFloat32Array = []
var _slam_center: PackedVector2Array = []
var _move_telegraph := -1
var _summon_effect := -1
var _move: PackedInt32Array = []
var _add_type: PackedInt32Array = []
var _move_cooldown: PackedFloat32Array = []
var _phase: PackedInt32Array = []
var _phase_left: PackedFloat32Array = []
var _charge_dir: PackedVector2Array = []
var _charge_hit: PackedByteArray = []
var _eruptions: PackedVector2Array = []
var _rng := RandomNumberGenerator.new()


func _init(config: BossConfig, swarm: SwarmManager, effects: EffectSystem) -> void:
	_config = config
	_swarm = swarm
	_effects = effects
	_telegraph = effects.register(config.telegraph_effect) if effects != null else -1
	if effects != null and config.move_telegraph_effect != null:
		_move_telegraph = effects.register(config.move_telegraph_effect)
	if effects != null and config.summon_effect != null:
		_summon_effect = effects.register(config.summon_effect)
	var n := config.max_active
	_move.resize(n)
	_add_type.resize(n)
	_move_cooldown.resize(n)
	_phase.resize(n)
	_phase_left.resize(n)
	_charge_dir.resize(n)
	_charge_hit.resize(n)
	_eruptions.resize(n * MAX_ERUPTIONS)
	_rng.randomize()
	_alive.resize(n)
	_last_pos.resize(n)
	_max_health.resize(n)
	_cooldown.resize(n)
	_windup.resize(n)
	_slam_center.resize(n)
	reset()


func reset() -> void:
	_count = 0
	_alive.fill(0)
	_windup.fill(0.0)
	_cooldown.fill(0.0)
	_phase.fill(IDLE)


## Turns enemy `index` into a boss in the first free slot, with a second
## move (BossConfig.Move) whose SUMMON calls adds of type add_type. Returns
## the slot, or -1 if every slot holds a living boss.
func add(index: int, health: float, move: int = BossConfig.Move.NONE, add_type: int = 0) -> int:
	var slot := -1
	for k in _count:
		if _alive[k] == 0:
			slot = k
			break
	if slot < 0:
		if _count >= _config.max_active:
			return -1
		slot = _count
		_count += 1
	_windup[slot] = 0.0
	_swarm.state.make_boss(index, slot)
	_swarm.state.health[index] = health
	_alive[slot] = 1
	_max_health[slot] = health
	_last_pos[slot] = _swarm.state.positions[index]
	_cooldown[slot] = _config.slam_cooldown * 0.5
	_move[slot] = move
	_add_type[slot] = add_type
	_move_cooldown[slot] = _config.move_cooldown * 0.6
	_phase[slot] = IDLE
	return slot


## The second move of a boss slot (BossConfig.Move).
func move_of(slot: int) -> int:
	return _move[slot] if slot < _count else BossConfig.Move.NONE


func move_name(move: int) -> String:
	return _config.move_names[move] if move > 0 and move < _config.move_names.size() else ""


## True while a boss braces for, or carries out, its second move.
func is_moving(slot: int) -> bool:
	return slot < _count and _phase[slot] != IDLE


func count() -> int:
	return _count


func alive_count() -> int:
	var n := 0
	for slot in _count:
		n += _alive[slot]
	return n


## Enemy index of a boss slot (or -1 if dead).
func index_of(slot: int) -> int:
	return _swarm.state.boss_index[slot] if slot < _count else -1


func is_winding_up(slot: int) -> bool:
	return _windup[slot] > 0.0


## Call after resolve_deaths(). Damages the player through vitals;
## damage_scale is the place's monster damage, for the second moves.
func tick(delta: float, player_pos: Vector2, vitals: PlayerVitals,
		damage_scale: float = 1.0) -> void:
	var state := _swarm.state
	var now := _swarm.now()
	for slot in _count:
		if _alive[slot] == 0:
			continue
		var i: int = state.boss_index[slot]
		if i < 0:
			_alive[slot] = 0
			if state.boss_despawned[slot] != 0:
				state.boss_despawned[slot] = 0  # streamed out, not killed
			else:
				boss_killed.emit(slot, _last_pos[slot])
			continue
		var pos: Vector2 = state.positions[i]
		_last_pos[slot] = pos
		if state.awake[i] == 0:
			continue
		if _phase[slot] != IDLE:
			_run_move(slot, i, delta, player_pos, vitals, now, damage_scale)
			continue
		if _windup[slot] > 0.0:
			_swarm.stun(i, delta * 2.0)
			_windup[slot] -= delta
			if _windup[slot] <= 0.0:
				_slam(slot, player_pos, vitals, now)
			continue
		_cooldown[slot] -= delta
		_move_cooldown[slot] -= delta
		if _move[slot] != BossConfig.Move.NONE and _move_cooldown[slot] <= 0.0 \
				and pos.distance_to(player_pos) <= _config.move_range:
			_start_move(slot, i, pos, player_pos)
			continue
		if _cooldown[slot] <= 0.0 and pos.distance_to(player_pos) <= _config.slam_trigger_range:
			_windup[slot] = _config.slam_windup
			_cooldown[slot] = _config.slam_cooldown
			_slam_center[slot] = pos
			_swarm.stun(i, _config.slam_windup)
			if _effects != null:
				_effects.spawn(_telegraph, Vector3(pos.x, 0.0, pos.y), _config.slam_radius)
			slam_started.emit(pos)


## The nearest awake boss within hud_range: [slot, health fraction], or [-1, 0].
func hud_target(player_pos: Vector2) -> Array:
	var best := -1
	var best_d := _config.hud_range
	var state := _swarm.state
	for slot in _count:
		var i := index_of(slot)
		if i < 0 or state.awake[i] == 0:
			continue
		var d := state.positions[i].distance_to(player_pos)
		if d <= best_d:
			best_d = d
			best = slot
	if best < 0:
		return [-1, 0.0]
	return [best, clampf(state.health[index_of(best)] / _max_health[best], 0.0, 1.0)]


func _slam(slot: int, player_pos: Vector2, vitals: PlayerVitals, now: float) -> void:
	var center := _slam_center[slot]
	var inside := player_pos.distance_to(center) <= _config.slam_radius
	var taken := vitals.take_damage(_config.slam_damage, now) if inside else 0.0
	slammed.emit(center, inside, taken)


func _start_move(slot: int, i: int, pos: Vector2, player_pos: Vector2) -> void:
	_move_cooldown[slot] = _config.move_cooldown
	var move := _move[slot]
	move_started.emit(slot, move, pos)
	match move:
		BossConfig.Move.SUMMON:
			_summon(slot, i, pos)
		BossConfig.Move.CHARGE:
			_phase[slot] = BRACING
			_phase_left[slot] = _config.charge_windup
			_swarm.stun(i, _config.charge_windup)
			_spawn(_move_telegraph, pos, _config.charge_hit_radius * 2.0)
		BossConfig.Move.ERUPTION:
			_phase[slot] = BRACING
			_phase_left[slot] = _config.eruption_windup
			_swarm.stun(i, _config.eruption_windup * 0.5)
			var n := clampi(_config.eruption_count, 1, MAX_ERUPTIONS)
			for k in MAX_ERUPTIONS:
				var at := player_pos
				if k > 0:
					at += Vector2.from_angle(_rng.randf() * TAU) * _config.eruption_spread \
							* (0.5 + 0.5 * _rng.randf())
				# Unused spots sit far away so they never hit.
				_eruptions[slot * MAX_ERUPTIONS + k] = at if k < n else Vector2(1e9, 1e9)
				if k < n:
					_spawn(_telegraph, at, _config.eruption_radius)
		BossConfig.Move.SHOT_NOVA:
			_phase[slot] = BRACING
			_phase_left[slot] = _config.nova_windup
			_swarm.stun(i, _config.nova_windup)
			_spawn(_move_telegraph, pos, 2.0)


## Bracing counts down to the blow; a charge then runs for charge_time.
func _run_move(slot: int, i: int, delta: float, player_pos: Vector2, vitals: PlayerVitals,
		now: float, damage_scale: float) -> void:
	var state := _swarm.state
	var pos: Vector2 = state.positions[i]
	_phase_left[slot] -= delta
	if _phase[slot] == CHARGING:
		var step := _charge_dir[slot] * _config.charge_speed * delta
		if _swarm.is_wall(pos + step * 2.0):
			_phase[slot] = IDLE
			return
		pos += step
		state.positions[i] = pos
		if _charge_hit[slot] == 0 and pos.distance_to(player_pos) <= _config.charge_hit_radius:
			_charge_hit[slot] = 1
			var taken := vitals.take_damage(_config.charge_damage * damage_scale, now)
			slammed.emit(pos, true, taken)
		if _phase_left[slot] <= 0.0:
			_phase[slot] = IDLE
		return
	_swarm.stun(i, delta * 2.0)
	if _phase_left[slot] > 0.0:
		return
	_phase[slot] = IDLE
	match _move[slot]:
		BossConfig.Move.CHARGE:
			var to_player := player_pos - pos
			_charge_dir[slot] = to_player.normalized() if to_player.length_squared() > 0.01 \
					else Vector2.RIGHT
			_charge_hit[slot] = 0
			_phase[slot] = CHARGING
			_phase_left[slot] = _config.charge_time
			state.stun_until[i] = 0.0
		BossConfig.Move.ERUPTION:
			var hit := false
			for k in MAX_ERUPTIONS:
				var at := _eruptions[slot * MAX_ERUPTIONS + k]
				if at.x > 1e8:
					continue
				hit = hit or at.distance_to(player_pos) <= _config.eruption_radius
			var taken := vitals.take_damage(_config.eruption_damage * damage_scale, now) \
					if hit else 0.0
			slammed.emit(_eruptions[slot * MAX_ERUPTIONS], hit, taken)
		BossConfig.Move.SHOT_NOVA:
			if shots != null:
				shots.fire_ring(pos, _config.nova_shots, _config.nova_shot_speed,
						_config.nova_shot_damage * damage_scale, _config.nova_shot_range,
						_config.nova_shot_color)


## Calls summon_count awake adds around the boss. They belong to no camp, so
## they never count toward clearing it.
func _summon(slot: int, i: int, pos: Vector2) -> void:
	var health := _max_health[slot] * _config.summon_health_share
	var n := maxi(_config.summon_count, 0)
	for k in n:
		var at := pos + Vector2.from_angle(TAU * k / n + _rng.randf() * 0.4) * _config.summon_radius
		if _swarm.is_wall(at):
			at = pos
		var minion := _swarm.spawn_at(at, _add_type[slot], -1, true)
		if minion < 0:
			return
		_swarm.state.health[minion] = maxf(health, 1.0)
		_spawn(_summon_effect, at, 1.2)


func _spawn(effect: int, at: Vector2, size: float) -> void:
	if _effects != null and effect >= 0:
		_effects.spawn(effect, Vector3(at.x, 0.0, at.y), size)
