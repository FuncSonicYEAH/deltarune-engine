class_name DrBattleUiTheme
extends RefCounted
## Layout/font constants for the Deltarune battle UI, ported from Kristal's battleui.lua,
## actionbox.lua, actionboxdisplay.lua, tensionbar.lua and battle.lua (chapter 2+ modern layout:
## oldUIPositions=false, oldTensionBar=false, mercyBar=true, enemyBarPercentages=true).
##
## Coordinates are screen-space pixels in the 640x480 base canvas.

# ---------------------------------------------------------------------------------------
# Screen / overall BattleUI shell
# ---------------------------------------------------------------------------------------
const SCREEN_WIDTH : int = 640
const SCREEN_HEIGHT : int = 480

## Kristal DR arena defaults (Battle:setArena / Wave:setArenaOffset defaults): centered
## horizontally and at `(SCREEN_HEIGHT - 155) / 2 + 10` (the middle of the playfield above the
## 155 px battle UI), with the default 142x142 arena shape.
const ARENA_CENTER_X : float = 320.0
const ARENA_CENTER_Y : float = (480.0 - 155.0) / 2.0 + 10.0
const ARENA_WIDTH : float = 142.0
const ARENA_HEIGHT : float = 142.0


static func default_arena_rect() -> Rect2:
	return Rect2(ARENA_CENTER_X - ARENA_WIDTH * 0.5, ARENA_CENTER_Y - ARENA_HEIGHT * 0.5,
		ARENA_WIDTH, ARENA_HEIGHT)

## BattleUI slides up from y=480 to y=325 (= 480 - 155) when shown.
const UI_SHOWN_Y : float = 325.0
const UI_HIDDEN_Y : float = 480.0
const UI_HEIGHT : float = 155.0
const TRANSITION_IN_FRAMES : int = 12
const TRANSITION_OUT_FRAMES : int = 6

## Kristal chapter 2+ layout flags (chapter 1 uses old positions / old TP bar).
const OLD_UI_POSITIONS : bool = false
const OLD_TENSION_BAR : bool = false
const MERCY_BAR : bool = true
const ENEMY_BAR_PERCENTAGES : bool = true
const NEW_CHOICERS : bool = false

# ---------------------------------------------------------------------------------------
# Action strip and action arena
# ---------------------------------------------------------------------------------------
const ACTION_STRIP_LINE_RECT : Rect2 = Rect2(0.0, 0.0, 640.0, 2.0)
const ACTION_STRIP_FILL_RECT : Rect2 = Rect2(0.0, 2.0, 640.0, 35.0)
const ACTION_ARENA_LINE_RECT : Rect2 = Rect2(0.0, 37.0, 640.0, 3.0)
const ACTION_ARENA_FILL_RECT : Rect2 = Rect2(0.0, 40.0, 640.0, 115.0)

## Enemy speech texts (short_act_text_1..3 in battleui.lua).
const SHORT_ACT_TEXT_POSITIONS : Array[Vector2] = [
	Vector2(30.0, 376.0),
	Vector2(30.0, 406.0),
	Vector2(30.0, 436.0),
]

# ---------------------------------------------------------------------------------------
# Encounter textbox / choice box (battle text)
# ---------------------------------------------------------------------------------------
## Textbox(30, 53 + 325, 640 - 30, 480 - 53, "main_mono", nil, true).
const ENCOUNTER_TEXT_POSITION : Vector2 = Vector2(30.0, 378.0)
const ENCOUNTER_TEXT_WIDTH : float = 610.0
const ENCOUNTER_TEXT_HEIGHT : float = 427.0
const ENCOUNTER_TEXT_DEBUG_RECT : Rect2 = Rect2(0.0, 366.0, 641.0, 124.0)
const ENCOUNTER_TEXT_LINE_OFFSET : float = 0.0
## Kristal Textbox(battle_box=true): face_x/face_y = -4/2, face scale 2, and text shifts right
## by 116 px (text width shrinks from 610 to 494) while a portrait is visible.
const ENCOUNTER_FACE_ANCHOR : Vector2 = Vector2(-4.0, 2.0)
const ENCOUNTER_FACE_SCALE : Vector2 = Vector2(2.0, 2.0)
const ENCOUNTER_FACE_TEXT_SHIFT : float = 116.0
const ENCOUNTER_TEXT_FACE_WIDTH : float = ENCOUNTER_TEXT_WIDTH - ENCOUNTER_FACE_TEXT_SHIFT
## Battle Choicebox(56, 49 + 325, 529, 103, true).
const CHOICE_BOX_POSITION : Vector2 = Vector2(56.0, 374.0)
const CHOICE_BOX_SIZE : Vector2 = Vector2(529.0, 103.0)

