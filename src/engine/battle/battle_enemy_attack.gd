class_name BattleEnemyAttack
extends Node

var battle : Battle = null
var enemy : BattleEnemy = null
var active : bool = true

func setup(p_battle : Battle, p_enemy : BattleEnemy) -> void:
	battle = p_battle
	enemy = p_enemy

func stop() -> void:
	active = false
