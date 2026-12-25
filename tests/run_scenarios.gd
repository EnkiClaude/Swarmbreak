extends SceneTree
## Plays the real main scene headless with scripted input, so wiring, scene
## loading and per-frame code all run in the engine.
##   godot --headless --path . --fixed-fps 60 -s res://tests/run_scenarios.gd

const MAIN_SCENE := "res://scenes/main.tscn"
const SCENARIO_SAVE := "user://scenario_save.json"

var _failures: PackedStringArray = []
var _main: Node
var _swarm: SwarmManager
var _player: Player
var _effects: EffectSystem
var _touch: TouchControls
var _projectiles: ProjectileSystem
var _feedback: CombatFeedback
var _popup: BreakPopup
var _corpses: CorpseSystem
var _camera: CameraRig
var _world: WorldDirector
var _camps: CampDirector
var _slams_inside := 0
var _slams_outside := 0
var _slam_damage := 0.0


func _initialize() -> void:
	_run()


func _run() -> void:
	# Never touch a real save: use a scratch file, starting empty.
	var save_config := load("res://data/save.tres") as SaveConfig
	save_config.path = SCENARIO_SAVE
	DirAccess.remove_absolute(SCENARIO_SAVE)
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	root.add_child(_main)
	_swarm = _main.get_node("Swarm") as SwarmManager
	_player = _main.get_node("Player") as Player
	_effects = _main.get_node("Effects") as EffectSystem
	_touch = _main.get_node("TouchLayer/TouchControls") as TouchControls
	_projectiles = _main.get_node("Projectiles") as ProjectileSystem
	_feedback = _main.get_node("Feedback") as CombatFeedback
	_popup = _main.get_node("BreakPopup") as BreakPopup
	_corpses = _main.get_node("Corpses") as CorpseSystem
	_camera = _main.get_node("CameraRig") as CameraRig
	await _frames(5)  # nodes finish _ready during the first frames
	_world = _main.get("world") as WorldDirector
	_camps = _world.camps
	_god_mode(true)

	_scenario("the game starts in town", _starts_in_town)
	await _scenario_async("camps stream in around the player, asleep", _camps_stream_in)
	await _scenario_async("a new region is announced and its look eases in", _region_change)
	await _scenario_async("the right stick turns the camera and the aim follows", _camera_turns)
	await _scenario_async("a camp wakes when the player comes near", _camp_wakes_on_approach)
	await _scenario_async("lure wakes camps in range and hurries them", _lure_wakes_camps)
	await _scenario_async("clearing a camp drops loot you can pick up", _camp_drops_loot)
	await _scenario_async("with a full backpack, loot stays put until there's room", _full_backpack)
	await _scenario_async("the inventory tab salvages, compares and equips", _inventory_tab)
	await _scenario_async("the character screen pauses and spends points", _character_menu)
	await _scenario_async("player moves with move_right", _player_moves)
	await _scenario_async("debug_spawn adds a batch", _debug_spawn)
	await _scenario_async("swarm keeps out of the player", _swarm_keeps_distance)
	await _scenario_async("nova breaks a nearby pack", _nova_breaks_pack)
	await _scenario_async("a big break freezes, shakes, pops up and flings corpses", _break_feedback)
	await _scenario_async("kills give XP and level-ups refill and grant points", _xp_and_levels)
	await _scenario_async("Stormcaller novas send aftershocks", _stormcaller_aftershocks)
	await _scenario_async("refining raises an item, a failure keeps it, it never breaks", _refining)
	await _scenario_async("progress autosaves and loads back", _autosave_and_load)
	await _scenario_async("bolts burst on enemies ahead", _bolts_hit)
	await _scenario_async("touch move stick moves the player", _touch_move)
	await _scenario_async("touch FIRE stick fires and aims", _touch_fire)
	await _scenario_async("touch nova button casts the nova", _touch_nova)
	await _scenario_async("a boss telegraphs its slam; leaving the ring avoids it", _boss_slam)
	await _scenario_async("a slain boss drops rare loot and Geon", _boss_loot)
	await _scenario_async("enemies hurt the player; dodging grants i-frames", _damage_and_dodge)
	await _scenario_async("without mana the nova does not cast", _nova_needs_mana)
	await _scenario_async("a cleared camp comes back after its timer", _camp_respawns)
	await _scenario_async("far camps leave the swarm, near ones come in", _camps_stream_out)
	await _scenario_async("a gate leads into a dungeon and its exit back out", _dungeon_round_trip)
	await _scenario_async("dungeon monsters respawn the moment they die", _dungeon_refill)
	await _scenario_async("dungeon walls stop the player", _dungeon_walls)
	await _scenario_async("the Egg Keeper gives an egg that follows and levels", _keeper_and_pet)
	await _scenario_async("double-clicking an item wears it, again takes it off", _double_click)
	await _scenario_async("a town gate leads into the dungeon and back to town", _town_gate)
	await _scenario_async("a dungeon boss drops a piece of its set", _dungeon_set_drop)
	await _scenario_async("a talisman applied from the inventory adds its stats", _talisman_menu)
	await _scenario_async("in menus the controller's A presses and B closes", _menu_controller)
	await _scenario_async("dungeon room monsters stay in their room", _room_leash)
	await _scenario_async("the hero wears the gear it equips", _visible_gear)
	await _scenario_async("active skills cast, hit and grow with grades", _active_skills)
	await _scenario_async("shards summon the Dread Lord, who drops great loot", _summon_boss)
	await _scenario_async("the settings tab scales the HUD, sets the loot filter and lists the controls", _settings_tab)
	await _scenario_async("D-pad up drinks a health potion; town sells more", _potions)
	await _scenario_async("the map tab travels to a visited region", _map_travel)
	await _scenario_async("each class's fire button attacks its own way", _class_attacks)
	await _scenario_async("finishing a quest pays its gifts and starts the next", _quest_chain)
	await _scenario_async("dying sends the player back to town", _death_returns_to_town)
	await _scenario_async("New Game erases the save and starts over", _new_game)

	print("%d scenario checks failed" % _failures.size())
	for failure in _failures:
		print("FAIL " + failure)
	var code := 1 if not _failures.is_empty() else 0
	# Free the scene before quitting so teardown happens in a normal frame.
	_main.queue_free()
	await _frames(2)
	quit(code)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _scenario(title: String, body: Callable) -> void:
	print("RUN  " + title)
	body.call()


func _scenario_async(title: String, body: Callable) -> void:
	print("RUN  " + title)
	await body.call()


## Invulnerable so long scenarios can't kill the player by accident.
func _god_mode(on: bool) -> void:
	_player.vitals.invulnerable_until = 1.0e9 if on else 0.0


func _refill() -> void:
	_player.vitals.mana = _player.vitals.max_mana
	_player.vitals.health = _player.vitals.max_health


func _starts_in_town() -> void:
	_check(_world.space == WorldMap.OVERWORLD, "starts in the open world")
	_check(_world.is_town(), "starts in town (%s)" % _world.location_name())
	_check(_player.ground_position().distance_to(_world.map.town_spawn()) < 1.0,
			"standing at the town spawn")
	var overworld := _main.get_node_or_null("World/Overworld") as Node3D
	_check(overworld != null and overworld.visible, "the open world is shown")
	var hall := _main.get_node_or_null("World/Dungeon0") as Node3D
	_check(hall != null and not hall.visible, "dungeons are hidden")
	var awake := 0
	for i in _swarm.state.count:
		awake += _swarm.state.awake[i]
	_check(awake == 0, "%d enemies awake in town" % awake)


func _world_config() -> WorldConfig:
	return _main.get("world_config") as WorldConfig


## The open-world region (other than town) with the lowest level.
func _easy_region() -> int:
	var config := _world_config()
	var best := -1
	for r in config.regions.size():
		if not config.regions[r].is_town \
				and (best < 0 or config.regions[r].level < config.regions[best].level):
			best = r
	return best


