# Реалистичность аэропортов — техническая база проекта

Документ фиксирует проверяемые визуальные ориентиры и принципы реализации для Pilot Simulator. Он относится к визуальной сцене; полётная физика, аэродинамика, характеристики самолётов и разрушения не являются частью этой работы.

## Нормативные ориентиры

- **FAA AC 150/5340-1M — Standards for Airport Markings**: официальная база по разметке ВПП, рулёжных дорожек и перронов.  
  https://www.faa.gov/airports/resources/advisory_circulars/index.cfm/go/document.current/documentNumber/150_5340-1
- **FAA AC 150/5300-13B Change 1 — Airport Design**: актуальные рекомендации по геометрии ВПП, рулёжек, перронов и аэродромной инфраструктуры.  
  https://www.faa.gov/airports/resources/advisory_circulars/index.cfm/go/document.current/documentNumber/150_5300-13B
- **FAA Aeronautical Information Manual, Airport Marking Aids and Signs**: назначение разметки и цветовые правила: белая разметка ВПП, жёлтая разметка рулёжек и зон удержания.  
  https://www.faa.gov/air_traffic/publications/aim_html/chap2_section_3.html
- **ICAO APAC, Aerodrome Design guidance**: общие принципы связи ВПП, рулёжек и перрона, а также требование учитывать габариты расчётного самолёта.  
  https://www.icao.int/sites/default/files/APAC/Meetings/2024/2024%20APANPIRG-35/3-Working%20Papers/WP09-AI-3.1-Outcomes-of-AOP-SG-8-for-APANPIRG-35.pdf

FAA и ICAO — не взаимозаменяемые нормы. Их документы используются как инженерные ориентиры, а не как утверждение, что каждый аэропорт мира имеет одинаковую схему.

## Визуальные признаки, которые должны читаться в игре

### ВПП
- Реальная длина, ширина, направление и положение берутся из данных конкретного аэродрома, а не из условной прямоугольной схемы.
- Основная разметка — белая: номера торцов, пороговые полосы, осевая линия, aiming points и, где уместно, touchdown-zone markings.
- Ночью визуально различимы огни кромки, осевой линии, порогов и конца ВПП; огни должны быть дешёвыми для мобильного рендера.
- Покрытие и обочины должны иметь отличимую фактуру и тон, но без чрезмерного контраста.

### Рулёжки и перрон
- Осевая линия рулёжки — жёлтая; жёлтые линии удержания располагаются у соответствующих пересечений.
- Кромки выделяются только там, где это требуется для отделения рулёжки от соседнего покрытия.
- Стоянки должны совпадать с фактическими parking-position/gate данными; направляющая линия и стоп-позиция ориентируются по оси стоянки.
- Синие огни кромок рулёжек, жёлтые огни runway-guard и прожекторы перрона размещаются раздельно по назначению.
- Перрон визуально отличается от асфальтовой рулёжки; разметка стоянок не должна перекрывать колёса или телетрапы.

### Терминалы, ангары и инфраструктура
- Использовать реальные OSM-контуры зданий и доступные высоты, не подменять сложные терминалы случайными коробками.
- Читаемые детали: остекление и стойки фасада, навесы входов, крыши с вентиляционными блоками, ворота ангаров, телетрапы, мачты освещения и сигнальные огни.
- Диспетчерская башня и навигационные объекты должны быть видны с аэродрома, но не мешать рулению и стоянкам.
- Внешний вид разных аэропортов должен зависеть от реальной планировки и доступных данных, а не от единого шаблона.

## Текущая реализация в Godot

- `godot/world.gd::_airport_mesh` строит ВПП и поверхности.
- `_airport_draw_real_runway` использует координаты торцов реальных ВПП.
- `godot/airport_marking_profiles.gd` stores per-runway-end markings verified against published AIP data. The first reviewed profile is Amsterdam Schiphol (AMS), AIRAC 11/2026; `world.gd` uses its per-end aiming-point list instead of drawing the pair indiscriminately.
- The AMS profile also drives touchdown-zone pairs on runway ends listed by AIP. The renderer follows EASA CS ADR-DSN.L.545: up to six pairs for runways at least 2,400 m long, 150 m spacing from the threshold, omitting a pair coincident with or within 50 m of the aiming-point marking. Aiming-point start distance follows EASA CS ADR-DSN.L.540 Table L-1 (400 m for runways >=2,400 m; 300 m for 1,200–2,400 m); PAPI visual-slope-origin overrides still require airport-specific data. Runway side stripes now use the EASA minimum width (0.9 m for runways >=30 m; 0.45 m for narrower runways). Taxiway centreline colour exceptions are applied only when the OSM path has a matching taxiway name; the current AMS OSM geometry contains many unnamed paths, so those segments remain yellow until a chart-to-geometry match is available.
- The Schiphol AIP inventory also records touchdown-zone markings, turn-pad markings, runway holding-position markings, and taxiway-centreline colour exceptions. TDZ and taxiway exceptions are retained as source metadata until their dedicated geometry renderer is implemented.
- `_airport_osm_surface` строит перроны, рулёжки, taxilanes, стоянки и позиции удержания.
- `_airport_osm_details` и `_airport_osm_building` строят реальные здания по OSM-контурам.
- `_airport_osm_facade_details` добавляет оконные полосы, стойки, кровельное оборудование и входной навес.
- `_airport_runway_designators` добавляет номера ВПП, PAPI и подходные огни.
- `_airport_real_runway_lights` добавляет дешёвые инстансированные огни кромки, осевой линии, порогов и конца ВПП. Огни переключаются существующей системой времени суток и используют MultiMesh, чтобы не создавать отдельный узел для каждой лампы.
- OSM-геометрия остаётся источником реальной планировки; процедурные элементы дополняют её, а не заменяют.

