class_name DamageCalculator
## Static utility class for resolving damage interactions.
##
## Centralises all damage rules so weapon/enemy scripts don't embed game-balance
## logic. Call [method calculate] with the attacker, weapon, and target to get a
## DamageResult describing what happens.

## Who or what is dealing damage.
enum AttackerType {
	PLAYER,
	TITAN,
	MARLEYAN,
	ENVIRONMENT,
}

## What weapon is being used.
enum WeaponType {
	BLADE,
	RIFLE,
	TITAN_PUNCH,  ## Player in Attack Titan form.
	TITAN_GRAB,   ## Enemy Titan attack on player.
	BULLET,       ## Marleyan ranged attack on player.
	STEAM,        ## Environmental / Titan steam.
	ARTILLERY,    ## Marleyan artillery.
	FALL,         ## Fall damage (handled separately via HealthSystem).
	NONE,
}

## What is being hit.
enum TargetType {
	PLAYER,
	PURE_TITAN_NAPE,
	PURE_TITAN_BODY,
	ABNORMAL_TITAN_NAPE,
	ABNORMAL_TITAN_BODY,
	MARLEYAN,
	BOSS,
}

## Outcome of a damage calculation.
enum HitResult {
	INSTANT_KILL,    ## Target dies immediately.
	HEAVY_DAMAGE,    ## Significant HP removal (e.g. rifle vs Titan body = stagger).
	STANDARD_DAMAGE, ## Normal HP damage.
	STAGGER_ONLY,    ## No HP damage, but target staggers.
	NO_EFFECT,       ## Attack does nothing.
}


## Full result of a damage calculation.
class DamageResult:
	var hit_result: HitResult = HitResult.NO_EFFECT
	var damage: int = 0
	var should_stagger: bool = false
	var description: String = ""

	func _init(
		p_result: HitResult = HitResult.NO_EFFECT,
		p_damage: int = 0,
		p_stagger: bool = false,
		p_desc: String = ""
	) -> void:
		hit_result = p_result
		damage = p_damage
		should_stagger = p_stagger
		description = p_desc


## Calculate the outcome of an attack.
## Returns a [DamageResult] with the hit result, damage amount, and stagger flag.
static func calculate(
	_attacker: AttackerType,
	weapon: WeaponType,
	target: TargetType,
) -> DamageResult:

	# --- Player blade attacks ---
	if weapon == WeaponType.BLADE:
		match target:
			TargetType.PURE_TITAN_NAPE:
				return DamageResult.new(
					HitResult.INSTANT_KILL, 999, false,
					"Blade severs Pure Titan nape — instant kill."
				)
			TargetType.ABNORMAL_TITAN_NAPE:
				# Abnormals need 2 nape hits (half health per strike).
				return DamageResult.new(
					HitResult.HEAVY_DAMAGE, 50, true,
					"Blade cuts Abnormal nape — half health. Needs 2 hits."
				)
			TargetType.PURE_TITAN_BODY, TargetType.ABNORMAL_TITAN_BODY:
				return DamageResult.new(
					HitResult.STAGGER_ONLY, 0, true,
					"Blade strikes Titan body — stagger only, no kill."
				)
			TargetType.MARLEYAN:
				return DamageResult.new(
					HitResult.INSTANT_KILL, 999, false,
					"Blade kills Marleyan soldier."
				)
			TargetType.BOSS:
				return DamageResult.new(
					HitResult.STANDARD_DAMAGE, 10, true,
					"Blade damages boss."
				)
			_:
				return DamageResult.new(HitResult.NO_EFFECT)

	# --- Player rifle attacks ---
	if weapon == WeaponType.RIFLE:
		match target:
			TargetType.MARLEYAN:
				return DamageResult.new(
					HitResult.INSTANT_KILL, 999, false,
					"Rifle round kills Marleyan soldier."
				)
			TargetType.PURE_TITAN_NAPE, TargetType.ABNORMAL_TITAN_NAPE:
				# Significant damage but NOT a nape-kill.
				return DamageResult.new(
					HitResult.HEAVY_DAMAGE, 30, true,
					"Rifle round damages Titan nape — significant but not lethal."
				)
			TargetType.PURE_TITAN_BODY, TargetType.ABNORMAL_TITAN_BODY:
				return DamageResult.new(
					HitResult.STAGGER_ONLY, 0, true,
					"Rifle round staggers Titan body — no kill."
				)
			TargetType.BOSS:
				return DamageResult.new(
					HitResult.STANDARD_DAMAGE, 15, true,
					"Rifle round damages boss."
				)
			_:
				return DamageResult.new(HitResult.NO_EFFECT)

	# --- Attack Titan form punch ---
	if weapon == WeaponType.TITAN_PUNCH:
		match target:
			TargetType.BOSS:
				return DamageResult.new(
					HitResult.HEAVY_DAMAGE, 40, true,
					"Titan punch deals heavy damage to boss."
				)
			_:
				# Kills everything except boss.
				return DamageResult.new(
					HitResult.INSTANT_KILL, 999, false,
					"Titan punch obliterates target."
				)

	# --- Enemy Titan grab (on player) ---
	if weapon == WeaponType.TITAN_GRAB:
		if target == TargetType.PLAYER:
			return DamageResult.new(
				HitResult.STANDARD_DAMAGE, 1, true,
				"Titan grab — 1 HP + knockback."
			)

	# --- Marleyan bullet (on player) ---
	if weapon == WeaponType.BULLET:
		if target == TargetType.PLAYER:
			return DamageResult.new(
				HitResult.STANDARD_DAMAGE, 1, false,
				"Marleyan bullet — 1 HP."
			)

	# --- Steam (on player) ---
	if weapon == WeaponType.STEAM:
		if target == TargetType.PLAYER:
			return DamageResult.new(
				HitResult.STANDARD_DAMAGE, 1, false,
				"Steam exposure — 1 HP per second."
			)

	# --- Artillery (on player) ---
	if weapon == WeaponType.ARTILLERY:
		if target == TargetType.PLAYER:
			return DamageResult.new(
				HitResult.INSTANT_KILL, 99, false,
				"Artillery — instant death."
			)

	return DamageResult.new(HitResult.NO_EFFECT, 0, false, "No interaction defined.")