func _camps_stream_in() -> void:
	var spot := _world.map.region_center(_easy_region())
	_teleport(spot)
	await _frames(30)
	var sites := _camps.sites
	var config := _world_config()
	var expected := 0
	var spawned := 0
	for s in sites.size():
		var d := sites.centers[s].distance_to(spot)
		if sites.state[s] == CampSites.State.SPAWNED:
			spawned += 1
			expected += sites.alive[s]
			_check(d <= config.despawn_radius, "site %d in the swarm is near (%.0f m)" % [s, d])
		elif sites.state[s] == CampSites.State.DORMANT:
			_check(d > config.spawn_radius, "site %d within reach streamed in (%.0f m)" % [s, d])
	_check(spawned >= 3, "%d camps streamed in" % spawned)
	_check(_swarm.enemy_count() == expected, "%d enemies vs %d camp members" % [
			_swarm.enemy_count(), expected])


func _region_change() -> void:
	var town := _world.map.town_spawn()
	_teleport(town)
	await _frames(3)
	_check(_world.is_town(), "back in town")
	var region := _easy_region()
	var hud := _main.get_node("HudLayer/Hud") as Hud
	_teleport(_world.map.region_center(region))
	await _frames(2)
	_check(_world.region == region, "entered region %d (in %d)" % [region, _world.region])
	_check(hud.banner_showing(), "the region's name is announced")
	var theme := _world_config().regions[region].theme
	_check(_world.atmosphere.target == theme, "the atmosphere heads for the region's look")
	await _frames(roundi(_world_config().atmosphere_blend_time * 60.0) + 30)
	_check(_world.atmosphere.fog_gap() < 0.001, "and settles there (gap %.4f)" %
			_world.atmosphere.fog_gap())


func _camera_turns() -> void:
	var yaw_before := _camera.yaw()
	Input.action_press("aim_right", 1.0)
	await _frames(30)
	Input.action_release("aim_right")
	await _frames(2)
	var turned := angle_difference(yaw_before, _camera.yaw())
	_check(turned < -0.5, "holding right turns the camera right (turned %.2f rad)" % turned)
	var forward := _camera.forward()
	_check(_player.aim_direction.dot(forward) > 0.99, "the aim follows the camera")
	var rig_ground := Vector2(_camera.global_position.x, _camera.global_position.z)
	_check(rig_ground.distance_to(_player.ground_position()) < 1.0, "the camera follows the player")
	_camera.reset_view()


func _go_to_town() -> void:
	_teleport(_world.map.town_spawn())


func _teleport(to: Vector2) -> void:
	_player.position = Vector3(to.x, 0.0, to.y)


func _camp_awake_members(camp: int) -> int:
	var n := 0
	for i in _swarm.state.count:
		if _swarm.state.camp_ids[i] == camp and _swarm.state.awake[i] != 0:
			n += 1
	return n


## A camp in the swarm and still asleep, or -1.
func _sleeping_camp(exclude: int = -1) -> int:
	var sites := _camps.sites
	for s in sites.size():
		if s != exclude and sites.state[s] == CampSites.State.SPAWNED and sites.awake[s] == 0 \
				and sites.is_spawner[s] == 0 and sites.has_boss[s] == 0:
			return s
	return -1


## A spot just outside a camp's aggro range, on the side away from every other camp.
func _beside(camp: int, gap: float) -> Vector2:
	var center := _camps.sites.centers[camp]
	var region_center := _world.map.region_center(_world.map.region_at(center))
	var away := (region_center - center).normalized() if center != region_center else Vector2.RIGHT
	return center + away * (_world_config().aggro_radius + gap)


func _camp_wakes_on_approach() -> void:
	_teleport(_world.map.region_center(_easy_region()))
	await _frames(20)
	var camp := _sleeping_camp()
	_check(camp >= 0, "a sleeping camp nearby")
	if camp < 0:
		return
	var center := _camps.sites.centers[camp]
	_teleport(_beside(camp, 4.0))
	await _frames(5)
	_check(_camps.sites.awake[camp] == 0, "camp stays asleep outside aggro range")
	_teleport(center + (_beside(camp, 4.0) - center).normalized() * (_world_config().aggro_radius - 2.0))
	await _frames(3)
	_check(_camps.sites.awake[camp] == 1, "camp wakes inside aggro range")
	_check(_camp_awake_members(camp) == _camps.sites.alive[camp],
			"all %d members woke (%d)" % [_camps.sites.alive[camp], _camp_awake_members(camp)])
	_go_to_town()


func _lure_wakes_camps() -> void:
	var target := _sleeping_camp()
	_check(target >= 0, "a sleeping camp to lure")
	if target < 0:
		return
	var lure: LureConfig = _player.config.lure
	var center: Vector2 = _camps.sites.centers[target]
	var spot := _beside(target, 6.0)
	_teleport(spot)
	await _frames(2)
	_check(_camps.sites.awake[target] == 0, "camp still asleep before the lure")
	_refill()
	Input.action_press("skill_lure")
	await _frames(1)
	Input.action_release("skill_lure")
	await _frames(1)
	_check(_camps.sites.awake[target] == 1, "lure woke camp %d from %.0f m" % [
			target, spot.distance_to(center)])
	var spent := _player.vitals.max_mana - _player.vitals.mana
	_check(spent > lure.mana_cost * 0.8, "lure cost mana (%.1f)" % spent)
	var boosted := 0
	for i in _swarm.state.count:
		if _swarm.state.camp_ids[i] == target and _swarm.state.boost_until[i] > _swarm.now():
			boosted += 1
	_check(boosted > 0, "lured enemies are sped up")
	_go_to_town()


func _player_moves() -> void:
	var start := _player.position
	Input.action_press("move_right")
	await _frames(30)
	Input.action_release("move_right")
	var moved := _player.position.distance_to(start)
	_check(moved > 1.0, "player moved only %.2f m in 30 frames" % moved)


func _debug_spawn() -> void:
	var before := _swarm.enemy_count()
	var press := InputEventAction.new()
	press.action = "debug_spawn"
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(2)
	var release := InputEventAction.new()
	release.action = "debug_spawn"
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(1)
	var added := _swarm.enemy_count() - before
	_check(added == _swarm.config.debug_spawn_batch, "debug_spawn added %d enemies" % added)


func _swarm_keeps_distance() -> void:
	await _frames(300)
	var player_xz := _player.ground_position()
	var min_d: float = _player.config.radius + _swarm.config.enemy_types[0].body_radius - 0.05
	var inside := 0
	for i in _swarm.state.count:
		if _swarm.state.positions[i].distance_to(player_xz) < min_d:
			inside += 1
	_check(inside == 0, "%d enemies overlap the player after 300 frames" % inside)


## Clears the swarm and places a tight pack around a point.
func _place_pack(center: Vector2, radius: float, amount: int) -> void:
	_swarm.state.clear()
	for i in amount:
		var r := radius * sqrt(float(i + 1) / amount)
		_swarm.spawn_at(center + Vector2.from_angle(i * 2.39996) * r)


func _nova_breaks_pack() -> void:
	await _frames(70)  # let any earlier cooldown run out
	var nova: NovaConfig = _player.config.nova
	_refill()
	_place_pack(_player.ground_position(), nova.radius * 0.8, 150)
	var kills_before := _swarm.total_kills
	Input.action_press("attack_nova")
	await _frames(2)
	Input.action_release("attack_nova")
	var kills := _swarm.total_kills - kills_before
	_check(kills >= 100, "nova killed only %d of a 150 pack inside its radius" % kills)
	_check(_swarm.best_break >= kills, "best break recorded (%d)" % _swarm.best_break)
	var callout := (_popup.get_child(0) as Label).text
	_check(callout.contains("BREAK") and callout.contains("% XP"),
			"the break callout shows its XP bonus (%s)" % callout.replace("\n", " / "))
	_check(_effects.active_count() > 0, "death and nova effects are showing")
	var numbers := _main.get_node("DamageNumbers") as DamageNumbers
	_check(numbers.active_count() > 0, "damage numbers float over the pack")
	await _frames(120)  # level-up light pillars last 1.5 s
	_check(_effects.active_count() == 0, "effects expire (%d left)" % _effects.active_count())


func _bolts_hit() -> void:
	var aim := Vector2(_player.aim_direction.x, _player.aim_direction.z)
	_place_pack(_player.ground_position() + aim * 8.0, 1.5, 40)
	var kills_before := _swarm.total_kills
	Input.action_press("attack_fire")
	await _frames(90)
	Input.action_release("attack_fire")
	var kills := _swarm.total_kills - kills_before
	_check(kills > 0, "bolts killed nothing in a pack 8 m ahead")


