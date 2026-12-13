class_name CampSites
extends RefCounted
## Every camp site of one space (the open world or one dungeon), as parallel
## packed arrays: where it is, how big, how hard, and what it is now. The
## runtime part (state, alive, awake, timers) lives here too, so a space keeps
## its cleared camps and timers while the player is somewhere else.

enum State { DORMANT, SPAWNED, CLEARED }

## Static: fixed when the world is generated.
var centers := PackedVector2Array()
var sizes := PackedInt32Array()
var levels := PackedInt32Array()
var heavy_chance := PackedFloat32Array()
## 1 = a boss stands at the center.
var has_boss := PackedByteArray()
## 1 = a spawner: never clears, refills one monster every spawn_interval.
var is_spawner := PackedByteArray()
var spawn_interval := PackedFloat32Array()
## Seconds before a cleared camp comes back; 0 = at once, even next to the player.
var respawn_time := PackedFloat32Array()
## 1: every member that dies is replaced at once (dungeon camps), so the
## camp never clears; its kills drop loot one by one instead.
var respawn_on_death := PackedByteArray()
## Dungeons: how deep the site's room is (0 nearest the entrance).
var depth := PackedInt32Array()
## Swarm enemy types of ordinary and heavy members.
var light_type := PackedInt32Array()
var heavy_type := PackedInt32Array()
## A third kind (-1: none) and the chance each member is one.
var special_type := PackedInt32Array()
var special_chance := PackedFloat32Array()
## Elite pack affix (EliteConfig: 0 = ordinary camp).
var elite := PackedByteArray()
## The boss's second move (BossConfig.Move), for boss sites.
var boss_move := PackedByteArray()

## Runtime.
var state := PackedByteArray()
## Living members; the planned size while dormant, 0 once cleared.
var alive := PackedInt32Array()
var awake := PackedByteArray()
## Swarm time a cleared camp may come back, or a spawner may add its next monster.
var timer := PackedFloat32Array()


func size() -> int:
	return centers.size()


## Adds a site, dormant. Returns its index (the swarm camp id while active).
func add(center: Vector2, members: int, level: int, heavy: float, boss: bool = false,
		spawner: bool = false, interval: float = 0.0, respawn: float = 60.0,
		instant: bool = false) -> int:
	centers.append(center)
	sizes.append(members)
	levels.append(level)
	heavy_chance.append(heavy)
	has_boss.append(1 if boss else 0)
	is_spawner.append(1 if spawner else 0)
	spawn_interval.append(interval)
	respawn_time.append(respawn)
	respawn_on_death.append(1 if instant else 0)
	depth.append(0)
	light_type.append(0)
	heavy_type.append(1)
	special_type.append(-1)
	special_chance.append(0.0)
	elite.append(0)
	boss_move.append(0)
	state.append(State.DORMANT)
	alive.append(members)
	awake.append(0)
	timer.append(0.0)
	return centers.size() - 1


## Which monsters site s spawns: light for most members, heavy by its
## chance, special (if any) by its own.
func set_types(s: int, light: int, heavy: int, special: int = -1,
		special_odds: float = 0.0) -> void:
	light_type[s] = light
	heavy_type[s] = heavy
	special_type[s] = special
	special_chance[s] = special_odds if special >= 0 else 0.0


## Puts every site that isn't cleared back to dormant: its members left the
## swarm (the player left the space, or the swarm was cleared).
func put_to_sleep() -> void:
	for s in centers.size():
		if state[s] == State.SPAWNED:
			make_dormant(s)


func make_dormant(s: int) -> void:
	state[s] = State.DORMANT
	alive[s] = sizes[s]
	awake[s] = 0
