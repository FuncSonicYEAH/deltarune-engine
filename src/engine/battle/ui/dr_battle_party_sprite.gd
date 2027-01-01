class_name DrBattlePartySprite
extends Node2D
## Animated DR battle sprite for one party member, using the imported Kristal party battle PNG
## sequences (party/<base>/<world>/battle/*.png). Handles idle, action-ready, action, defend,
## hurt, defeat/down and victory animations as well as the reference party layout positions.

const ANIM_PREFIXES : Dictionary = {
	"idle": ["idle"],
	"defend": ["defend"],
	"defeat": ["defeat"],
	"hurt": ["hurt"],
	"attack": ["attack"],
	"attack_ready": ["attackready", "attack_ready"],
	"act": ["act"],
	"act_ready": ["actready", "act_ready"],
	"spell": ["spell"],
	"spell_ready": ["spellready", "spell_ready"],
	"item": ["item"],
	"item_ready": ["itemready", "item_ready"],
	"victory": ["victory"],
	"rude_buster": ["rudebuster", "rude_buster"],
	"intro": ["intro"],
	"transition": ["transition"],
}

## Per-actor animation table overrides for the battle entry states (Kristal actor data).
## `dir` is relative to party/<base>/<world>/; `prefix` is the frame file prefix. The light-world
## candidate can override the prefix (Kris uses sword_jump_down in dark and pencil_jump_down in light).
const ACTOR_ANIM_SOURCES : Dictionary = {
	"kris": {
		"intro": {"dir": "battle/", "prefix": "attack"},
		"transition": {"dir": "", "prefix": "sword_jump_down", "light_prefix": "pencil_jump_down"},
	},
	"susie": {
		"intro": {"dir": "battle/", "prefix": "attack"},
		"transition": {"dir": "walk/", "prefix": "right_1"},
	},
	"ralsei": {
		"transition": {"dir": "walk/", "prefix": "right_1"},
	},
	"noelle": {
		"transition": {"dir": "battle/", "prefix": "intro"},
	},
	"frisk": {
		"intro": {"dir": "battle/", "prefix": "attack"},
		"transition": {"dir": "walk/", "prefix": "right_1"},
	},
}

const ANIM_FPS : Dictionary = {
	"idle": 6.0,
	"defend": 15.0,
	"defeat": 15.0,
	"hurt": 15.0,
	"attack": 15.0,
	"attack_ready": 5.0,
	"act": 15.0,
	"act_ready": 5.0,
	"spell": 15.0,
	"spell_ready": 5.0,
	"item": 12.0,
	"item_ready": 5.0,
	"victory": 10.0,
	"rude_buster": 15.0,
	"intro": 15.0,
	"transition": 15.0,
}

const LOOPING_ANIMS : Array[String] = [
	"idle", "attack_ready", "act_ready", "spell_ready", "item_ready",
]

## Kristal actor display sizes / battle offsets for the party layout formula. The base "ralsei"
## entry is the default non-chapter-1 actor (Kristal initChapter2: 21x40); chapter 1 overrides it
## by actor id with 23x43.
const ACTOR_LAYOUT : Dictionary = {
	"kris": {"width": 19.0, "height": 37.0, "offset": Vector2(2.0, 1.0)},
	"susie": {"width": 25.0, "height": 43.0, "offset": Vector2(3.0, 1.0)},
	"ralsei": {"width": 21.0, "height": 40.0, "offset": Vector2(2.0, 6.0)},
	"ralsei_dark_ch1": {"width": 23.0, "height": 43.0, "offset": Vector2(2.0, 6.0)},
	"noelle": {"width": 23.0, "height": 46.0, "offset": Vector2(0.0, 0.0)},
	"frisk": {"width": 20.0, "height": 30.0, "offset": Vector2(0.0, 0.0)},
}

