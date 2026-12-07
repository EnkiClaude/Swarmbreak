class_name MapPage
extends RefCounted
## The MAP tab: the open world as a grid of regions, each with its name,
## level and the dungeon gates in it. Regions the player has visited are
## buttons that fast-travel there (WorldDirector.travel_to_region());
## unexplored ones only show their level. Where the player is now is ringed.

const CELL_SIZE := Vector2(212.0, 92.0)
const UNEXPLORED_COLOR := Color(1, 1, 1, 0.35)

var _menu: CharacterMenu
var _world: WorldDirector
var _progress: PlayerProgress


func _init(menu: CharacterMenu, world: WorldDirector, progress: PlayerProgress) -> void:
	_menu = menu
	_world = world
	_progress = progress


## Builds into parent and returns the control that should take focus.
func build(parent: Container) -> Control:
	var config := _world.map.config
	var where := "in %s" % _world.location_name()
	parent.add_child(MenuWidgets.title("WORLD MAP"))
	parent.add_child(MenuWidgets.label("You are %s. Pick a region you've visited to travel " % where
			+ "there; walk into new ones to add them.", MenuWidgets.SMALL_FONT - 2,
			MenuWidgets.DIM_COLOR))
	var grid := GridContainer.new()
	grid.columns = config.grid_size
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	var gates := _gates_by_region()
	var focus: Control = null
	for r in config.regions.size():
		var b := _region_button(r, gates[r])
		grid.add_child(b)
		if focus == null and not b.disabled:
			focus = b
		if r == _current_region() and not b.disabled:
			focus = b
	return focus


## The open-world region the player is in, or -1 in a dungeon.
func _current_region() -> int:
	return _world.region if _world.space == WorldMap.OVERWORLD else -1


func _region_button(r: int, gates: String) -> Button:
	var def := _world.map.config.regions[r]
	var known := def.is_town or _progress.has_visited(r)
	var level := "Safe haven" if def.is_town else "Lv %d" % def.level
	var text := "%s\n%s%s" % [def.display_name.to_upper() if known else "Unexplored", level,
			gates]
	var b := MenuWidgets.button(text, MenuWidgets.SMALL_FONT - 4)
	b.custom_minimum_size = CELL_SIZE
	b.clip_text = true
	b.disabled = not known
	var color := _level_color(def.level, def.is_town) if known else UNEXPLORED_COLOR
	MenuWidgets.style_item(b, color, r == _current_region())
	if def.theme != null:
		var style := b.get_theme_stylebox("normal") as StyleBoxFlat
		if style != null:
			style.bg_color = def.theme.floor_color.darkened(0.35) if known \
					else MenuWidgets.CARD_COLOR
	b.pressed.connect(_menu.travel_to.bind(r))
	return b


## Gate lines per region: "\nGate: Name Lv N" for each dungeon entrance.
func _gates_by_region() -> PackedStringArray:
	var config := _world.map.config
	var lines := PackedStringArray()
	lines.resize(config.regions.size())
	for d in config.dungeons.size():
		var def := config.dungeons[d]
		if def.region >= 0 and def.region < lines.size():
			lines[def.region] += "\nGate: %s  Lv %d" % [def.display_name, def.level]
	return lines


## Green for low levels through gold to red for the highest.
static func _level_color(level: int, is_town: bool) -> Color:
	if is_town:
		return Color(0.75, 0.9, 1.0)
	var t := clampf((level - 1) / 79.0, 0.0, 1.0)
	if t < 0.5:
		return Color(0.55, 1.0, 0.5).lerp(Color(1.0, 0.85, 0.35), t * 2.0)
	return Color(1.0, 0.85, 0.35).lerp(Color(1.0, 0.4, 0.32), (t - 0.5) * 2.0)
