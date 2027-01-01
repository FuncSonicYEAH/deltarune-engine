class_name BattlePalette
extends RefCounted
## Deltarune/Kristal battle UI palette (copied from Kristal src/engine/vars.lua).
##
## Centralizes the colors used by the DR battle HUD, action boxes, TP bar, enemy HP/MERCY
## bars and attack guidelines so the upcoming DR battle UI components share one source.

# Action strip / box / health
const ACTION_STRIP : Color = Color(51.0 / 255.0, 32.0 / 255.0, 51.0 / 255.0, 1.0)
const ACTION_FILL : Color = Color(0.0, 0.0, 0.0, 1.0)
const ACTION_HEALTH_BG : Color = Color(128.0 / 255.0, 0.0, 0.0, 1.0)
const ACTION_HEALTH : Color = Color(0.0, 1.0, 0.0, 1.0)
const ACTION_HEALTH_TEXT : Color = Color(1.0, 1.0, 1.0, 1.0)
const ACTION_HEALTH_TEXT_LOW : Color = Color(1.0, 1.0, 0.0, 1.0)
const ACTION_HEALTH_TEXT_DOWN : Color = Color(1.0, 0.0, 0.0, 1.0)

# Enemy MERCY bar / attack guidelines
const BATTLE_MERCY_BG : Color = Color(255.0 / 255.0, 80.0 / 255.0, 32.0 / 255.0, 1.0)
const BATTLE_MERCY_TEXT : Color = Color(128.0 / 255.0, 0.0, 0.0, 1.0)
const BATTLE_ATTACK_LINES : Color = Color(0.0, 0.0, 0.5, 1.0)

# Tension / TP bar
const TENSION_BACK : Color = Color(128.0 / 255.0, 0.0, 0.0, 1.0)
const TENSION_DECREASE : Color = Color(1.0, 0.0, 0.0, 1.0)
const TENSION_FILL : Color = Color(255.0 / 255.0, 160.0 / 255.0, 64.0 / 255.0, 1.0)
const TENSION_MAX : Color = Color(255.0 / 255.0, 208.0 / 255.0, 32.0 / 255.0, 1.0)
const TENSION_MAXTEXT : Color = Color(1.0, 1.0, 0.0, 1.0)
const TENSION_DESC : Color = Color(255.0 / 255.0, 160.0 / 255.0, 64.0 / 255.0, 1.0)

const TENSION_BACK_REDUCED : Color = Color(0.0, 0.0, 128.0 / 255.0, 1.0)
const TENSION_DECREASE_REDUCED : Color = Color(0.0, 0.0, 1.0, 1.0)
const TENSION_FILL_REDUCED : Color = Color(0.0, 63.0 / 255.0, 191.0 / 255.0, 1.0)
const TENSION_MAX_REDUCED : Color = Color(0.0, 95.0 / 255.0, 159.0 / 255.0, 1.0)
const TENSION_MAXTEXT_REDUCED : Color = Color(1.0, 1.0, 0.0, 1.0)
const TENSION_DESC_REDUCED : Color = Color(255.0 / 255.0, 160.0 / 255.0, 64.0 / 255.0, 1.0)

# Base colors used by battle menus (Kristal COLORS)
const WHITE : Color = Color(1.0, 1.0, 1.0, 1.0)
const BLACK : Color = Color(0.0, 0.0, 0.0, 1.0)
const YELLOW : Color = Color(1.0, 1.0, 0.0, 1.0)
const RED : Color = Color(1.0, 0.0, 0.0, 1.0)
const GREEN : Color = Color(0.0, 1.0, 0.0, 1.0)
const AQUA : Color = Color(0.0, 1.0, 1.0, 1.0)
const BLUE : Color = Color(0.0, 0.0, 1.0, 1.0)
const GRAY : Color = Color(0.5, 0.5, 0.5, 1.0)
const DARK_GRAY : Color = Color(0.25, 0.25, 0.25, 1.0)
const LIGHT_GRAY : Color = Color(0.75, 0.75, 0.75, 1.0)

## Kristal palette key -> Color lookup for code/data driven components.
const BY_KEY : Dictionary = {
	"action_strip": ACTION_STRIP,
	"action_fill": ACTION_FILL,
	"action_health_bg": ACTION_HEALTH_BG,
	"action_health": ACTION_HEALTH,
	"action_health_text": ACTION_HEALTH_TEXT,
	"action_health_text_low": ACTION_HEALTH_TEXT_LOW,
	"action_health_text_down": ACTION_HEALTH_TEXT_DOWN,
	"battle_mercy_bg": BATTLE_MERCY_BG,
	"battle_mercy_text": BATTLE_MERCY_TEXT,
	"battle_attack_lines": BATTLE_ATTACK_LINES,
	"tension_back": TENSION_BACK,
	"tension_decrease": TENSION_DECREASE,
	"tension_fill": TENSION_FILL,
	"tension_max": TENSION_MAX,
	"tension_maxtext": TENSION_MAXTEXT,
	"tension_desc": TENSION_DESC,
	"tension_back_reduced": TENSION_BACK_REDUCED,
	"tension_decrease_reduced": TENSION_DECREASE_REDUCED,
	"tension_fill_reduced": TENSION_FILL_REDUCED,
	"tension_max_reduced": TENSION_MAX_REDUCED,
	"tension_maxtext_reduced": TENSION_MAXTEXT_REDUCED,
	"tension_desc_reduced": TENSION_DESC_REDUCED,
	"white": WHITE,
	"black": BLACK,
	"yellow": YELLOW,
	"red": RED,
	"green": GREEN,
	"aqua": AQUA,
	"blue": BLUE,
	"gray": GRAY,
	"dkgray": DARK_GRAY,
	"ltgray": LIGHT_GRAY,
}


## Lookup by Kristal palette key; returns Color.WHITE for an unknown key.
static func get_color(key : String) -> Color:
	if BY_KEY.has(key):
		return BY_KEY[key] as Color
	return WHITE


## Tension colors depend on battle reduced-tension mode.
static func tension_back(reduced : bool) -> Color:
	return TENSION_BACK_REDUCED if reduced else TENSION_BACK

static func tension_fill(reduced : bool) -> Color:
	return TENSION_FILL_REDUCED if reduced else TENSION_FILL

static func tension_max_color(reduced : bool) -> Color:
	return TENSION_MAX_REDUCED if reduced else TENSION_MAX

static func tension_decrease(reduced : bool) -> Color:
	return TENSION_DECREASE_REDUCED if reduced else TENSION_DECREASE

static func tension_max_text(reduced : bool) -> Color:
	return TENSION_MAXTEXT_REDUCED if reduced else TENSION_MAXTEXT

static func tension_desc(reduced : bool) -> Color:
	return TENSION_DESC_REDUCED if reduced else TENSION_DESC