# ---------------------------------------------------------------------------------------
# Fonts (Kristal assets/fonts/*.json defaultSize)
# ---------------------------------------------------------------------------------------
const FONT_MAIN_SIZE : int = 32
const FONT_MAIN_MONO_SIZE : int = 32
const FONT_MAIN_MONO_LINE_HEIGHT : float = 28.0
const FONT_SMALL_SIZE : int = 16
const FONT_SMALLNUMBERS_SIZE : int = 10
const FONT_SMALLNUMBERS_ADVANCE : float = 8.0

# ---------------------------------------------------------------------------------------
# Party action boxes (ActionBox / ActionBoxDisplay)
# ---------------------------------------------------------------------------------------
const MAX_PARTY_SIZE : int = 3
const ACTION_BOX_WIDTH : float = 213.0
const ACTION_BOX_HEIGHT : float = 37.0
const ACTION_BOX_TOP : float = 0.0
const ACTION_BOX_SINGLE_OFFSET : float = 213.0
const ACTION_BOX_DOUBLE_OFFSET : float = 108.0
const ACTION_BOX_DOUBLE_GAP : float = 1.0
const ACTION_BOX_SELECTED_SLIDE_Y : float = -32.0

## Internal ActionBox layout (modern oldUIPositions=false).
const ACTION_BOX_LINE_Y : float = 1.0
const ACTION_BOX_FILL_RECT : Rect2 = Rect2(2.0, 2.0, 209.0, 35.0)
const ACTION_BOX_SELECTION_BG : Rect2 = Rect2(2.0, 2.0, 209.0, 35.0)
const ACTION_HEAD_POSITION : Vector2 = Vector2(13.0, 11.0)
const ACTION_NAME_POSITION : Vector2 = Vector2(51.0, 14.0)
const ACTION_HP_LABEL_POSITION : Vector2 = Vector2(109.0, 22.0)
const ACTION_HP_BAR_POSITION : Vector2 = Vector2(128.0, 22.0)
const ACTION_HP_BAR_SIZE : Vector2 = Vector2(76.0, 9.0)
const ACTION_HP_TEXT_Y : float = 9.0
const ACTION_HP_TEXT_VALUE_X : float = 152.0
const ACTION_HP_TEXT_SLASH_X : float = 161.0
const ACTION_HP_TEXT_MAX_RIGHT_X : float = 205.0
const ACTION_NAME_SPACING : float = 5.0

## Action buttons (ActionButton / buttons/*.lua).
const ACTION_BUTTON_IDS : Array[String] = ["fight", "act", "magic", "item", "spare", "defend"]
const ACTION_BUTTON_SIZE : Vector2 = Vector2(31.0, 32.0)
const ACTION_BUTTON_ORIGIN : Vector2 = Vector2(0.5, 13.0 / 32.0)
const ACTION_BUTTON_Y : float = 21.0
const ACTION_BUTTON_SPACING : float = 35.0
const ACTION_BUTTON_SPECIAL_PULSE_BASE : float = 0.4
const ACTION_BUTTON_SPECIAL_PULSE_AMOUNT : float = 0.4

