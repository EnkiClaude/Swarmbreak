extends TestSuite
## Classes, bosses' second moves and the quest chain.

const WORLD := "res://data/world/world.tres"


func _progress() -> PlayerProgress:
	var progress := PlayerProgress.new(load("res://data/rpg/progression.tres") as ProgressionConfig,
			load("res://data/rpg/skills.tres") as SkillTree,
			load("res://data/rpg/attributes.tres") as AttributeTable)
	progress.set_actives(load("res://data/rpg/actives.tres") as ActiveSkillList)
	progress.set_classes(load("res://data/rpg/classes.tres") as ClassList)
	return progress


func _stats(progress: PlayerProgress) -> PlayerStats:
	return PlayerStats.new(progress, load("res://data/rpg/skills.tres") as SkillTree,
			Inventory.new(4), load("res://data/rpg/progression.tres") as ProgressionConfig)


func _vitals() -> PlayerVitals:
	return PlayerVitals.new(load("res://data/player.tres") as PlayerConfig, _stats(_progress()))


func _swarm() -> SwarmManager:
	var swarm := SwarmManager.new()
	swarm.config = load("res://data/swarm.tres") as SwarmConfig
	swarm.setup(72.0, null, null, 128, 8)
	return swarm


func _class_index(progress: PlayerProgress, tag: String) -> int:
	for c in progress.classes.classes.size():
		if progress.classes.classes[c].tag == tag:
			return c
	return -1


func test_every_class_has_four_skills_and_its_own_attack() -> void:
	var progress := _progress()
	var attacks := {}
	for c in progress.classes.classes.size():
		var def := progress.classes.classes[c]
		var count := 0
		for skill in progress.actives.skills:
			if skill.class_tag == def.tag:
				count += 1
		check_eq(count, 4, "%s has four active skills" % def.display_name)
		attacks[def.attack] = true
	check_eq(attacks.size(), 3, "three different basic attacks")
	check_eq(progress.current_class().tag, "mage", "a new character plays a mage until choosing")
	check(not progress.has_chosen_class(), "and has not chosen")


func test_choosing_a_class_is_for_good_and_refunds_other_skills() -> void:
	var progress := _progress()
	progress.level = 40
	progress.skill_points = 3
	check(progress.raise_grade(0), "a mage skill can be learned before choosing")
	var knight := _class_index(progress, "knight")
	var knight_skill := -1
	for k in progress.actives.skills.size():
		if progress.actives.skills[k].class_tag == "knight":
			knight_skill = k
			break
	check(not progress.can_raise_grade(knight_skill), "knight skills wait for the class")
	var changed := [-2]
	progress.class_changed.connect(func(c: int) -> void: changed[0] = c)
	check(progress.choose_class(knight), "chose the knight")
	check_eq(changed[0], knight, "class_changed fired")
	check_eq(progress.active_grade(0), 0, "the mage skill was given back")
	check_eq(progress.skill_points, 3, "with its point")
	check(not progress.can_raise_grade(0), "mage skills are closed now")
	check(progress.raise_grade(knight_skill), "knight skills open")
	check(not progress.choose_class(0), "the class can't be changed")
	check_eq(progress.current_class().tag, "knight", "still a knight")


func test_classes_change_stats_and_save() -> void:
	var progress := _progress()
	var stats := _stats(progress)
	var mage_armor := stats.value(PlayerStat.Id.ARMOR)
	progress.choose_class(_class_index(progress, "knight"))
	stats.recompute()
	check(stats.value(PlayerStat.Id.ARMOR) > mage_armor, "a knight is better armored")
	var data: Dictionary = JSON.parse_string(JSON.stringify(SaveCodec.encode(progress,
			Inventory.new(4), 1)))
	var loaded := _progress()
	SaveCodec.decode(data, loaded, Inventory.new(4), null, 99, 10)
	check_eq(loaded.player_class, progress.player_class, "the class survives a save")
	data["progress"].erase("player_class")
	var old := _progress()
	SaveCodec.decode(data, old, Inventory.new(4), null, 99, 10)
	check_eq(old.player_class, -1, "older saves still get to choose")
	loaded.reset()
	check_eq(loaded.player_class, -1, "new game forgets the class")