func _touch_move() -> void:
	_touch.set_active(true)
	var start := _player.position
	var at := _touch.size * Vector2(0.2, 0.7)
	_touch.handle_touch(0, at, true)
	_touch.handle_drag(0, at + Vector2(100.0, 0.0))
	await _frames(30)
	_touch.handle_touch(0, at + Vector2(100.0, 0.0), false)
	var moved := _player.position.distance_to(start)
	_check(moved > 1.0, "touch stick moved the player only %.2f m" % moved)
	_check(Input.get_action_strength("move_right") == 0.0, "move released after lifting the thumb")


func _touch_fire() -> void:
	await _frames(20)
	var fired_before := _projectiles.fired_total
	var center := _touch.size * _touch.config.fire_button_position
	_touch.handle_touch(1, center, true)
	_touch.handle_drag(1, center + Vector2(0.0, -100.0))
	await _frames(30)
	_touch.handle_touch(1, center, false)
	var fired := _projectiles.fired_total - fired_before
	_check(fired >= 2, "holding FIRE fired %d bolts in half a second" % fired)
	var aim := _player.aim_direction
	var screen_up := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, _camera.yaw())
	_check(aim.dot(screen_up) > 0.9, "dragging FIRE up aims screen-up (aim %s)" % aim)
	await _frames(10)
	var after := _projectiles.fired_total
	await _frames(20)
	_check(_projectiles.fired_total == after, "firing stops after lifting the thumb")
	var right_half := _touch.size * Vector2(0.7, 0.4)
	_touch.handle_touch(3, right_half, true)
	await _frames(20)
	_touch.handle_touch(3, right_half, false)
	_check(_projectiles.fired_total == after, "touching empty screen does not fire")


func _touch_nova() -> void:
	await _frames(80)  # nova cooldown
	_refill()
	_place_pack(_player.ground_position(), 4.0, 60)
	var kills_before := _swarm.total_kills
	var button := _touch.size * _touch.config.nova_button_position
	_touch.handle_touch(2, button, true)
	await _frames(2)
	_touch.handle_touch(2, button, false)
	await _frames(1)  # button releases go through the input queue
	var kills := _swarm.total_kills - kills_before
	_check(kills >= 40, "touch nova killed only %d of 60 nearby" % kills)
	_check(not Input.is_action_pressed("attack_nova"), "nova released after lifting the finger")


func _break_feedback() -> void:
	await _frames(80)  # nova cooldown
	_refill()
	_place_pack(_player.ground_position(), 4.5, 120)
	var trauma_before := _camera.trauma
	Input.action_press("attack_nova")
	await _frames(1)
	Input.action_release("attack_nova")
	_check(_feedback.hitstop_remaining > 0.0, "a 120-enemy break starts a freeze-frame")
	_check(_camera.trauma > trauma_before + 0.3, "the camera shakes (trauma %.2f)" % _camera.trauma)
	_check(_popup.is_showing(), "the BREAK popup shows")
	await _frames(1)
	_check(_popup.is_showing(), "the BREAK popup is still up the frame after (not replaced)")
	_check(_corpses.active_count() >= 100, "corpses fly (%d)" % _corpses.active_count())
	var frozen_at := _player.position
	Input.action_press("move_right")
	await _frames(3)
	_check(_player.position == frozen_at, "the player is frozen during hit-stop")
	await _frames(20)
	Input.action_release("move_right")
	_check(_player.position != frozen_at, "the game resumes after hit-stop")
	await _frames(70)
	_check(_corpses.active_count() == 0, "corpses clear away (%d left)" % _corpses.active_count())
	_check(not _popup.is_showing(), "the popup fades out")


func _damage_and_dodge() -> void:
	_refill()
	_god_mode(false)
	_place_pack(_player.ground_position(), 1.6, 24)
	await _frames(30)
	var vitals := _player.vitals
	_check(vitals.health < vitals.max_health - 5.0, "touching enemies hurt (%.1f hp)" % vitals.health)
	Input.action_press("dodge")
	await _frames(1)
	Input.action_release("dodge")
	_check(_player.is_dashing(), "dodge starts a dash")
	var during := vitals.health
	await _frames(5)
	_check(vitals.health >= during, "no damage during the dodge (%.2f -> %.2f)" % [
			during, vitals.health])
	_swarm.state.clear()
	_refill()
	_god_mode(true)


func _nova_needs_mana() -> void:
	await _frames(80)  # nova cooldown
	_place_pack(_player.ground_position(), 4.0, 40)
	_player.vitals.mana = 0.0
	var kills_before := _swarm.total_kills
	Input.action_press("attack_nova")
	await _frames(2)
	Input.action_release("attack_nova")
	_check(_swarm.total_kills == kills_before, "no nova without mana")
	_refill()


func _death_returns_to_town() -> void:
	_teleport(_world.map.region_center(_easy_region()))
	await _frames(5)
	_god_mode(false)
	var progress := _main_var("progress") as PlayerProgress
	var level := progress.level
	progress.xp = progress.xp_to_next() * 0.5
	var xp_before := progress.xp
	_player.vitals.health = 1.0
	_place_pack(_player.ground_position(), 1.6, 24)
	await _frames(20)
	_check(_player.vitals.is_dead(), "player died to the pack")
	_check(_popup.is_showing(), "death message shows")
	_check(progress.xp < xp_before, "dying cost some XP (%.1f -> %.1f)" % [xp_before, progress.xp])
	_check(progress.xp > xp_before * 0.5, "but only a little")
	_check_eq_level(progress, level)
	await _frames(roundi(_player.config.respawn_delay * 60.0) + 10)
	_check(not _player.vitals.is_dead(), "player is back after the respawn delay")
	_check(_world.is_town(), "woke up in town (%s)" % _world.location_name())
	_check(_player.vitals.health == _player.vitals.max_health, "at full health")
	_god_mode(true)


func _check_eq_level(progress: PlayerProgress, level: int) -> void:
	_check(progress.level == level, "dying never costs a level (%d)" % progress.level)


func _camp_respawns() -> void:
	var config := _world_config()
	_teleport(_world.map.region_center(_easy_region()))
	await _frames(20)
	var camp := _sleeping_camp()
	_check(camp >= 0, "a camp to clear")
	if camp >= 0:
		# Each site keeps its own respawn time; shorten this one's.
		var saved_time := _camps.sites.respawn_time[camp]
		_camps.sites.respawn_time[camp] = 0.5
		for i in _swarm.state.count:
			if _swarm.state.camp_ids[i] == camp:
				_swarm.state.health[i] = 0.0
		await _frames(2)
		_check(_camps.sites.state[camp] == CampSites.State.CLEARED, "camp %d cleared" % camp)
		_teleport(_camps.sites.centers[camp] + Vector2(config.respawn_min_distance + 6.0, 0.0))
		await _frames(60)
		_check(_camps.sites.state[camp] == CampSites.State.SPAWNED,
				"camp %d came back (state %d)" % [camp, _camps.sites.state[camp]])
		_camps.sites.respawn_time[camp] = saved_time


func _camps_stream_out() -> void:
	var config := _world_config()
	var near := _world.map.region_center(_easy_region())
	_teleport(near)
	await _frames(20)
	var before := _swarm.enemy_count()
	# Opposite side of the world: the old camps (asleep) leave.
	_teleport(-near)
	await _frames(20)
	var sites := _camps.sites
	for s in sites.size():
		if sites.state[s] == CampSites.State.SPAWNED and sites.awake[s] == 0:
			_check(sites.centers[s].distance_to(-near) <= config.despawn_radius,
					"sleeping site %d out of range left" % s)
	_check(before > 0, "there were camps before (%d)" % before)