## Kristal actor `offsets["battle/<state>"]` in source pixels. ActorSprite applies these before
## the battler's 2x transform, so each animation's larger canvas is anchored to the same battler
## origin instead of being centered by its own PNG dimensions.
const BATTLE_ANIM_OFFSETS : Dictionary = {
	"kris": {
		"idle": Vector2(-5.0, -1.0),
		"attack": Vector2(-8.0, -6.0),
		"attack_ready": Vector2(-8.0, -6.0),
		"act": Vector2(-6.0, -6.0),
		"act_ready": Vector2(-6.0, -6.0),
		"item": Vector2(-6.0, -6.0),
		"item_ready": Vector2(-6.0, -6.0),
		"defend": Vector2(-5.0, -3.0),
		"defeat": Vector2(-8.0, -5.0),
		"hurt": Vector2(-5.0, -6.0),
		"victory": Vector2(-3.0, 0.0),
		"intro": Vector2(-8.0, -9.0),
		"transition": Vector2(-19.0, -5.0),
	},
	"susie": {
		"idle": Vector2(-22.0, -1.0),
		"attack": Vector2(-26.0, -25.0),
		"attack_ready": Vector2(-26.0, -25.0),
		"act": Vector2(-24.0, -25.0),
		"act_ready": Vector2(-24.0, -25.0),
		"spell": Vector2(-22.0, -30.0),
		"spell_ready": Vector2(-22.0, -15.0),
		"item": Vector2(-22.0, -1.0),
		"item_ready": Vector2(-22.0, -1.0),
		"defend": Vector2(-20.0, -23.0),
		"defeat": Vector2(-22.0, -1.0),
		"hurt": Vector2(-22.0, -1.0),
		"victory": Vector2(-28.0, -7.0),
		"rude_buster": Vector2(-44.0, -33.0),
		"intro": Vector2(-26.0, -25.0),
		"transition": Vector2.ZERO,
	},
	# Default non-chapter-1 Ralsei (Kristal initChapter2 offsets).
	"ralsei": {
		"idle": Vector2(-2.0, -6.0),
		"attack": Vector2(-10.0, -6.0),
		"attack_ready": Vector2(-10.0, -6.0),
		"act": Vector2(-2.0, -6.0),
		"act_ready": Vector2(-2.0, -6.0),
		"spell": Vector2(-11.0, -6.0),
		"spell_ready": Vector2(-11.0, -6.0),
		"item": Vector2(-7.0, -14.0),
		"item_ready": Vector2(-7.0, -14.0),
		"defend": Vector2(-2.0, -6.0),
		"defeat": Vector2(-2.0, -6.0),
		"hurt": Vector2(-13.0, -2.0),
		"victory": Vector2(0.0, -6.0),
		"intro": Vector2(-2.0, -6.0),
		"transition": Vector2.ZERO,
	},
	"noelle": {
		"idle": Vector2(-3.0, 0.0),
		"attack": Vector2(-6.0, 0.0),
		"attack_ready": Vector2(0.0, 0.0),
		"act": Vector2(-1.0, 0.0),
		"act_ready": Vector2(-1.0, 0.0),
		"spell": Vector2(-2.0, 0.0),
		"spell_ready": Vector2(0.0, 0.0),
		"item": Vector2(-2.0, 0.0),
		"item_ready": Vector2(0.0, 0.0),
		"defend": Vector2(-7.0, 0.0),
		"defeat": Vector2(0.0, 0.0),
		"hurt": Vector2(-7.0, 0.0),
		"victory": Vector2(0.0, 0.0),
		"intro": Vector2(-11.0, -7.0),
		"transition": Vector2(-11.0, -7.0),
	},
}