## A boss slot in a fresh swarm, awake, with its second move due now.
func _boss(swarm: SwarmManager, bosses: BossSystem, move: int, at: Vector2) -> int:
	var i := swarm.spawn_at(at, 2, -1, true)
	var slot := bosses.add(i, 1000.0, move, 0)
	bosses._move_cooldown[slot] = 0.0
	return slot


func test_a_boss_summons_adds_that_belong_to_no_camp() -> void:
	var swarm := _swarm()
	var config := load("res://data/zones/boss.tres") as BossConfig
	var bosses := BossSystem.new(config, swarm, null)
	var slot := _boss(swarm, bosses, BossConfig.Move.SUMMON, Vector2.ZERO)
	var used := [0]
	bosses.move_started.connect(func(_s: int, move: int, _c: Vector2) -> void: used[0] = move)
	bosses.tick(0.1, Vector2(10, 0), _vitals())
	check_eq(used[0], BossConfig.Move.SUMMON, "the move was announced")
	check_eq(swarm.enemy_count(), 1 + config.summon_count, "adds appeared")
	for i in range(1, swarm.enemy_count()):
		check_eq(swarm.state.camp_ids[i], -1, "an add belongs to no camp")
		check_eq(swarm.state.awake[i], 1, "and is awake")
	check(not bosses.is_moving(slot), "summoning is instant")
	swarm.free()


func test_a_boss_charges_into_the_player() -> void:
	var swarm := _swarm()
	var config := load("res://data/zones/boss.tres") as BossConfig
	var bosses := BossSystem.new(config, swarm, null)
	var slot := _boss(swarm, bosses, BossConfig.Move.CHARGE, Vector2.ZERO)
	var vitals := _vitals()
	var player := Vector2(9, 0)
	bosses.tick(0.05, player, vitals)
	check(bosses.is_moving(slot), "braces for the charge")
	var start := swarm.state.positions[bosses.index_of(slot)]
	for n in 40:
		bosses.tick(0.05, player, vitals)
	var end := swarm.state.positions[bosses.index_of(slot)]
	check(end.x > start.x + 5.0, "rushed toward the player (%.1f -> %.1f)" % [start.x, end.x])
	check(vitals.health < vitals.max_health, "and ran into them")
	swarm.free()


func test_eruptions_hit_a_player_who_stays_put_and_miss_one_who_moves() -> void:
	var config := load("res://data/zones/boss.tres") as BossConfig
	for moves in [false, true]:
		var swarm := _swarm()
		var bosses := BossSystem.new(config, swarm, null)
		_boss(swarm, bosses, BossConfig.Move.ERUPTION, Vector2.ZERO)
		var vitals := _vitals()
		var player := Vector2(10, 0)
		bosses.tick(0.05, player, vitals)
		if moves:
			player = Vector2(10, 0) + Vector2(0, config.eruption_spread * 2.0 + config.eruption_radius * 2.0)
		for n in ceili(config.eruption_windup / 0.05) + 2:
			bosses.tick(0.05, player, vitals, 2.0)
		if moves:
			check_near(vitals.health, vitals.max_health, 0.001, "stepping out avoids the eruption")
		else:
			check(vitals.health < vitals.max_health, "standing still takes the eruption")
		swarm.free()


func test_a_shot_nova_fills_the_air_with_shots() -> void:
	var swarm := _swarm()
	var config := load("res://data/zones/boss.tres") as BossConfig
	var bosses := BossSystem.new(config, swarm, null)
	var shots := EnemyShots.new()
	shots.setup(load("res://data/abilities/enemy_shots.tres") as EnemyShotConfig,
			swarm.config.enemy_types, null)
	bosses.shots = shots
	_boss(swarm, bosses, BossConfig.Move.SHOT_NOVA, Vector2.ZERO)
	for n in ceili(config.nova_windup / 0.05) + 3:
		bosses.tick(0.05, Vector2(12, 0), _vitals())
	check_eq(shots.active_count(), config.nova_shots, "a ring of shots")
	shots.free()
	swarm.free()


func test_every_dungeon_boss_has_a_second_move() -> void:
	var config := load(WORLD) as WorldConfig
	var map := WorldMap.new(config)
	var moves := {}
	for d in config.dungeons.size():
		var sites := map.dungeon_sites[d]
		for s in sites.size():
			if sites.has_boss[s] != 0:
				check(sites.boss_move[s] != BossConfig.Move.NONE, "dungeon %d's boss has a move" % d)
				moves[sites.boss_move[s]] = true
	check_eq(moves.size(), 4, "all four moves are used")