func _dungeon_round_trip() -> void:
	var map := _world.map
	_teleport(map.gate_exit_point(0))
	await _frames(5)
	_teleport(map.gate_position(0))
	var config := _world_config()
	await _frames(roundi(config.fade_time * 60.0) * 2 + 20)
	_check(_world.space == 0, "inside dungeon 0 (space %d)" % _world.space)
	_check(not _world.is_travelling() and _world.fade == 0.0, "faded back in")
	_check(_player.ground_position().distance_to(map.arrival_point(0)) < 1.0,
			"standing at the arrival point")
	var hall := _main.get_node("World/Dungeon0") as Node3D
	var overworld := _main.get_node("World/Overworld") as Node3D
	_check(hall.visible and not overworld.visible, "only the dungeon is shown")
	_check(_world.level() == config.dungeons[0].level, "dungeon level applies")
	_check(_swarm.damage_multiplier > 1.0, "dungeon monsters hit harder (%.2f)" %
			_swarm.damage_multiplier)
	_check(_swarm.enemy_count() > 0, "dungeon camps streamed in (%d)" % _swarm.enemy_count())
	_teleport(map.exit_position(0))
	await _frames(roundi(config.fade_time * 60.0) * 2 + 20)
	_check(_world.space == WorldMap.OVERWORLD, "back in the open world")
	_check(_player.ground_position().distance_to(map.gate_exit_point(0)) < 1.0,
			"standing outside the gate")


func _dungeon_refill() -> void:
	var map := _world.map
	_world.enter(0, map.arrival_point(0))
	await _frames(5)
	var sites := _camps.sites
	var camp := -1
	for s in sites.size():
		if sites.is_spawner[s] == 0 and sites.has_boss[s] == 0:
			camp = s
			break
	_check(camp >= 0, "the dungeon has a camp")
	if camp < 0:
		return
	var full := _members_of(camp)
	for i in _swarm.state.count:
		if _swarm.state.camp_ids[i] == camp:
			_swarm.state.health[i] = 0.0
	await _frames(3)
	_check(_members_of(camp) == full, "every one came straight back (%d of %d)" %
			[_members_of(camp), full])
	_world.return_to_town()
	await _frames(2)


func _dungeon_walls() -> void:
	var map := _world.map
	_world.enter(0, map.arrival_point(0))
	await _frames(3)
	var layout := map.layouts[0]
	# In the corridor past the lobby, walking into its west wall.
	var corridor := layout.corridors[0]
	_teleport(Vector2(corridor.position.x + 1.5, corridor.get_center().y))
	Input.action_press("move_left")
	await _frames(40)
	Input.action_release("move_left")
	_check(_player.position.x > corridor.position.x - 0.05,
			"the corridor wall stopped the player (x %.2f)" % _player.position.x)
	_check(not _swarm.is_wall(_player.ground_position()), "never inside a wall")
	_world.return_to_town()
	await _frames(2)


func _keeper_and_pet() -> void:
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	var inventory := _main_var("inventory") as Inventory
	var pets := _main_var("pets") as PetSystem
	var config := _main_var("pet_config") as PetConfig
	inventory.equipped[Inventory.Equip.PET] = null
	_teleport(_world.map.town_spawn() + config.keeper_offset + Vector2(0.0, 1.0))
	await _frames(3)
	_check(menu.is_open() and menu.tab == CharacterMenu.Tab.PET,
			"walking up to the Egg Keeper opens her eggs")
	menu.take_egg(1)
	var pet := inventory.equipped[Inventory.Equip.PET]
	_check(pet != null and pet.pet_type == 1, "her egg is in the pet slot")
	menu.close()
	_go_to_town()
	await _frames(10)
	_check(pets.visible, "the egg follows the player")
	var progress := _main_var("progress") as PlayerProgress
	var player_before := [progress.level, progress.xp]
	var before := pet.pet_xp + pet.pet_level * 1000.0
	pets.gain_kill_xp(200.0)
	_check(pet.pet_xp + pet.pet_level * 1000.0 > before, "kills give the pet XP")
	_check(progress.level == player_before[0] and progress.xp == player_before[1],
			"the pet's XP is a bonus: the player's isn't touched")
	pet.pet_level = 10
	PetRules.refresh(config, pet)
	await _frames(3)
	var loot := _main.get_node("Loot") as LootSystem
	_check(loot.collect_radius > 3.0, "a hatched pet collects loot around the player (%.1f m)" %
			loot.collect_radius)
	# A pile past the player's own magnet but in the pet's range: the pet
	# flies over and brings it in.
	var inventory_now := _main_var("inventory") as Inventory
	var geon_before := inventory_now.stones
	var away := _player.ground_position() + Vector2(-9.0, 0.0)
	loot.place_geon(5, away)
	var closest := INF
	for n in 90:
		await _frames(1)
		closest = minf(closest, Vector2(pets.position.x, pets.position.z).distance_to(away))
		if inventory_now.stones > geon_before:
			break
	_check(closest < 1.5, "the pet flew to the drop (got within %.1f m)" % closest)
	_check(inventory_now.stones >= geon_before + 5, "and picked it up (%d -> %d)" % [geon_before,
			inventory_now.stones])


func _double_click() -> void:
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	var inventory := _main_var("inventory") as Inventory
	var boots := ItemData.new()
	boots.slot = AffixDef.Slot.BOOTS
	boots.item_name = "Test Boots"
	inventory.equipped[Inventory.Equip.BOOTS] = null
	inventory.backpack.append(boots)
	menu.open(CharacterMenu.Tab.INVENTORY)
	await _frames(1)
	menu.select_item(boots)
	menu.select_item(boots)
	_check(inventory.equipped[Inventory.Equip.BOOTS] == boots, "double-click wore the boots")
	menu.select_item(boots)
	menu.select_item(boots)
	_check(inventory.equipped[Inventory.Equip.BOOTS] == null and inventory.backpack.has(boots),
			"double-click again took them off")
	inventory.backpack.erase(boots)
	menu.close()
	await _frames(1)


func _town_gate() -> void:
	var map := _world.map
	_go_to_town()
	await _frames(3)
	_teleport(map.town_gate_position(0))
	var config := _world_config()
	await _frames(roundi(config.fade_time * 60.0) * 2 + 20)
	_check(_world.space == 0, "the town gate leads into dungeon 0")
	_teleport(map.exit_position(0))
	await _frames(roundi(config.fade_time * 60.0) * 2 + 20)
	_check(_world.is_town(), "and its exit back to town (%s)" % _world.location_name())


func _members_of(camp: int) -> int:
	var n := 0
	for i in _swarm.state.count:
		if _swarm.state.camp_ids[i] == camp:
			n += 1
	return n


func _main_var(name: String) -> Variant:
	return _main.get(name)


func _camp_drops_loot() -> void:
	var loot := _main.get_node("Loot") as LootSystem
	var inventory := _main_var("inventory") as Inventory
	_teleport(_world.map.region_center(_easy_region()))
	await _frames(20)
	var camp := _sleeping_camp()
	_check(camp >= 0, "a camp to clear")
	if camp < 0:
		return
	var at := Vector2.ZERO
	for i in _swarm.state.count:
		if _swarm.state.camp_ids[i] == camp:
			_swarm.state.health[i] = 0.0
			at = _swarm.state.positions[i]
	var before := loot.ground_count()
	var geon_before := inventory.stones
	# Gear and talisman drops are chance; switch them off to check the Geon.
	var loot_config := _main_var("loot_config") as LootConfig
	var item_chance := loot_config.item_drop_chance
	var talisman_chance := loot_config.talisman_drop_chance
	loot_config.item_drop_chance = 0.0
	loot_config.talisman_drop_chance = 0.0
	await _frames(2)
	loot_config.item_drop_chance = item_chance
	loot_config.talisman_drop_chance = talisman_chance
	_check(_camps.sites.alive[camp] == 0, "camp %d cleared" % camp)
	var dropped := loot.ground_count() - before
	_check(dropped >= 1, "camp dropped %d things" % dropped)
	var piles := loot.ground_geon()
	_check(piles > 0, "Geon piles (%d on the ground)" % piles)
	_teleport(at)
	await _frames(40)
	_check(inventory.stones >= geon_before + piles,
			"walked over it and picked up %d Geon" % (inventory.stones - geon_before))
	_check(loot.ground_count() == before, "nothing left on the ground")
	_go_to_town()


