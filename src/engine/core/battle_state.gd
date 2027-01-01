class_name BattleState
extends RefCounted

enum {
	Menu,
	Dialog,
	TurnPreparation,
	InTurn,
	BoardResetting,
	Result,
	## Kristal TRANSITION: the party/enemy slide into their battle positions.
	Transition,
	## Kristal INTRO: the party plays the weapon-draw intro animation before action select.
	Intro,
	## Reverse of TRANSITION/INTRO: reverse intro pose then slide back out to the overworld frame.
	TransitionOut,
}