## Explicit chapter 1 Ralsei (ralsei_dark_ch1, Kristal initChapter1 offsets).
const RALSEI_CH1_BATTLE_OFFSETS : Dictionary = {
	"idle": Vector2(-7.0, -2.0),
	"attack": Vector2(-11.0, -3.0),
	"attack_ready": Vector2(-11.0, -3.0),
	"act": Vector2(-3.0, -2.0),
	"act_ready": Vector2(-3.0, -2.0),
	"spell": Vector2(-12.0, -2.0),
	"spell_ready": Vector2(-12.0, -2.0),
	"item": Vector2(-8.0, -10.0),
	"item_ready": Vector2(-8.0, -10.0),
	"defend": Vector2(-3.0, -2.0),
	"defeat": Vector2(-3.0, -2.0),
	"hurt": Vector2(-13.0, -2.0),
	"victory": Vector2(-3.0, -2.0),
	"intro": Vector2(-3.0, -2.0),
	"transition": Vector2.ZERO,
}

## Mod actor `frisk` shifts every battle sprite by (-9, -12) after its base table.
const FRISK_DARK_BATTLE_OFFSETS : Dictionary = {
	"idle": Vector2(-9.0, -12.0),
	"attack": Vector2(-7.0, -12.0),
	"attack_ready": Vector2(-9.0, -12.0),
	"act": Vector2(-9.0, -12.0),
	"act_ready": Vector2(-9.0, -12.0),
	"item": Vector2(-9.0, -12.0),
	"item_ready": Vector2(-9.0, -12.0),
	"defend": Vector2(-9.0, -12.0),
	"defeat": Vector2(-9.0, -12.0),
	"hurt": Vector2(-9.0, -12.0),
	"victory": Vector2(-9.0, -12.0),
	"intro": Vector2(-9.0, -12.0),
	"transition": Vector2(-2.5, 1.0),
}

const FLASH_DURATION_TICKS : float = 9.5
const ReferenceHz : float = 30.0

static var _frame_cache : Dictionary = {}
static var _additive_material : CanvasItemMaterial = null

var battle : Battle = null
var member : BattlePartyMember = null
var member_index : int = 0
var party_count : int = 1

var anim_name : String = ""
var anim_frames : Array[Texture2D] = []
var frame_index : int = 0
var frame_time : float = 0.0
var anim_finished : bool = false
var current_texture : Texture2D = null

## FlashFade-style additive flash used by Heal Prayer / targeted skills.
var flash_timer : float = 0.0
var flash_elapsed : float = 0.0

## Disable automatic processing (tests call step() directly).
var auto_update : bool = true


## Kristal actor layout for a battle member; actor-id entries (e.g. ralsei_dark_ch1) override the
## base character entry so chapter variants keep their own actor dimensions.
static func _layout_for_member(p_member : BattlePartyMember) -> Dictionary:
	if p_member != null and ACTOR_LAYOUT.has(String(p_member.actor_id)):
		return ACTOR_LAYOUT[String(p_member.actor_id)] as Dictionary
	var base_id : String = p_member.base_id if p_member != null else "kris"
	return ACTOR_LAYOUT.get(base_id, ACTOR_LAYOUT["kris"]) as Dictionary


## Kristal Encounter:getPartyPosition plus PartyBattler battle drawing conventions.
## Kristal actor source width/height used by battler-relative UI positions.
static func actor_source_size_for(p_member : BattlePartyMember) -> Vector2:
	var layout : Dictionary = _layout_for_member(p_member)
	return Vector2(float(layout.get("width", 19.0)), float(layout.get("height", 37.0)))


## Kristal ActorSprite:getOffset() for a battle animation, in source pixels.
static func battle_anim_offset_for(p_member : BattlePartyMember, anim_key : String) -> Vector2:
	var base_id : String = p_member.base_id if p_member != null else "kris"
	var table : Dictionary = {}
	if base_id == "frisk":
		# Light-world Frisk's battle offsets are all {0,0}; dark Frisk uses the mod's -9/-12 shift.
		if p_member.light_world:
			return Vector2.ZERO
		table = FRISK_DARK_BATTLE_OFFSETS
	elif base_id == "ralsei" and p_member.actor_id == "ralsei_dark_ch1":
		table = RALSEI_CH1_BATTLE_OFFSETS
	else:
		table = BATTLE_ANIM_OFFSETS.get(base_id, {}) as Dictionary
	var offset_value : Variant = table.get(anim_key)
	if offset_value is Vector2:
		return offset_value as Vector2
	return Vector2.ZERO