func _character_menu() -> void:
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	var progress := _main_var("progress") as PlayerProgress
	var stats := _main_var("stats") as PlayerStats
	var press := InputEventAction.new()
	press.action = "character_menu"
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(2)
	_check(menu.is_open(), "menu opens")
	_check(paused, "game pauses")
	var t := _swarm.now()
	await _frames(10)
	_check(_swarm.now() == t, "simulation stands still while paused")
	var tree := _main_var("skill_tree") as SkillTree
	var shockwave := -1
	for k in tree.skills.size():
		if tree.skills[k].stat == PlayerStat.Id.NOVA_DAMAGE:
			shockwave = k
	progress.skill_points += 1
	var before := stats.value(PlayerStat.Id.NOVA_DAMAGE)
	menu.rank_up(shockwave)
	_check(stats.value(PlayerStat.Id.NOVA_DAMAGE) > before, "spending a point raised nova damage")
	var table := _main_var("attribute_table") as AttributeTable
	var strength: int = table.attributes[0].stats[0]
	var str_before := stats.value(strength)
	progress.attribute_points += 5
	menu.raise_attribute(0, 5)
	_check(progress.attributes[0] >= 5, "five points went into %s" % table.attributes[0].display_name)
	_check(stats.value(strength) > str_before, "and its stat grew")
	menu.close()
	await _frames(2)
	_check(not paused, "closing unpauses")
	_check(not Input.emulate_mouse_from_touch, "touch is touch again after closing")


func _xp_and_levels() -> void:
	var progress := _main_var("progress") as PlayerProgress
	var gained_before := progress.xp
	var level_before := progress.level
	await _frames(80)
	_refill()
	_place_pack(_player.ground_position(), 4.0, 50)
	Input.action_press("attack_nova")
	await _frames(2)
	Input.action_release("attack_nova")
	_check(progress.level > level_before or progress.xp > gained_before, "kills gave XP")
	var level := progress.level
	var points := progress.skill_points
	_player.vitals.health = 10.0
	progress.add_xp(progress.xp_to_next())
	await _frames(2)
	_check(progress.level == level + 1, "levelled up")
	_check(progress.skill_points == points + 1, "got a skill point")
	_check(_player.vitals.health == _player.vitals.max_health, "level-up refills health")



func _bosses() -> BossSystem:
	return _main_var("bosses") as BossSystem


func _camp_has_boss(camp: int) -> bool:
	for i in _swarm.state.count:
		if _swarm.state.camp_ids[i] == camp and _swarm.state.boss_ids[i] >= 0:
			return true
	return false


## Clears the swarm and spawns one lone, awake boss next to the player.
func _lone_boss(offset: Vector2) -> int:
	var bosses := _bosses()
	_swarm.state.clear()
	bosses.reset()
	var boss_type: int = (_main_var("boss_config") as BossConfig).type_index
	var i := _swarm.spawn_at(_player.ground_position() + offset, boss_type)
	return bosses.add(i, 5000.0)


func _on_test_slam(_center: Vector2, inside: bool, damage: float) -> void:
	if inside:
		_slams_inside += 1
	else:
		_slams_outside += 1
	_slam_damage += damage


func _boss_slam() -> void:
	var bosses := _bosses()
	var config := _main_var("boss_config") as BossConfig
	bosses.slammed.connect(_on_test_slam)
	_refill()
	var slot := _lone_boss(Vector2(3.0, 0.0))
	var frames := 0
	while not bosses.is_winding_up(slot) and frames < 300:
		await _frames(1)
		frames += 1
	_check(bosses.is_winding_up(slot), "boss starts a slam when the player is close")
	# Leave the ring before it lands.
	var center: Vector2 = _swarm.state.positions[bosses.index_of(slot)]
	_teleport(center + Vector2(config.slam_radius + 4.0, 0.0))
	await _frames(roundi(config.slam_windup * 60.0) + 5)
	_check(_slams_outside == 1 and _slams_inside == 0, "the slam missed (out %d, in %d)" % [
			_slams_outside, _slams_inside])
	# Next slam: stand in it, vulnerable.
	_god_mode(false)
	_refill()
	frames = 0
	while _slams_inside == 0 and frames < 600:
		var boss_pos: Vector2 = _swarm.state.positions[bosses.index_of(slot)]
		_teleport(boss_pos + Vector2(2.0, 0.0))
		await _frames(1)
		frames += 1
	_check(_slams_inside >= 1, "a second slam came")
	_check(_slam_damage > config.slam_damage * 0.5, "standing in it hurts (%.1f)" % _slam_damage)
	bosses.slammed.disconnect(_on_test_slam)
	_god_mode(true)
	_refill()
	_go_to_town()


func _boss_loot() -> void:
	var bosses := _bosses()
	var loot := _main.get_node("Loot") as LootSystem
	var inventory := _main_var("inventory") as Inventory
	var loot_config := _main_var("loot_config") as LootConfig
	# Items are rare drops now; make this boss's drops all items to check them.
	var item_chance := loot_config.item_drop_chance
	loot_config.item_drop_chance = 1.0
	var slot := _lone_boss(Vector2(12.0, 0.0))
	var stones := inventory.stones
	var on_ground := loot.ground_count()
	_swarm.state.health[bosses.index_of(slot)] = 0.0
	await _frames(3)
	loot_config.item_drop_chance = item_chance
	_check(bosses.alive_count() == 0, "boss is dead")
	_check(loot.ground_geon() > 0, "boss dropped a pile of Geon")
	_check(loot.ground_count() > on_ground + 1, "and items")
	_teleport(_player.ground_position() + Vector2(12.0, 0.0))
	await _frames(40)
	_check(inventory.stones > stones, "picked up the boss's Geon (%d -> %d)" % [stones,
			inventory.stones])
	var rare := false
	for item in inventory.backpack + inventory.equipped:
		if item != null and item.rarity >= 2:
			rare = true
	_check(rare, "a rare item from the boss is in the inventory")
	_go_to_town()


func _stormcaller_aftershocks() -> void:
	var progress := _main_var("progress") as PlayerProgress
	var jobs := _main_var("job_tree") as JobTree
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	progress.level = maxi(progress.level, jobs.unlock_level)
	menu.open()
	await _frames(1)
	menu.choose_job(0)
	menu.close()
	await _frames(1)
	_check(progress.job == 0, "became a Stormcaller")
	await _frames(80)  # nova cooldown
	_refill()
	_place_pack(_player.ground_position(), 9.0, 120)
	Input.action_press("attack_nova")
	await _frames(1)
	Input.action_release("attack_nova")
	var combat := _main_var("combat") as PlayerCombat
	_check(combat.pending_aftershocks() >= 1, "an aftershock is queued")
	await _frames(60)
	_check(combat.pending_aftershocks() == 0, "aftershocks went off")


func _refining() -> void:
	var inventory := _main_var("inventory") as Inventory
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	var item: ItemData = null
	for equipped in inventory.equipped:
		if equipped != null:
			item = equipped
			break
	if item == null:
		# Items are rare drops now: wear one to refine.
		item = ItemGenerator.new(_main_var("loot_config") as LootConfig, 3).roll(1)
		inventory.equipped[inventory.target_for(item)] = item
		inventory.notify_changed()
	inventory.stones = 500
	menu.open()
	var outcomes := {}
	for n in 40:
		outcomes[menu.refine(item)] = true
	menu.close()
	_check(outcomes.has(Refinery.Result.SUCCESS), "some refines succeed")
	_check(inventory.is_equipped(item), "the item is still equipped")
	_check(item.upgrade_level >= 0 and item.upgrade_level <= 10,
			"level %d in range" % item.upgrade_level)
	_check(inventory.stones < 500, "stones were spent")


func _autosave_and_load() -> void:
	var progress := _main_var("progress") as PlayerProgress
	var inventory := _main_var("inventory") as Inventory
	var save := _main_var("save") as SaveManager
	inventory.add_stones(7)
	_check(save.is_dirty(), "a change schedules an autosave")
	await _frames(roundi(1.5 * 60.0) + 10)
	_check(not save.is_dirty(), "autosave written after the delay")
	_check(FileAccess.file_exists(SCENARIO_SAVE), "save file exists")
	# Load the file into fresh objects, as a restart would.
	var jobs := _main_var("job_tree") as JobTree
	var copy := PlayerProgress.new(_main_var("progression_config") as ProgressionConfig,
			_main_var("skill_tree") as SkillTree, _main_var("attribute_table") as AttributeTable)
	var copy_inventory := Inventory.new(inventory.backpack_size)
	var store := SaveStore.new(SCENARIO_SAVE)
	SaveCodec.decode(store.read(), copy, copy_inventory, jobs, 50, 10)
	_check(copy.level == progress.level and copy.job == progress.job,
			"level %d and job %d restored" % [copy.level, copy.job])
	_check(copy_inventory.stones == inventory.stones, "stones restored")
	var equipped := 0
	for item in copy_inventory.equipped:
		if item != null:
			equipped += 1
	var live_equipped := 0
	for item in inventory.equipped:
		if item != null:
			live_equipped += 1
	_check(equipped == live_equipped, "equipped items restored (%d)" % equipped)


