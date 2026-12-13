class_name QuestLog
extends RefCounted
## Progress on every quest in a QuestList: active, done (reward waiting) or
## claimed. Quests run one after another; the first unclaimed one is current.
## Gameplay reports what happens (camps cleared, bosses slain, regions
## entered); sync() checks the goals that are states rather than events (a
## level reached, a region already visited) against `player`.

signal completed(quest: int)
signal changed

enum State { ACTIVE, DONE, CLAIMED }

var list: QuestList
var progress := PackedInt32Array()
var states := PackedInt32Array()
## Read by sync() for level and visited regions (null: those goals wait).
var player: PlayerProgress


func _init(p_list: QuestList, p_player: PlayerProgress = null) -> void:
	list = p_list
	player = p_player
	progress.resize(list.quests.size())
	states.resize(list.quests.size())
	reset()


func reset() -> void:
	progress.fill(0)
	states.fill(State.ACTIVE)
	changed.emit()


## The first quest not yet claimed, or -1 when all are done.
func current() -> int:
	for q in states.size():
		if states[q] != State.CLAIMED:
			return q
	return -1


## A camp was cleared (region: where, -1 in a dungeon).
func on_camp_cleared(region: int = -1) -> void:
	_advance(QuestDef.Goal.CLEAR_CAMPS, region)


func on_elite_cleared() -> void:
	_advance(QuestDef.Goal.SLAY_ELITES, -1)


func on_dungeon_boss(dungeon: int) -> void:
	_advance(QuestDef.Goal.SLAY_DUNGEON_BOSS, dungeon)


func on_region_visited(region: int) -> void:
	_advance(QuestDef.Goal.VISIT_REGION, region)


## Checks the current quest's level or visit goal against the player.
func sync() -> void:
	var q := current()
	if q < 0 or states[q] != State.ACTIVE or player == null:
		return
	var def := list.quests[q]
	match def.goal:
		QuestDef.Goal.REACH_LEVEL:
			if progress[q] != mini(player.level, def.target):
				progress[q] = mini(player.level, def.target)
				_finish_if_done(q)
		QuestDef.Goal.VISIT_REGION:
			if player.has_visited(def.region):
				progress[q] = def.target
				_finish_if_done(q)


## True when quest q is done and its reward not yet taken.
func reward_waiting(q: int) -> bool:
	return q >= 0 and q < states.size() and states[q] == State.DONE


## Takes quest q's reward; the next quest becomes current (and is checked).
func claim(q: int) -> bool:
	if not reward_waiting(q):
		return false
	states[q] = State.CLAIMED
	changed.emit()
	sync()
	return true


## The quest's line for the HUD: "Title  3/5 camps", or what to do now.
func summary(q: int) -> String:
	if q < 0:
		return ""
	var def := list.quests[q]
	if states[q] == State.DONE:
		if def.reward == QuestDef.Reward.EGG_CHOICE:
			return "%s - done! Open PET to claim your reward" % def.title
		return "%s - done!" % def.title
	match def.goal:
		QuestDef.Goal.REACH_LEVEL:
			return "%s   level %d/%d" % [def.title, progress[q], def.target]
		QuestDef.Goal.VISIT_REGION:
			return "%s   %s" % [def.title, def.progress_label]
	return "%s   %d/%d %s" % [def.title, progress[q], def.target, def.progress_label]


func _advance(goal: QuestDef.Goal, key: int) -> void:
	var q := current()
	if q < 0 or states[q] != State.ACTIVE:
		return
	var def := list.quests[q]
	if def.goal != goal:
		return
	match goal:
		QuestDef.Goal.CLEAR_CAMPS:
			if def.region >= 0 and def.region != key:
				return
		QuestDef.Goal.VISIT_REGION:
			if def.region != key:
				return
		QuestDef.Goal.SLAY_DUNGEON_BOSS:
			if def.dungeon != key:
				return
	progress[q] += 1
	_finish_if_done(q)


func _finish_if_done(q: int) -> void:
	var def := list.quests[q]
	if progress[q] >= def.target:
		progress[q] = def.target
		states[q] = State.DONE
		changed.emit()
		completed.emit(q)
	else:
		changed.emit()
