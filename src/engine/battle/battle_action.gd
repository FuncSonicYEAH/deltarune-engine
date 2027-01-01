class_name BattleAction
extends RefCounted
## One queued DR battle action selected for a party member during the action-select phase.

## Action type: "fight", "act", "magic", "item", "spare" or "defend".
var action_type : String = ""

## 0-based party index of the acting member.
var character_index : int = 0

## Target enemy slot (Battle.EnemySlotCount slots) or -1.
var target_enemy_slot : int = -1

## Target party member index or -1.
var target_party_index : int = -1

## ACT display name (for action_type == "act").
var act_name : String = ""

## Stable ACT id (for action_type == "act"; e.g. "smile", "tell_story"), independent of the
## localized display name stored in [member act_name].
var act_id : String = ""
## True when this ACT entry is a party member's X-Action (S-Action / R-Action / N-Action).
var is_x_action : bool = false
## Battle.xactions index for is_x_action (0 = default enemy-provided X-Action, >=1 registered).
var xact_id : int = -1

## Spell id (for action_type == "magic").
var spell_id : String = ""

## Inventory slot index and item id (for action_type == "item").
var item_index : int = -1
var item_id : String = ""

## TP cost already paid when the action was committed (magic); 0 otherwise.
var tp_cost : float = 0.0

## True when tp_cost was deducted at selection (so cancelling can refund it).
var tp_spent : bool = false

## True when defend TP was actually added at commit (refunded if the action is undone).
var tp_granted : bool = false

## True when an ITEM action already removed its item from the inventory at commit
## (refunded with its recorded slot index when undone or when the target cannot be affected).
var item_consumed : bool = false

## Attack timing points (FIGHT) and computed damage.
var points : int = 0
var damage : int = 0

## Extra TP gain from the action (e.g. defend).
var tp_gain : float = 0.0

## Resolution marker for tests/debug.
var finished : bool = false


func is_attack() -> bool:
	return action_type == "fight"


func describe() -> String:
	match action_type:
		"fight":
			return "Fight -> slot %d" % target_enemy_slot
		"act":
			if is_x_action:
				return "X-Action %s -> slot %d" % [act_name, target_enemy_slot]
			return "Act %s -> slot %d" % [act_id if not act_id.is_empty() else act_name, target_enemy_slot]
		"magic":
			return "Magic %s -> %s" % [spell_id, str(target_enemy_slot if target_party_index < 0 else target_party_index)]
		"item":
			return "Item %s -> party %d" % [item_id, target_party_index]
		"spare":
			return "Spare -> slot %d" % target_enemy_slot
		"defend":
			return "Defend"
	return action_type