func _new_game() -> void:
	var progress := _main_var("progress") as PlayerProgress
	var inventory := _main_var("inventory") as Inventory
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	menu.open()
	menu.press_new_game()
	_check(menu.is_open(), "first press only asks to confirm")
	menu.press_new_game()
	await _frames(2)
	_check(not menu.is_open() and not paused, "confirmed: menu closed, game running")
	_check(progress.level == 1 and progress.job == -1, "back to a level 1 character")
	_check(inventory.stones == 0 and inventory.backpack.is_empty(), "inventory emptied")
	_check(_world.is_town(), "back in town")
	var data := SaveStore.new(SCENARIO_SAVE).read()
	_check(int(data.get("progress", {}).get("level", 0)) == 1, "the save was overwritten")


func _full_backpack() -> void:
	var loot := _main.get_node("Loot") as LootSystem
	var inventory := _main_var("inventory") as Inventory
	var saved_backpack := inventory.backpack.duplicate()
	var saved_equipped := inventory.equipped.duplicate()
	# Weapon slot taken and the backpack full of weapons.
	var filler := ItemData.new()
	filler.slot = AffixDef.Slot.WEAPON
	filler.item_name = "Filler"
	inventory.equipped[AffixDef.Slot.WEAPON] = filler
	while inventory.backpack.size() < inventory.backpack_size:
		inventory.backpack.append(filler)
	loot.clear()
	var item := ItemData.new()
	item.slot = AffixDef.Slot.WEAPON
	item.item_name = "Dropped Wand"
	var spot := _player.ground_position() + Vector2(2.5, 0.0)
	loot.place(item, spot)
	await _frames(60)
	_check(loot.ground_count() == 1, "the item wasn't picked up")
	_check(loot.item_position(0).distance_to(spot) < 0.01,
			"the item stayed where it dropped (moved %.2f m)" % loot.item_position(0).distance_to(spot))
	_teleport(spot)
	await _frames(30)
	_check(loot.ground_count() == 1, "standing on it with no room doesn't pick it up")
	inventory.discard(0)
	await _frames(30)
	_check(loot.ground_count() == 0, "once there's room, it's picked up")
	_check(inventory.backpack.has(item), "it went into the backpack")
	inventory.backpack.assign(saved_backpack)
	inventory.equipped.assign(saved_equipped)
	inventory.notify_changed()
	_teleport(Vector2.ZERO)


func _inventory_tab() -> void:
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	var inventory := _main_var("inventory") as Inventory
	var loot_config := _main_var("loot_config") as LootConfig
	var saved_backpack := inventory.backpack.duplicate()
	var saved_equipped := inventory.equipped.duplicate()
	inventory.backpack.clear()
	var worn := ItemData.new()
	worn.slot = AffixDef.Slot.AMULET
	worn.rarity = 1
	worn.item_name = "Old Charm"
	worn.stats = PackedInt32Array([PlayerStat.Id.NOVA_RADIUS])
	worn.values = PackedFloat32Array([0.05])
	inventory.equipped[AffixDef.Slot.AMULET] = worn
	var better := ItemData.new()
	better.slot = AffixDef.Slot.AMULET
	better.rarity = 2
	better.item_name = "Bright Charm"
	better.stats = PackedInt32Array([PlayerStat.Id.NOVA_RADIUS])
	better.values = PackedFloat32Array([0.09])
	inventory.backpack.append(better)
	for n in 3:
		var junk := ItemData.new()
		junk.slot = AffixDef.Slot.WEAPON
		junk.item_name = "Junk"
		inventory.backpack.append(junk)
	# I (or Y) opens straight to the inventory.
	var press := InputEventAction.new()
	press.action = "menu_inventory"
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(2)
	_check(menu.is_open() and menu.tab == CharacterMenu.Tab.INVENTORY, "opened on the inventory tab")
	await _frames(2)
	_check(not menu.tooltip_showing() and menu.selected_item() == null,
			"opening shows no tooltip and selects nothing")
	var stones := inventory.stones
	var gained := menu.salvage_all(0)
	_check(gained == loot_config.salvage_stones[0] * 3, "salvaged the 3 commons (%d)" % gained)
	_check(inventory.stones == stones + gained and inventory.backpack.size() == 1,
			"only the rare charm is left")
	_check(menu.salvage_all(1) == 0, "salvage-all magic asks to confirm first")
	menu.select_item(better)
	_check(menu.selected_item() == better, "selected the charm")
	var rows := ItemCompare.compare(better, worn)
	_check(rows[0]["change"] == ItemCompare.Change.BETTER, "it compares as better")
	menu.equip_item(better)
	_check(inventory.equipped[AffixDef.Slot.AMULET] == better, "equipped")
	_check(inventory.backpack.has(worn), "old charm went to the backpack")
	var anchor := menu.get_child(0) as Control
	menu.show_tooltip(worn, anchor)
	_check(menu.tooltip_showing(), "hovering an item shows its tooltip")
	var tip := menu.get("_tooltip") as Control
	_check(tip.size.y < 400.0 and tip.size.y <= tip.get_combined_minimum_size().y + 1.0,
			"the tooltip only reaches as far as its text (%d px tall)" % roundi(tip.size.y))
	menu.hide_tooltip(anchor)
	_check(not menu.tooltip_showing(), "and leaving hides it")
	var rare := ItemData.new()
	rare.slot = AffixDef.Slot.RING
	rare.rarity = 2
	rare.item_name = "Spare Ring"
	inventory.backpack.append(rare)
	_check(menu.salvage_all(-1) == 0, "salvage everything asks to confirm first")
	var everything := menu.salvage_all(-1)
	_check(everything > 0 and inventory.backpack.is_empty(),
			"salvage everything took the rare too (%d stones)" % everything)
	_check(inventory.equipped[AffixDef.Slot.AMULET] == better, "but not what's worn")
	menu.show_tab(CharacterMenu.Tab.CHARACTER)
	_check(menu.tab == CharacterMenu.Tab.CHARACTER, "switched tabs")
	menu.close()
	await _frames(1)
	inventory.backpack.assign(saved_backpack)
	inventory.equipped.assign(saved_equipped)
	inventory.notify_changed()


func _dungeon_set_drop() -> void:
	var map := _world.map
	var sets := _main_var("set_list") as SetList
	var loot := _main.get_node("Loot") as LootSystem
	var chance := sets.boss_drop_chance
	sets.boss_drop_chance = 1.0
	_world.enter(0, map.arrival_point(0))
	await _frames(3)
	loot.clear()
	var bosses := _bosses()
	var slot := _lone_boss(Vector2(0.0, -4.0))
	_swarm.state.health[bosses.index_of(slot)] = 0.0
	await _frames(3)
	sets.boss_drop_chance = chance
	# On the ground, or already collected (a hatched pet picks drops up).
	var found: ItemData = null
	var inventory := _main_var("inventory") as Inventory
	var candidates: Array[ItemData] = []
	for i in loot.ground_count():
		candidates.append(loot.item_at(i))
	candidates.append_array(inventory.backpack)
	candidates.append_array(inventory.equipped)
	for item in candidates:
		if item != null and item.is_set():
			found = item
	_check(found != null, "the boss dropped a set piece")
	if found != null:
		var dungeon_set := (_main_var("world_config") as WorldConfig).dungeons[0].set_index
		_check(found.set_id == dungeon_set, "from this dungeon's set (%s)" % found.item_name)
	_world.return_to_town()
	await _frames(2)