func test_the_quest_chain_points_at_real_places_in_level_order() -> void:
	var world := load(WORLD) as WorldConfig
	var list := load("res://data/rpg/quests.tres") as QuestList
	check(list.quests.size() >= 30, "a long chain (%d quests)" % list.quests.size())
	check_eq(list.quests[0].reward, QuestDef.Reward.EGG_CHOICE, "the egg quest comes first")
	var dungeons := {}
	var last_level := 0
	for def in list.quests:
		match def.goal:
			QuestDef.Goal.CLEAR_CAMPS:
				if def.region >= 0:
					check(def.region < world.regions.size() and not world.regions[def.region].is_town,
							"%s: a real region" % def.title)
					var level := world.regions[def.region].level
					check(level >= last_level - 6, "%s doesn't jump back in level" % def.title)
					last_level = maxi(last_level, level)
			QuestDef.Goal.SLAY_DUNGEON_BOSS:
				check(def.dungeon >= 0 and def.dungeon < world.dungeons.size(),
						"%s: a real dungeon" % def.title)
				dungeons[def.dungeon] = true
			QuestDef.Goal.REACH_LEVEL:
				check(def.target >= last_level - 6, "%s doesn't jump back" % def.title)
				last_level = maxi(last_level, def.target)
		check(def.title != "" and def.description != "", "every quest is written")
	check_eq(dungeons.size(), world.dungeons.size(), "every dungeon has a quest")


## A one-off list for driving the log.
func _list(defs: Array[QuestDef]) -> QuestList:
	var list := QuestList.new()
	list.quests = defs
	return list


func _quest(goal: QuestDef.Goal, target: int, region: int = -1, dungeon: int = -1) -> QuestDef:
	var def := QuestDef.new()
	def.goal = goal
	def.target = target
	def.region = region
	def.dungeon = dungeon
	def.reward = QuestDef.Reward.GIFTS
	return def


func test_quests_count_only_what_they_ask_for() -> void:
	var progress := _progress()
	var quests := QuestLog.new(_list([
		_quest(QuestDef.Goal.CLEAR_CAMPS, 2, 6),
		_quest(QuestDef.Goal.SLAY_DUNGEON_BOSS, 1, -1, 3),
		_quest(QuestDef.Goal.SLAY_ELITES, 1),
		_quest(QuestDef.Goal.REACH_LEVEL, 10),
		_quest(QuestDef.Goal.VISIT_REGION, 1, 7),
	]), progress)
	var done := []
	# Disconnected at the end: the lambda holds quests, which would otherwise
	# keep itself (and its resources) alive.
	var on_done := func(q: int) -> void:
		done.append(q)
		quests.claim(q)
	quests.completed.connect(on_done)
	quests.on_camp_cleared(5)
	quests.on_camp_cleared(-1)
	check_eq(quests.progress[0], 0, "camps elsewhere don't count")
	quests.on_camp_cleared(6)
	quests.on_camp_cleared(6)
	check_eq(done, [0], "two camps in the region finish it")
	quests.on_dungeon_boss(2)
	check_eq(quests.current(), 1, "another dungeon's boss doesn't count")
	quests.on_dungeon_boss(3)
	quests.on_elite_cleared()
	check_eq(quests.current(), 3, "boss and elites done")
	progress.visit(7)
	progress.level = 9
	quests.sync()
	check_eq(quests.current(), 3, "level 9 isn't 10")
	check(quests.summary(3).contains("9/10"), "the HUD shows the level (%s)" % quests.summary(3))
	progress.level = 10
	quests.sync()
	check_eq(done, [0, 1, 2, 3, 4], "reaching the level finishes it, and the region was visited")
	check_eq(quests.current(), -1, "the chain is done")
	quests.completed.disconnect(on_done)


func test_longer_chains_load_older_quest_saves() -> void:
	var list := load("res://data/rpg/quests.tres") as QuestList
	var quests := QuestLog.new(list)
	SaveCodec.decode_quests({"progress": [5], "states": [QuestLog.State.CLAIMED]}, quests)
	check_eq(quests.current(), 1, "the egg quest stays claimed and the chain carries on")
	check_eq(quests.progress[1], 0, "the next quest starts fresh")