static func battle_position_for(p_member : BattlePartyMember, index : int, count : int) -> Vector2:
	var base_x : float = 80.0
	var base_y : float = 140.0
	var c : int = clampi(count, 1, 3)
	if c == 1:
		base_y = 140.0
	elif c == 2:
		base_y = 100.0 + 80.0 * float(index)
	else:
		base_y = 50.0 + 80.0 * float(index)
	var layout : Dictionary = _layout_for_member(p_member)
	var width : float = float(layout.get("width", 19.0))
	var height : float = float(layout.get("height", 37.0))
	var offset : Vector2 = layout.get("offset", Vector2.ZERO) as Vector2
	return Vector2(base_x + (width / 2.0 + offset.x) * 2.0,
		base_y + (height + offset.y) * 2.0)


static func _world_candidates(actor_id : String, light_world : bool) -> Array[String]:
	var parts : Array[String] = DrBattleAssets.party_folder(actor_id)
	var result : Array[String] = []
	if light_world:
		result.append("light")
	result.append(parts[1])
	for world : String in ["dark", "light", "dark_ch1"]:
		if not result.has(world):
			result.append(world)
	return result


static func actor_base_id(actor_id : String) -> String:
	if actor_id.is_empty():
		return ""
	return String(DrBattleAssets.party_folder(actor_id)[0])


static func _load_numbered_frames(directory : String, base_name : String) -> Array[Texture2D]:
	var frames : Array[Texture2D] = []
	var exact_path : String = directory + base_name + ".png"
	if ResourceLoader.exists(exact_path):
		var exact : Texture2D = load(exact_path) as Texture2D
		if exact != null:
			frames.append(exact)
		return frames

	for i : int in range(1, 65):
		var path : String = directory + base_name + "_" + str(i) + ".png"
		if not ResourceLoader.exists(path):
			path = directory + "%s_%02d.png" % [base_name, i]
		if not ResourceLoader.exists(path):
			break
		var texture : Texture2D = load(path) as Texture2D
		if texture == null:
			break
		frames.append(texture)
	return frames


## Loads (and caches) the frame textures for [param actor_id] / [param anim_key].
static func load_animation_frames(actor_id : String, light_world : bool, anim_key : String) -> Array[Texture2D]:
	var cache_key : String = "%s|%s|%s" % [actor_id, "light" if light_world else "dark", anim_key]
	if _frame_cache.has(cache_key):
		return _frame_cache[cache_key] as Array[Texture2D]

	var prefixes : Array = ANIM_PREFIXES.get(anim_key, [anim_key]) as Array
	var parts : Array[String] = DrBattleAssets.party_folder(actor_id)
	var base : String = parts[0]
	var override_table : Dictionary = ACTOR_ANIM_SOURCES.get(base, {}) as Dictionary
	var override_entry : Dictionary = override_table.get(anim_key, {}) as Dictionary
	var frames : Array[Texture2D] = []
	for world : String in _world_candidates(actor_id, light_world):
		var directory : String = DrBattleAssets.PARTY_ROOT + base + "/" + world + "/"
		var world_prefixes : Array = prefixes
		if not override_entry.is_empty():
			directory += String(override_entry.get("dir", ""))
			var prefix_key : String = "light_prefix" if world == "light" and override_entry.has("light_prefix") else "prefix"
			world_prefixes = [String(override_entry.get(prefix_key, ""))]
		else:
			directory += "battle/"
		for prefix_value : Variant in world_prefixes:
			var prefix : String = String(prefix_value)
			frames = _load_numbered_frames(directory, prefix)
			if not frames.is_empty():
				break
		if not frames.is_empty():
			break
	_frame_cache[cache_key] = frames
	return frames


static func animation_fps(anim_key : String, actor_id : String = "") -> float:
	if anim_key == "transition" and actor_base_id(actor_id) == "kris":
		return 5.0
	return float(ANIM_FPS.get(anim_key, 15.0))