func _talisman_menu() -> void:
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	var inventory := _main_var("inventory") as Inventory
	var stats := _main_var("stats") as PlayerStats
	var loot_config := _main_var("loot_config") as LootConfig
	var saved_backpack := inventory.backpack.duplicate()
	var saved_equipped := inventory.equipped.duplicate()
	inventory.backpack.clear()
	var gear := ItemData.new()
	gear.slot = AffixDef.Slot.HELM
	gear.rarity = 4
	gear.item_name = "Test Helm"
	inventory.equipped[Inventory.Equip.HELM] = gear
	inventory.notify_changed()
	menu.open(CharacterMenu.Tab.INVENTORY)
	await _frames(1)
	# Vigor (max health), the lowest tier.
	var kind := -1
	for k in loot_config.talismans.size():
		if loot_config.talismans[k].stats[0] == PlayerStat.Id.MAX_HEALTH:
			kind = k
	_check(kind >= 0, "a max-health talisman exists")
	var id := TalismanRules.id_of(maxi(kind, 0), 0)
	var stat := PlayerStat.Id.MAX_HEALTH
	var gain := TalismanRules.values_of(loot_config, id)[0]
	var before := stats.value(stat)
	var applied := false
	for n in 30:
		inventory.add_talisman(id)
		menu.select_talisman(id)
		var had := inventory.talisman_count(id)
		var result := menu.apply_talisman(id, gear)
		_check(inventory.talisman_count(id) == had - 1, "the talisman is used up")
		if result == TalismanRules.Result.SUCCESS:
			applied = true
			break
	_check(applied, "a talisman took")
	_check(inventory.equipped[Inventory.Equip.HELM] == gear, "the helm is still worn")
	_check(is_equal_approx(stats.value(stat), minf(before + gain, PlayerStat.CAPS[stat])),
			"its stat counts (%.1f -> %.1f)" % [before, stats.value(stat)])
	_check(gear.talisman_sockets_used == 1, "one socket used of %d" %
			loot_config.talisman_sockets[gear.rarity])
	menu.close()
	inventory.backpack.assign(saved_backpack)
	inventory.equipped.assign(saved_equipped)
	inventory.talismans.clear()
	inventory.notify_changed()
	await _frames(1)


func _menu_controller() -> void:
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	# The inventory opens with focus on its own tab button: pressing it is harmless.
	menu.open(CharacterMenu.Tab.INVENTORY)
	await _frames(3)
	var focused := menu.get_viewport().gui_get_focus_owner() as BaseButton
	_check(focused != null, "a button has focus when the menu opens")
	if focused != null:
		var pressed := [false]
		focused.pressed.connect(func() -> void: pressed[0] = true)
		_joy_button(JOY_BUTTON_A)
		await _frames(2)
		_check(pressed[0], "A presses the focused button")
	if menu.is_open():
		_joy_button(JOY_BUTTON_B)
		await _frames(2)
	_check(not menu.is_open(), "B closes the menu")
	if menu.is_open():
		menu.close()


func _joy_button(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)


func _room_leash() -> void:
	var map := _world.map
	_world.enter(0, map.arrival_point(0))
	await _frames(5)
	var layout := map.layouts[0]
	var sites := _camps.sites
	var camp := -1
	for s in sites.size():
		if layout.room_at(sites.centers[s]) == DungeonLayout.ARENA + 1 \
				and sites.is_spawner[s] == 0:
			camp = s
			break
	_check(camp >= 0, "the arena has a camp")
	if camp < 0:
		return
	# Wake it from the corridor, right outside the arena's door, and wait.
	_teleport(layout.doors[DungeonLayout.ARENA] + Vector2(0.0, 6.0))
	_camps.lure(sites.centers[camp], 4.0)
	await _frames(240)
	var outside := 0
	var members := 0
	for i in _swarm.state.count:
		if _swarm.state.camp_ids[i] == camp:
			members += 1
			# Judged by the 2 m steering cell it stands in (grid corner at -72).
			var p: Vector2 = _swarm.state.positions[i]
			var cell := Vector2(-72.0, -72.0) + (((p + Vector2(72.0, 72.0)) / 2.0).floor()
					+ Vector2(0.5, 0.5)) * 2.0
			if layout.room_at(cell) != DungeonLayout.ARENA + 1:
				outside += 1
	_check(members > 0, "the camp is there (%d)" % members)
	_check(outside == 0, "none of it left its room (%d outside)" % outside)
	_world.return_to_town()
	await _frames(2)


func _visible_gear() -> void:
	var inventory := _main_var("inventory") as Inventory
	var body := _player.get_node("Body") as MeshInstance3D
	var saved := inventory.equipped[Inventory.Equip.HELM]
	inventory.equipped[Inventory.Equip.HELM] = null
	inventory.notify_changed()
	await _frames(1)
	var before := body.mesh
	var helm := ItemData.new()
	helm.slot = AffixDef.Slot.HELM
	helm.rarity = 3
	helm.item_name = "Test Helm"
	inventory.equipped[Inventory.Equip.HELM] = helm
	inventory.notify_changed()
	await _frames(1)
	_check(body.mesh != before, "putting on a helm rebuilds the hero's model")
	var with_helm := body.mesh
	inventory.notify_changed()
	await _frames(1)
	_check(body.mesh == with_helm, "nothing visible changed: no rebuild")
	inventory.equipped[Inventory.Equip.HELM] = saved
	inventory.notify_changed()
	await _frames(1)


func _active_skills() -> void:
	var progress := _main_var("progress") as PlayerProgress
	var actives := _main_var("actives") as ActiveSkills
	_go_to_town()
	await _frames(2)
	progress.active_grades.fill(0)
	_check(not actives.try_cast(0), "an unlearned skill doesn't cast")
	var grade_one := 0.0
	progress.active_grades.fill(1)
	grade_one = actives.damage_for(0)
	progress.active_grades[0] = 3
	_check(actives.damage_for(0) > grade_one, "a higher grade hits harder")
	_check(actives.count_for(0) > actives.list.skills[0].count, "and strikes more")
	progress.active_grades.fill(1)
	for c in progress.classes.classes.size():
		await _class_skills(progress, actives, c)
	progress.player_class = -1
	progress.class_changed.emit(-1)
	await _frames(200)
	_check(actives.active_zones() == 0, "burning ground, whirls and meteors end")
	progress.active_grades.fill(0)
	_swarm.state.clear()


## Every skill of class c, cast from its button.
func _class_skills(progress: PlayerProgress, actives: ActiveSkills, c: int) -> void:
	progress.player_class = c
	progress.class_changed.emit(c)
	await _frames(2)
	_check(actives.slots.size() == 4, "class %d has four skills on the buttons" % c)
	for button in actives.slots.size():
		var k := actives.slots[button]
		# A pack straight ahead, where the skill lands.
		_swarm.state.clear()
		actives.clear()
		actives.cooldowns[k].remaining = 0.0
		_player.vitals.mana = _player.vitals.max_mana
		var def := actives.list.skills[k]
		var aim := _player.aim_direction
		var reach := 5.0 if def.kind == ActiveSkillDef.Kind.FAN else def.reach
		var ahead := _player.ground_position() + Vector2(aim.x, aim.z) * reach
		for n in 12:
			_swarm.spawn_at(ahead + Vector2.from_angle(n * 0.6) * 1.2, 0, -1, true)
		# Only the test's pack (no camp): nearby camps may stream in meanwhile.
		var health_before := _pack_health()
		var mana_before := _player.vitals.mana
		# Pressed like a player would: the cast lands inside the frame's damage window.
		var press := InputEventAction.new()
		press.action = ActiveSkills.ACTIONS[button]
		press.pressed = true
		Input.parse_input_event(press)
		await _frames(2)
		var release := InputEventAction.new()
		release.action = ActiveSkills.ACTIONS[button]
		Input.parse_input_event(release)
		_check(_player.vitals.mana < mana_before, "%s casts and costs mana" % def.display_name)
		if def.kind == ActiveSkillDef.Kind.WAR_CRY:
			_check(_player.vitals.bonus_armor > 0.0, "%s hardens the armor" % def.display_name)
		await _frames(70)
		var health_after := _pack_health()
		if def.kind != ActiveSkillDef.Kind.WAR_CRY:
			_check(health_after < health_before - 1.0, "%s hurt the pack (%.0f -> %.0f)" % [
					def.display_name, health_before, health_after])
		_check(not actives.is_ready(k), "%s is on cooldown" % def.display_name)


