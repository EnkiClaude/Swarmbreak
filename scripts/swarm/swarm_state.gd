class_name SwarmState
extends RefCounted
## Packed-array storage for every live enemy. An enemy is an index, never a Node.
## Slots [0, count) are in use. Enemies killed during a frame keep their slot
## (health <= 0) until remove_dead() compacts the arrays, so indices are
## stable within a frame but not across frames. Fixed capacity: nothing here
## allocates after _init.

var capacity: int
var count: int = 0
## Positions and velocities live on the XZ plane: Vector2.y is world Z.
var positions: PackedVector2Array
var velocities: PackedVector2Array
## Unit direction each enemy faces (XZ), for drawing. Set while it moves.
var headings: PackedVector2Array
var type_ids: PackedInt32Array
var health: PackedFloat32Array
## Swarm time until which the enemy shows its hit flash.
var flash_until: PackedFloat32Array
## 1 = chasing the player, 0 = asleep in its camp.
var awake: PackedByteArray
## Camp the enemy belongs to, or -1.
var camp_ids: PackedInt32Array
## Swarm time until which a lure speed boost applies.
var boost_until: PackedFloat32Array
## Set to 1 by damage to any member of a camp; CampDirector wakes the camp.
var camp_alarm: PackedByteArray
## Swarm time until which the enemy takes extra damage (Warlord's lure mark).
var mark_until: PackedFloat32Array
## Swarm time until which the enemy stands still (a boss winding up a slam).
var stun_until: PackedFloat32Array
## Multiplies the enemy's type speed (higher-level dungeon monsters are faster).
var speed_scale: PackedFloat32Array
## Swarm time until which the enemy is slowed (Frost Nova), and how much.
var slow_until: PackedFloat32Array
var slow_factor: PackedFloat32Array
## Multiplies the enemy's damage (contact, shots): elite packs hit harder.
var power: PackedFloat32Array
## Drawn size multiplier (elites are bigger).
var scale: PackedFloat32Array
## 0 ordinary, 1 an elite pack member, 2 the pack's champion (glows).
var elite: PackedByteArray
## Boss slot of the enemy, or -1. See boss_index.
var boss_ids: PackedInt32Array
## Current enemy index of each boss slot, or -1 once dead. Kept up to date
## through despawns and compaction, since enemy indices move.
var boss_index: PackedInt32Array
## 1 for a boss slot whose enemy left without dying (its camp streamed out,
## or the swarm was cleared), so BossSystem frees the slot without a kill.
var boss_despawned: PackedByteArray
## Filled by remove_dead(): the enemies removed this frame.
var dead_positions: PackedVector2Array
var dead_types: PackedInt32Array
## Velocity at death, which includes the killing blow's knockback.
var dead_velocities: PackedVector2Array
var dead_camps: PackedInt32Array


func _init(p_capacity: int, max_camps: int = 1, max_bosses: int = 1) -> void:
	capacity = p_capacity
	positions.resize(capacity)
	positions.fill(Vector2.ZERO)
	velocities.resize(capacity)
	velocities.fill(Vector2.ZERO)
	headings.resize(capacity)
	headings.fill(Vector2.DOWN)
	type_ids.resize(capacity)
	type_ids.fill(0)
	health.resize(capacity)
	health.fill(0.0)
	flash_until.resize(capacity)
	flash_until.fill(0.0)
	awake.resize(capacity)
	awake.fill(1)
	camp_ids.resize(capacity)
	camp_ids.fill(-1)
	boost_until.resize(capacity)
	boost_until.fill(0.0)
	camp_alarm.resize(maxi(max_camps, 1))
	camp_alarm.fill(0)
	mark_until.resize(capacity)
	mark_until.fill(0.0)
	stun_until.resize(capacity)
	stun_until.fill(0.0)
	speed_scale.resize(capacity)
	speed_scale.fill(1.0)
	slow_until.resize(capacity)
	slow_until.fill(0.0)
	slow_factor.resize(capacity)
	slow_factor.fill(1.0)
	power.resize(capacity)
	power.fill(1.0)
	scale.resize(capacity)
	scale.fill(1.0)
	elite.resize(capacity)
	elite.fill(0)
	boss_ids.resize(capacity)
	boss_ids.fill(-1)
	boss_index.resize(maxi(max_bosses, 1))
	boss_index.fill(-1)
	boss_despawned.resize(maxi(max_bosses, 1))
	boss_despawned.fill(0)
	dead_positions.resize(capacity)
	dead_positions.fill(Vector2.ZERO)
	dead_types.resize(capacity)
	dead_types.fill(0)
	dead_velocities.resize(capacity)
	dead_velocities.fill(Vector2.ZERO)
	dead_camps.resize(capacity)
	dead_camps.fill(-1)