static func animation_loops(anim_key : String, actor_id : String = "") -> bool:
	var base : String = actor_base_id(actor_id)
	if anim_key == "intro":
		return base == "susie"
	if anim_key == "transition":
		return base == "kris"
	return LOOPING_ANIMS.has(anim_key)


static func clear_cache() -> void:
	_frame_cache.clear()


func setup(p_battle : Battle, p_member : BattlePartyMember, p_index : int, p_count : int) -> void:
	battle = p_battle
	member = p_member
	member_index = p_index
	party_count = p_count
	z_index = 220
	scale = Vector2(2.0, 2.0)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	position = battle_position_for(member, member_index, party_count)
	play_animation("idle", true)


func _ready() -> void:
	if current_texture == null and anim_name.is_empty():
		play_animation("idle", true)


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		step(delta)


## Plays one of the named battle animations. Missing animations fall back to idle.
func play_animation(anim_key : String, force : bool = false) -> void:
	if not force and anim_key == anim_name and not anim_frames.is_empty():
		return
	if member == null:
		return
	var frames : Array[Texture2D] = load_animation_frames(member.actor_id, member.light_world, anim_key)
	if frames.is_empty() and anim_key != "idle":
		frames = load_animation_frames(member.actor_id, member.light_world, "idle")
		anim_key = "idle"
	anim_name = anim_key
	anim_frames = frames
	frame_index = 0
	frame_time = 0.0
	anim_finished = false
	current_texture = frames[0] if not frames.is_empty() else null
	queue_redraw()


## Advances state-driven animation selection and frame timing.
func flash(ticks : float = FLASH_DURATION_TICKS) -> void:
	if _additive_material == null:
		_additive_material = CanvasItemMaterial.new()
		_additive_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flash_timer = maxf(flash_timer, ticks)
	flash_elapsed = 0.0
	material = _additive_material
	queue_redraw()


func _step_flash(delta : float) -> void:
	if flash_timer <= 0.0:
		return
	var dt : float = delta * ReferenceHz
	flash_timer = maxf(0.0, flash_timer - dt)
	flash_elapsed += dt
	if flash_timer <= 0.0:
		material = null
	queue_redraw()


func step(delta : float) -> void:
	if battle != null and battle.state == BattleState.TransitionOut:
		# Battle exit keeps the member's current texture unchanged while it slides out.
		return
	_step_flash(delta)
	if member == null:
		return
	if member.hurt_timer > 0.0:
		member.hurt_timer = maxf(0.0, member.hurt_timer - delta * 60.0)
		if member.hurt_timer <= 0.0:
			member.hurt_flash = 0.0
	var desired : String = _desired_animation()
	if desired != anim_name:
		play_animation(desired)
	_advance_frames(delta)
	queue_redraw()


func _advance_frames(delta : float) -> void:
	if anim_frames.size() <= 1 or anim_finished:
		return
	var actor_id : String = member.actor_id if member != null else ""
	var fps : float = animation_fps(anim_name, actor_id)
	if fps <= 0.0:
		return
	var duration : float = 1.0 / fps
	frame_time += delta
	var guard : int = 0
	while frame_time >= duration and guard < 64:
		guard += 1
		frame_time -= duration
		if frame_index + 1 < anim_frames.size():
			frame_index += 1
		elif animation_loops(anim_name, actor_id):
			frame_index = 0
		else:
			frame_index = anim_frames.size() - 1
			anim_finished = true
			break
	current_texture = anim_frames[clampi(frame_index, 0, anim_frames.size() - 1)]