## Returns the action box x offset for a 0-based party member index.
static func action_box_x(index : int, party_count : int) -> float:
	var count : int = clampi(party_count, 1, MAX_PARTY_SIZE)
	var offset : float = 0.0
	var gap : float = 0.0
	match count:
		1:
			offset = ACTION_BOX_SINGLE_OFFSET
		2:
			offset = ACTION_BOX_DOUBLE_OFFSET
			gap = ACTION_BOX_DOUBLE_GAP
		_:
			offset = 0.0
			gap = 0.0
	return offset + float(index) * (ACTION_BOX_WIDTH + gap)


## Untruncated x position of the button row (actionbox.lua start_x before per-button floor).
static func action_button_row_start_x(button_count : int) -> float:
	var count : int = maxi(button_count, 1)
	var start_x : float = ACTION_BOX_WIDTH * 0.5 - float(count - 1) * ACTION_BUTTON_SPACING * 0.5 - 1.0
	if count <= 5 and OLD_UI_POSITIONS:
		start_x -= 5.5
	return start_x


## Returns the local x of action button [param button_index] (0-based); matches Kristal's
## floor(start_x + (i - 1) * 35) + 0.5 placement.
static func action_button_x(button_index : int, button_count : int) -> float:
	var start_x : float = action_button_row_start_x(button_count)
	return floorf(start_x + float(button_index) * ACTION_BUTTON_SPACING) + 0.5


## Returns the x position of the first action button for [param button_count] buttons.
static func action_button_start_x(button_count : int) -> float:
	return action_button_x(0, button_count)


## Texture state suffix for ActionButton: "hover" (_h), "special/active" (_a), "disabled" (_d).
static func action_button_state_suffix(state : String) -> String:
	match state:
		"hover", "hovered":
			return "_h"
		"special", "active":
			return "_a"
		"disabled":
			return "_d"
		_:
			return ""


## Relative path under assets/dr/sprites/ui/battle/ for an action button state.
static func action_button_texture_name(button_id : String, state : String = "normal") -> String:
	var id : String = button_id if ACTION_BUTTON_IDS.has(button_id) else "exclamation"
	return "btn/" + id + action_button_state_suffix(state) + ".png"


# ---------------------------------------------------------------------------------------
# TensionBar
# ---------------------------------------------------------------------------------------
const TENSION_INIT_X : float = -25.0
const TENSION_Y : float = 40.0
const TENSION_SHOWN_X : float = 38.0
const TENSION_SLIDE_FRAMES : int = 12
const TENSION_BAR_SIZE : Vector2 = Vector2(25.0, 196.0)
const TENSION_MAX_INTERNAL : float = 100.0
const TENSION_DISPLAY_MAX : float = 250.0
const TENSION_TP_TEXT_POSITION : Vector2 = Vector2(-30.0, 30.0)
const TENSION_VALUE_POSITION : Vector2 = Vector2(-30.0, 70.0)
const TENSION_PERCENT_POSITION : Vector2 = Vector2(-25.0, 95.0)
const TENSION_MAX_TEXT_POSITIONS : Array[Vector2] = [
	Vector2(-28.0, 70.0),
	Vector2(-24.0, 90.0),
	Vector2(-20.0, 110.0),
]
const TENSION_MAX_TEXT : String = "MAX"

# ---------------------------------------------------------------------------------------
# Menu layouts (BattleUI:drawState)
# ---------------------------------------------------------------------------------------
# MENUSELECT (two columns)
const MENU_COLUMN_X : Array[float] = [0.0, 230.0]
const MENU_ROW_Y : float = 50.0
const MENU_ROW_STEP : float = 30.0
const MENU_CURSOR_X : float = 5.0
const MENU_CURSOR_STEP_X : float = 225.0
const MENU_CURSOR_Y : float = 30.0
const MENU_TEXT_OFFSET_X : float = 30.0
const MENU_DESC_X : float = 500.0
const MENU_DESC_Y : float = 50.0
const MENU_TP_PREVIEW_POSITION : Vector2 = Vector2(500.0, 115.0)
const MENU_ARROW_X : float = 470.0