## Returns the new enemy's index, or -1 if the pool is full. Without a camp,
## enemies spawn awake.
func spawn(pos: Vector2, type_id: int, max_health: float = 1.0, camp_id: int = -1,
		is_awake: bool = true) -> int:
	if count >= capacity:
		return -1
	var i := count
	positions[i] = pos
	velocities[i] = Vector2.ZERO
	# Sleeping camps face every which way.
	headings[i] = Vector2.from_angle(pos.x * 2.1 + pos.y * 3.7)
	type_ids[i] = type_id
	health[i] = max_health
	flash_until[i] = 0.0
	awake[i] = 1 if is_awake else 0
	camp_ids[i] = camp_id
	boost_until[i] = 0.0
	mark_until[i] = 0.0
	stun_until[i] = 0.0
	speed_scale[i] = 1.0
	slow_until[i] = 0.0
	slow_factor[i] = 1.0
	power[i] = 1.0
	scale[i] = 1.0
	elite[i] = 0
	boss_ids[i] = -1
	count += 1
	return i


## Makes an existing enemy a boss in the given slot.
func make_boss(i: int, slot: int) -> void:
	boss_ids[i] = slot
	boss_index[slot] = i
	boss_despawned[slot] = 0


## Indices are not stable: the enemy that was last now lives at i.
func despawn(i: int) -> void:
	if boss_ids[i] >= 0:
		boss_index[boss_ids[i]] = -1
	var last := count - 1
	if i != last:
		_move(last, i)
	count = last


## Removes every enemy with health <= 0, keeping survivors in order. Writes
## the dead into the dead_* arrays and returns how many died.
func remove_dead() -> int:
	var write := 0
	var dead := 0
	for read in count:
		if health[read] > 0.0:
			if write != read:
				_move(read, write)
			write += 1
		else:
			dead_positions[dead] = positions[read]
			dead_types[dead] = type_ids[read]
			dead_velocities[dead] = velocities[read]
			dead_camps[dead] = camp_ids[read]
			if boss_ids[read] >= 0:
				boss_index[boss_ids[read]] = -1
			dead += 1
	count = write
	return dead


## Removes every member of a camp without killing it (no dead_* entries),
## keeping the others in order. Returns how many left.
func remove_camp(camp: int) -> int:
	var write := 0
	for read in count:
		if camp_ids[read] != camp:
			if write != read:
				_move(read, write)
			write += 1
		elif boss_ids[read] >= 0:
			boss_index[boss_ids[read]] = -1
			boss_despawned[boss_ids[read]] = 1
	var removed := count - write
	count = write
	if camp >= 0 and camp < camp_alarm.size():
		camp_alarm[camp] = 0
	return removed


func clear() -> void:
	count = 0
	camp_alarm.fill(0)
	for slot in boss_index.size():
		if boss_index[slot] >= 0:
			boss_despawned[slot] = 1
	boss_index.fill(-1)


func _move(from: int, to: int) -> void:
	positions[to] = positions[from]
	velocities[to] = velocities[from]
	headings[to] = headings[from]
	type_ids[to] = type_ids[from]
	health[to] = health[from]
	flash_until[to] = flash_until[from]
	awake[to] = awake[from]
	camp_ids[to] = camp_ids[from]
	boost_until[to] = boost_until[from]
	mark_until[to] = mark_until[from]
	stun_until[to] = stun_until[from]
	speed_scale[to] = speed_scale[from]
	slow_until[to] = slow_until[from]
	slow_factor[to] = slow_factor[from]
	power[to] = power[from]
	scale[to] = scale[from]
	elite[to] = elite[from]
	var boss := boss_ids[from]
	boss_ids[to] = boss
	if boss >= 0:
		boss_index[boss] = to
