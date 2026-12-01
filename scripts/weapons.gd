extends RefCounted
## Item database: weapons (fire automatically, all at once) and passive upgrades.

const WEAPONS := {
	"rivet": {"name": "Rivet Cannon", "desc": "Forward rivet guns. More barrels and punch per level.", "cost": 60, "max": 5},
	"scatter": {"name": "Scatter Boiler", "desc": "A wide spray of red-hot shrapnel at short range.", "cost": 90, "max": 4},
	"tesla": {"name": "Tesla Arc", "desc": "Lightning leaps to the nearest foe, then chains onward.", "cost": 130, "max": 4},
	"seeker": {"name": "Seeker Rockets", "desc": "Clockwork rockets that hunt their own targets.", "cost": 120, "max": 4},
	"vents": {"name": "Side Vents", "desc": "Scalding steam jets fired out of both flanks.", "cost": 70, "max": 3},
	"lance": {"name": "Aether Lance", "desc": "A piercing bolt that punches through everything.", "cost": 140, "max": 4},
}

const PASSIVES := {
	"plating": {"name": "Riveted Plating", "desc": "+25 max hull, and repairs 25 hull.", "cost": 70, "max": 6},
	"capacitor": {"name": "Shield Capacitor", "desc": "+20 max shield.", "cost": 70, "max": 6},
	"coil": {"name": "Regen Coil", "desc": "Shield recharges 40% faster.", "cost": 60, "max": 4},
	"turbine": {"name": "Overpressure Turbine", "desc": "+10% flight speed.", "cost": 50, "max": 4},
	"governor": {"name": "Flywheel Governor", "desc": "+12% fire rate on all weapons.", "cost": 110, "max": 5},
	"powder": {"name": "Refined Powder", "desc": "+15% damage on all weapons.", "cost": 110, "max": 5},
	"magnet": {"name": "Lodestone Array", "desc": "Pulls cogs in from much further away.", "cost": 40, "max": 3},
	"ledger": {"name": "Salvager's Ledger", "desc": "+20% cogs from wrecks.", "cost": 80, "max": 4},
	"bomb": {"name": "Aether Bomb", "desc": "+1 screen-clearing bomb. The rack holds 5.", "cost": 55, "max": 99},
}

static func is_weapon(id: String) -> bool:
	return WEAPONS.has(id)

static func info(id: String) -> Dictionary:
	if WEAPONS.has(id):
		return WEAPONS[id]
	return PASSIVES[id]
