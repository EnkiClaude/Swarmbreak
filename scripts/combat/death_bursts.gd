class_name DeathBursts
extends RefCounted
## Exploding monsters (EnemyType.burst_damage > 0) burst where they die:
## an effect sized to burst_radius, and damage to the player if they stand
## inside it. Reads the deaths SwarmManager.resolve_deaths() just recorded.

## Damage and radius per type.
var _damage := PackedFloat32Array()
var _radius := PackedFloat32Array()
var _any := false
var _effects: EffectSystem
var _effect := -1


func _init(types: Array[EnemyType], effects: EffectSystem = null,
		effect: EffectType = null) -> void:
	for t in types:
		_damage.append(t.burst_damage)
		_radius.append(t.burst_radius)
		_any = _any or t.burst_damage > 0.0
	_effects = effects
	if effects != null and effect != null:
		_effect = effects.register(effect)


## Bursts this frame's dead exploders. Returns the damage reaching a player
## at player_pos (body radius player_radius), times damage_scale.
func burst(state: SwarmState, dead: int, player_pos: Vector2, player_radius: float,
		damage_scale: float) -> float:
	if not _any or dead <= 0:
		return 0.0
	var types := state.dead_types
	var positions := state.dead_positions
	var total := 0.0
	for k in dead:
		var t: int = types[k]
		if _damage[t] <= 0.0:
			continue
		var p: Vector2 = positions[k]
		var r: float = _radius[t]
		if _effects != null:
			_effects.spawn(_effect, Vector3(p.x, 0.0, p.y), r)
		var reach := r + player_radius
		if p.distance_squared_to(player_pos) <= reach * reach:
			total += _damage[t] * damage_scale
	return total
