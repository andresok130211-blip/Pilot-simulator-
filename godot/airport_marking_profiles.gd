extends RefCounted
# Проверенные по действующему AIP сведения о разметке конкретных аэродромов.
# Ключи в массивах — обозначения отдельных торцов ВПП, не пары ВПП.
# Отсутствие аэропорта в P означает: использовать общий визуальный профиль без
# заявлений о точном соответствии опубликованной аэродромной схеме.
const P := {
	"AMS": {
		"source": "AIP Netherlands EHAM AD 2.9, AIRAC 11/2026, 29 OCT 2026",
		"source_url": "https://eaip.lvnl.nl/AIRAC%20AMDT%2011-2026_2026_10_29/eAIP/EH-AD%202%20EHAM%201-en-GB.html",
		# AD 2.9, section RWY markings: aiming-point markings are not listed
		# on RWY 18L or RWY 36L. All other listed runway ends have them.
		"aiming": ["04", "22", "06", "24", "09", "27", "18C", "36C", "36R", "18R"],
		# AD 2.9 runway marking inventory. Kept as source data for the
		# dedicated touchdown-zone renderer; not drawn by the generic renderer yet.
		"tdz": ["04", "22", "06", "24", "09", "27", "18C", "36C", "36R", "18R"],
		"turn_pad": ["24", "36L"],
		"runway_holding_position": ["09", "27"],
		"taxiway_centerline_exceptions": {
			"A19E": "orange",
			"A19W": "blue",
			"P20": "blue",
			"P24": "blue",
			"P22": "orange",
			"P26": "orange",
			"U": "white"
		},
		"notes": [
			"Yellow taxiway centre lines are the standard; A19E/A19W and remote holding positions P20/P22/P24/P26 have published colour exceptions.",
			"Centreline markings continue across the full runway width at N2-E6 across RWY 09/27 and S7W-S8 across RWY 06/24.",
			"White parallel towing guidance east of RWY 18L/36R is for towing operations, not pilot taxi guidance."
		]
	}
}