func _desired_animation() -> String:
	if battle != null and battle.state == BattleState.TransitionOut:
		return anim_name if not anim_name.is_empty() else "idle"
	if member == null:
		return "idle"
	if member.down or member.hp <= 0:
		return "defeat"
	if battle != null and battle.state == BattleState.Result:
		return "victory"
	if member.hurt_timer > 0.0:
		return "hurt"

	if battle == null:
		return "idle"
	if battle.state == BattleState.Transition:
		return "transition"
	if battle.state == BattleState.Intro:
		return "intro"
	var flow : DrBattleFlow = battle.dr_flow
	if flow != null and flow.enabled and battle.state == BattleState.Menu and flow.owns_menu():
		match flow.mode:
			DrBattleFlow.Mode.ACTION_SELECT, DrBattleFlow.Mode.ENEMY_SELECT, \
					DrBattleFlow.Mode.PARTY_SELECT, DrBattleFlow.Mode.MENU_SELECT:
				# Kristal commitSingleAction(): the ready pose is entered only once this member's
				# action is fully selected/committed; hovering buttons or browsing submenus while
				# still selecting stays idle. Committed members hold their pose until resolution.
				if member != null and not member.selected_action.is_empty():
					return ready_animation_for(member.selected_action)
				return "idle"
			DrBattleFlow.Mode.ATTACKING:
				if flow.attack_layer != null:
					var box : DrBattleAttackBox = flow.attack_layer.box_for_member(member_index)
					if box != null:
						if box.attacked:
							return "attack" if box.points > 0 else "idle"
						return "attack_ready"
				if member.selected_action == "defend":
					return "defend"
				return "idle"
			DrBattleFlow.Mode.BUSY:
				if flow.presentation_member_index == member_index and not flow.presentation_action_type.is_empty():
					return action_animation_for(flow.presentation_action_type, flow.presentation_spell_id)
				if member.defending or member.selected_action == "defend":
					return "defend"
				return "idle"
			_:
				return "idle"
	if (member.defending or member.selected_action == "defend") \
			and battle.state != BattleState.Menu and battle.state != BattleState.Result:
		return "defend"
	return "idle"


static func ready_animation_for(action_id : String) -> String:
	match action_id:
		"fight":
			return "attack_ready"
		"act":
			return "act_ready"
		"magic":
			return "spell_ready"
		"item":
			return "item_ready"
		"spare":
			return "act_ready"
		"defend":
			return "defend"
		_:
			return "idle"


func action_animation_for(action_type : String, spell_id : String = "") -> String:
	match action_type:
		"fight":
			return "attack"
		"act":
			return "act"
		"magic":
			if spell_id == "rude_buster" and member != null and member.base_id == "susie":
				return "rude_buster"
			return "spell"
		"item":
			return "item"
		"spare":
			if member != null and member.base_id == "ralsei":
				return "spell"
			return "act"
		"defend":
			return "defend"
		_:
			return "idle"


func _modulate_color() -> Color:
	if flash_timer > 0.0:
		return Color(1.0, 1.0, 1.0, clampf(sin(flash_elapsed / 3.0), 0.0, 1.0))
	if battle != null and battle.darkener != null and is_instance_valid(battle.darkener):
		var dark_factor : float = clampf(battle.darkener.dark_amount / 15.0, 0.0, 1.0)
		if dark_factor > 0.0:
			return Color.WHITE.lerp(Color(0.65, 0.65, 0.72, 1.0), dark_factor)
	return Color.WHITE


## Texture rectangle in Node2D local source pixels (the node is scaled 2x, position = battler
## origin). Kristal draws the frame at actor offset - actor origin, not PNG centre/bottom, so
## different-sized battle canvases line up with the battler's fixed actor size.
func get_frame_draw_rect() -> Rect2:
	if current_texture == null:
		return Rect2()
	var size : Vector2 = current_texture.get_size()
	var actor_size : Vector2 = actor_source_size_for(member)
	var offset : Vector2 = battle_anim_offset_for(member, anim_name)
	return Rect2(Vector2(offset.x - actor_size.x * 0.5, offset.y - actor_size.y), size)


func _draw() -> void:
	if current_texture == null:
		return
	draw_texture_rect(current_texture, get_frame_draw_rect(), false, _modulate_color())