# ENEMYSELECT
const ENEMY_CURSOR_X : float = 55.0
const ENEMY_CURSOR_Y : float = 30.0
const ENEMY_NAME_X : float = 80.0
const ENEMY_XACT_X : float = 142.0
const ENEMY_ROW_Y : float = 50.0
const ENEMY_ROW_STEP : float = 30.0
const ENEMY_COMMENT_OFFSET_X : float = 60.0
const ENEMY_HP_TITLE_POSITION : Vector2 = Vector2(424.0, 39.0)
const ENEMY_MERCY_TITLE_POSITION : Vector2 = Vector2(524.0, 39.0)
const ENEMY_TITLE_SCALE : Vector2 = Vector2(1.0, 0.5)
const ENEMY_HP_BAR_POSITION_NO_MERCY : Vector2 = Vector2(510.0, 55.0)
const ENEMY_HP_BAR_POSITION_WITH_MERCY : Vector2 = Vector2(420.0, 55.0)
const ENEMY_MERCY_BAR_POSITION : Vector2 = Vector2(520.0, 55.0)
const ENEMY_BAR_SIZE : Vector2 = Vector2(81.0, 16.0)
const ENEMY_ARROW_X : float = 20.0

# PARTYSELECT
const PARTY_CURSOR_X : float = 55.0
const PARTY_CURSOR_Y : float = 30.0
const PARTY_NAME_X : float = 80.0
const PARTY_ROW_Y : float = 50.0
const PARTY_ROW_STEP : float = 30.0
const PARTY_HP_BAR_X : float = 400.0
const PARTY_HP_BAR_Y : float = 55.0
const PARTY_HP_BAR_SIZE : Vector2 = Vector2(101.0, 16.0)

## Shared floating page arrow positions for the bottom/top arrow.
const PAGE_ARROW_UP_Y : float = 70.0
const PAGE_ARROW_DOWN_Y : float = 120.0
const PAGE_ARROW_BOB_AMPLITUDE : float = 2.0
const PAGE_ARROW_BOB_SPEED : float = 6.0

# ---------------------------------------------------------------------------------------
# Attack phase guidelines / attack boxes
# ---------------------------------------------------------------------------------------
## Chapter 2+ attack reference lines.
const ATTACK_LINES_MODERN : Array[Rect2] = [
	Rect2(79.0, 78.0, 224.0, 2.0),
	Rect2(79.0, 116.0, 224.0, 2.0),
]
const ATTACK_BOX_BOLT_SPEED : float = 8.0
const ATTACK_BOX_ORIGIN : Vector2 = Vector2(0.0, 40.0)
const ATTACK_BOX_ROW_STEP : float = 38.0
const ATTACK_BOX_BOLT_SIZE : Vector2 = Vector2(6.0, 38.0)
const ATTACK_BOX_TARGET_X : float = 82.0
const ATTACK_BOX_REFERENCE_LEFT : float = 80.0
const ATTACK_BOX_REFERENCE_Y : float = 1.0
const ATTACK_BOX_REFERENCE_WIDTH : float = 15.0 * ATTACK_BOX_BOLT_SPEED + 3.0
const ATTACK_BOX_REFERENCE_HEIGHT : float = 36.0
const ATTACK_BOX_TARGET_Y : float = 1.0
const ATTACK_BOX_TARGET_HEIGHT : float = 36.0
const ATTACK_BOX_BODY_SIZE : Vector2 = Vector2(28.0, 44.0)
const ATTACK_BOX_HEAD_OFFSET : Vector2 = Vector2(21.0, 19.0)
const ATTACK_BOX_PRESS_POSITION : Vector2 = Vector2(42.0, 0.0)

const BACKGROUND_TILE_SIZE : Vector2 = Vector2(50.0, 50.0)
