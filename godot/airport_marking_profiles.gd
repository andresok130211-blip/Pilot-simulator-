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
		# AIP inventory consumed by the per-runway-end TDZ renderer.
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
	},
	"CDG": {
		"source": "AIP France LFPG AD 2.9, AD 2.12 and AD 2.14, AIRAC 24 DEC 2026",
		"source_url": "https://www.sia.aviation-civile.gouv.fr/media/dvd/eAIP_24_DEC_2026/FRANCE/AIRAC-2026-12-24/html/eAIP/FR-AD-2.LFPG-fr-FR.html",
		# AD 2.9 confirms touchdown-area markings on the four runway pairs.
		"tdz": ["08L", "26R", "08R", "26L", "09L", "27R", "09R", "27L"],
		# The published AIP states 300 m fixed-distance markings. TDZ pair
		# spacing follows the standard pattern; the AIP does not publish per-pair
		# coordinates in AD 2.9, so no finer airport-specific geometry is invented.
		"fixed_distance_marking_m": 300.0,
		"tdz_distances": [150.0, 300.0, 450.0, 600.0, 750.0, 900.0],
		"displaced_thresholds": {
			"26R": {"lat": 48.9983194, "lon": 2.6020111},
			"27L": {"lat": 49.0232528, "lon": 2.5621167}
		},
		"no_first_chevrons": ["26R"],
		"ils_cat_i_holding_offsets_m": [90.0, 107.5],
		"ils_cat_iii_holding_positions": true,
		"no_entry_markings": true,
		"rwsl_runways": ["09R/27L", "08L/26R"],
		"notes": [
			"AD 2.9 specifies ICAO runway markings, threshold markings, runway centreline, fixed-distance markings at 300 m and touchdown-area markings.",
			"AD 2.12 lists displaced thresholds for 26R and 27L; 26R has no first displaced-threshold chevrons.",
			"ILS CAT I holding markings are 90 m or 107.5 m from runway centreline; CAT III holding markings are also published.",
			"No-entry markings apply on exit-only taxiways towards the runway. Exact taxiway geometry must come from the current airport chart.",
			"Runway Status Lights are installed on 09R/27L and 08L/26R."
		]
	}
}