## Ограничения и следующие проверки

1. Сверять отдельные аэропорты по официальным аэродромным схемам и AIP, когда они доступны.
2. Проверять корректность реальных схем удержания, рулёжных соединителей и стоянок отдельно от декоративных элементов.
3. Проверять видимость и мерцание ночных огней на Android при низком и высоком качестве.
4. Ограничивать количество инстансов и избегать множества динамических источников света.
5. Любые дальнейшие изменения выполнять только в визуальном слое. Не менять физику полёта, модель разрушений, расчёт аэродинамики и параметры самолётов.

## First chart-reviewed airport profile: Amsterdam Schiphol (AMS)

The profile is based on the Netherlands AIP, EHAM AD 2.9, AIRAC 11/2026 (29 October 2026): https://eaip.lvnl.nl/AIRAC%20AMDT%2011-2026_2026_10_29/eAIP/EH-AD%202%20EHAM%201-en-GB.html. The AIP distinguishes markings by individual runway end. In particular, runway 18L and runway 36L do not list aiming-point markings, while the other ends in the profile do. The game now respects that difference. The published TDZ inventory, turn-pad ends, runway-holding markings, and special taxiway centreline colours are stored in the profile for subsequent renderer work; they are not yet all drawn. Operational changes and NOTAMs are outside the static game data and must not be inferred from this profile.

The current Schiphol AIP additionally specifies white towing-only markings on apron U, orange/blue taxiway centreline exceptions, and turn-pad markings at RWY 24 and RWY 36L. These are stored in the profile. The renderer does not invent the turn-pad geometry, and it applies named taxiway colours only where the underlying OSM segment carries a matching name. Sources: Netherlands AIP EHAM AD 2.9 (AIRAC 11/2026), https://eaip.lvnl.nl/AIRAC%20AMDT%2011-2026_2026_10_29/eAIP/EH-AD%202%20EHAM%201-en-GB.html; EASA CS ADR-DSN.L.545, https://www.easa.europa.eu/en/downloads/136283/en#page=135.

The aiming-point and TDZ geometry is based on EASA CS ADR-DSN.L.540 and L.545, while runway side-stripe widths follow L.550: https://www.easa.europa.eu/en/downloads/136283/en#page=134 and https://www.easa.europa.eu/en/downloads/136283/en#page=135. The AMS AIP confirms which individual runway ends actually carry aiming-point and TDZ markings. Exact PAPI slope-origin positions and turn-pad shapes are not guessed; those still require chart-specific coordinates.


## Second chart-reviewed airport profile: Paris Charles de Gaulle (CDG)

The profile is based on the French SIA AIP LFPG, AIRAC effective 24 December 2026, sections AD 2.9, AD 2.12 and AD 2.14: https://www.sia.aviation-civile.gouv.fr/media/dvd/eAIP_24_DEC_2026/FRANCE/AIRAC-2026-12-24/html/eAIP/FR-AD-2.LFPG-fr-FR.html.

The AIP confirms threshold and centreline markings, 300 m fixed-distance markings and touchdown-area markings. The game now supports an airport-specific TDZ spacing list and uses the published six-pair spacing for CDG's listed touchdown areas. The profile also records displaced-threshold coordinates for 26R and 27L, the absence of the first chevrons at 26R, CAT I/CAT III holding-marking information, no-entry marking requirements and the runways with RWSL.

Important limitation: the displaced-threshold coordinates and holding/no-entry details are stored as source metadata; they are not yet fully drawn from exact chart geometry. The generic runway mesh still needs a dedicated threshold-offset implementation before those details can be claimed as visually exact. No taxiway identity or no-entry location is guessed from unnamed OSM geometry.