func _summon_boss() -> void:
	var inventory := _main_var("inventory") as Inventory
	var config := _main_var("summon_config") as SummonConfig
	var summons := _main_var("summons") as SummonSystem
	var loot := _main.get_node("Loot") as LootSystem
	var bosses := _bosses()
	_go_to_town()
	await _frames(3)
	inventory.summon_shards = 0
	loot.place_shard(_player.ground_position() + Vector2(0.5, 0.0))
	await _frames(5)
	_check(inventory.summon_shards == 1, "walking over a shard picks it up")
	inventory.summon_shards = config.shards_needed
	_check(not _main.summon_boss(), "no summoning in town")
	_check(inventory.summon_shards == config.shards_needed, "and the shards are kept")
	_teleport(_world.map.region_center(_easy_region()))
	await _frames(20)
	_swarm.state.clear()
	bosses.reset()
	await _frames(2)
	_check(_main.summon_boss(), "summoned out in the wilds")
	_check(inventory.summon_shards == 0, "the shards are spent")
	_check(summons.is_active() and bosses.alive_count() == 1, "the boss is here")
	_check(_swarm.state.count > config.escort_count / 2, "with its escort (%d)" %
			_swarm.state.count)
	_check(not _main.summon_boss(), "only one at a time")
	var backpack_before := inventory.backpack.size()
	loot.clear()
	var slot := -1
	for k in bosses.count():
		if summons.is_summoned(k):
			slot = k
	_swarm.state.health[bosses.index_of(slot)] = 0.0
	await _frames(3)
	_check(not summons.is_active(), "the Dread Lord is slain")
	var great := false
	for i in loot.ground_count():
		var item := loot.item_at(i)
		if item != null and item.rarity >= config.min_rarity:
			great = true
	for k in range(backpack_before, inventory.backpack.size()):
		if inventory.backpack[k].rarity >= config.min_rarity:
			great = true
	for item in inventory.equipped:
		if item != null and item.rarity >= config.min_rarity and item.acquired >= inventory.next_acquired - 12:
			great = true
	_check(great, "it dropped epic or better gear")
	_check(loot.ground_geon() > 0 or inventory.stones > 0, "and a pile of Geon")
	_swarm.state.clear()
	bosses.reset()
	summons.reset()
	_go_to_town()
	await _frames(2)


## Health left in enemies without a camp (spawned by a test), dead ones gone.
func _pack_health() -> float:
	var total := 0.0
	for i in _swarm.state.count:
		if _swarm.state.camp_ids[i] < 0 and _swarm.state.boss_ids[i] < 0:
			total += maxf(_swarm.state.health[i], 0.0)
	return total


func _settings_tab() -> void:
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	var settings := _main_var("settings") as GameSettings
	var hud := _main.get_node("HudLayer/Hud") as Control
	menu.open(CharacterMenu.Tab.SETTINGS)
	await _frames(2)
	_check(menu.tab == CharacterMenu.Tab.SETTINGS, "the settings tab opens")
	menu.set_hud_scale(1.3)
	await _frames(2)
	_check(is_equal_approx(hud.scale.x, 1.3), "the HUD is drawn bigger (%.2f)" % hud.scale.x)
	var screen := hud.get_viewport_rect().size
	_check(hud.size.x * hud.scale.x <= screen.x + 1.0, "and still fits the screen")
	menu.set_hud_scale(1.0)
	await _frames(1)
	_check(is_equal_approx(settings.hud_scale, 1.0), "back to 100%")
	var loot := _main.get_node("Loot") as LootSystem
	menu.set_auto_salvage(1)
	await _frames(1)
	_check(settings.auto_salvage == 1 and loot.auto_salvage == 1,
			"the auto-salvage choice reaches the loot filter")
	menu.set_auto_salvage(-1)
	await _frames(1)
	_check(loot.auto_salvage == -1, "and can be turned off again")
	menu.close()
	await _frames(1)


func _potions() -> void:
	_go_to_town()
	await _frames(3)
	var inventory := _main_var("inventory") as Inventory
	var belt := _main_var("potions") as PotionBelt
	_check(belt != null, "the game has a potion belt")
	if belt == null:
		return
	inventory.add_potions(PotionBelt.Kind.HEALTH, 3, belt.config.max_carry)
	var before := inventory.potion_count(PotionBelt.Kind.HEALTH)
	_player.vitals.health = 1.0
	Input.action_press("potion_health")
	await _frames(2)
	Input.action_release("potion_health")
	await _frames(1)
	_check(_player.vitals.health > 1.0, "the potion healed (%.1f)" % _player.vitals.health)
	_check_eq_int(inventory.potion_count(PotionBelt.Kind.HEALTH), before - 1, "one potion used")
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	inventory.stones = 100000
	var mana := inventory.potion_count(PotionBelt.Kind.MANA)
	menu.open(CharacterMenu.Tab.INVENTORY)
	await _frames(2)
	menu.buy_potions(PotionBelt.Kind.MANA)
	await _frames(1)
	_check(inventory.potion_count(PotionBelt.Kind.MANA) > mana, "bought mana potions in town")
	_check(inventory.stones < 100000, "they cost Geon")
	menu.close()
	await _frames(1)
	_refill()


func _check_eq_int(actual: int, expected: int, message: String) -> void:
	_check(actual == expected, "%s (%d, expected %d)" % [message, actual, expected])


func _map_travel() -> void:
	_go_to_town()
	await _frames(3)
	var region := _easy_region()
	var progress := _main_var("progress") as PlayerProgress
	_teleport(_world.map.region_center(region))
	await _frames(3)
	_check(progress.has_visited(region), "walking into a region adds it to the map")
	_go_to_town()
	await _frames(3)
	var menu := _main.get_node("CharacterMenu") as CharacterMenu
	menu.open(CharacterMenu.Tab.MAP)
	await _frames(2)
	_check(menu.tab == CharacterMenu.Tab.MAP, "the map tab opens")
	menu.travel_to(region)
	await _frames(2)
	_check(not menu.is_open(), "travelling closes the menu")
	for n in 300:
		if not _world.is_travelling():
			break
		await _frames(1)
	await _frames(3)
	_check(_world.region == region, "arrived in region %d (in %d)" % [region, _world.region])
	_check(_player.ground_position().distance_to(_world.map.waypoint(region)) < 3.0,
			"at the region's waypoint")
	_go_to_town()
	await _frames(3)


func _class_attacks() -> void:
	var progress := _main_var("progress") as PlayerProgress
	var combat := _main_var("combat") as PlayerCombat
	_go_to_town()
	await _frames(3)
	for c in progress.classes.classes.size():
		var def := progress.classes.classes[c]
		progress.player_class = c
		progress.class_changed.emit(c)
		await _frames(2)
		_check(combat.attack() == def.attack, "%s attacks with %s" % [def.display_name,
				def.attack_name])
		var aim := Vector2(_player.aim_direction.x, _player.aim_direction.z)
		var reach := def.cleave_reach if def.attack == ClassDef.Attack.CLEAVE else 7.0
		_place_pack(_player.ground_position() + aim * reach, 1.2, 20)
		var before := _pack_health()
		Input.action_press("attack_fire")
		await _frames(40)
		Input.action_release("attack_fire")
		await _frames(10)
		_check(_pack_health() < before - 1.0, "%s's attack hurt the pack (%.0f -> %.0f)" % [
				def.display_name, before, _pack_health()])
	progress.player_class = -1
	progress.class_changed.emit(-1)
	_swarm.state.clear()
	await _frames(2)


func _quest_chain() -> void:
	var quests := _main_var("quests") as QuestLog
	var inventory := _main_var("inventory") as Inventory
	quests.reset()
	# Claim the egg quest the way the PET tab would, then the chain begins.
	var egg := 0
	for k in quests.list.quests[egg].target:
		quests.on_camp_cleared(-1)
	_check(quests.reward_waiting(egg), "the egg quest is done")
	quests.claim(egg)
	var q := quests.current()
	var def := quests.list.quests[q]
	_check(def.goal == QuestDef.Goal.CLEAR_CAMPS and def.region >= 0, "next: a region's camps")
	var geon := inventory.stones
	for k in def.target:
		quests.on_camp_cleared(def.region)
	await _frames(2)
	_check(quests.current() > q, "the quest finished and the next began")
	_check(inventory.stones >= geon + def.geon, "its Geon was paid (%d -> %d)" % [geon,
			inventory.stones])
	_check(_hud_text_has_quest(), "the HUD shows the new quest")
	quests.reset()


func _hud_text_has_quest() -> bool:
	var quests := _main_var("quests") as QuestLog
	return quests.current() >= 0 and quests.summary(quests.current()) != ""
