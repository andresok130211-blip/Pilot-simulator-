# Polyfork: free low-poly 3D models

**4,332 free low-poly 3D models and 41 themed kits** for three.js, games and the web. GLB or ES module, no account, no key.

[Browse on polyfork.dev](https://polyfork.dev/assets) · [Kits](#kits) · [By type](#browse-by-type) · [catalog.json](catalog.json)

<a href="https://polyfork.dev/asset/pop-top-camper-van-62a322"><img src="https://polyfork.dev/files/pop-top-camper-van-62a322/renders/hero.png?v=1793376536" width="320" alt="Pop-Top Camper Van, a free low-poly 3D model"></a>

## A model is a program

Load a Polyfork model as a mesh, or import it as code and change it with knobs. This page runs as it is: save it as `van.html` and open it.

```html
<!doctype html>
<body style="margin:0">
<script type="importmap">
{ "imports": {
  "three": "https://unpkg.com/three@0.180.0/build/three.module.js",
  "three/addons/": "https://unpkg.com/three@0.180.0/examples/jsm/"
} }
</script>
<script type="module">
  import * as THREE from 'three';
  import { createAsset } from 'https://polyfork.dev/cdn/pop-top-camper-van-62a322.mjs';

  const scene = new THREE.Scene();
  scene.background = new THREE.Color('#e9edf3');
  scene.add(new THREE.HemisphereLight('#ffffff', '#8a94a6', 3));

  const camera = new THREE.PerspectiveCamera(35, innerWidth / innerHeight, 0.1, 100);
  camera.position.set(6, 3.5, 7);
  camera.lookAt(0, 1, 0);

  const renderer = new THREE.WebGLRenderer({ antialias: true });
  renderer.setSize(innerWidth, innerHeight);
  document.body.append(renderer.domElement);

  // Every knob is an argument. Try roof: 1, colorway: 'sunflower', season: 'summer'.
  scene.add(createAsset({ colorway: 'tomato', roof: 0, season: 'winter' }));

  renderer.render(scene, camera);
</script>
```

Want a plain mesh? Every model is also a glTF 2.0 file, for three.js, Unity, Godot, Blender or anything else that reads GLB:

```js
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';

const gltf = await new GLTFLoader().loadAsync('https://polyfork.dev/cdn/pop-top-camper-van-62a322.glb');
scene.add(gltf.scene);
```

From a terminal, one command puts a model in your project, no install:

```sh
npx polyfork add pop-top-camper-van-62a322
```

Each model's page on polyfork.dev lists its knobs and has FBX, USD and OBJ too. Using Unity? There is a [connector](https://github.com/lucas-martinic/polyfork-unity-connector).

## Kits

Every kit is a themed set of parts on one palette and one scale, so everything you combine belongs to the same world.

<table>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/3d-ui-kit-5635f7.md"><img src="covers/3d-ui-kit-5635f7.jpg" alt="3D UI kit low-poly 3D kit"><br><strong>3D UI kit</strong></a><br><sub>61 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/airport-43b137.md"><img src="covers/airport-43b137.jpg" alt="Airport low-poly 3D kit"><br><strong>Airport</strong></a><br><sub>102 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/alpine-and-snow-092f66.md"><img src="covers/alpine-and-snow-092f66.jpg" alt="Alpine and Snow low-poly 3D kit"><br><strong>Alpine and Snow</strong></a><br><sub>59 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/campground-lake-ad32b0.md"><img src="covers/campground-lake-ad32b0.jpg" alt="Campground &amp; Lake low-poly 3D kit"><br><strong>Campground &amp; Lake</strong></a><br><sub>62 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/chile-fiestas-patrias-87e847.md"><img src="covers/chile-fiestas-patrias-87e847.jpg" alt="Chile: Fiestas Patrias low-poly 3D kit"><br><strong>Chile: Fiestas Patrias</strong></a><br><sub>63 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/christmas-village-fbc27a.md"><img src="covers/christmas-village-fbc27a.jpg" alt="Christmas Village low-poly 3D kit"><br><strong>Christmas Village</strong></a><br><sub>61 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/chrome-arcology-transit-kit-87a0e1.md"><img src="covers/chrome-arcology-transit-kit-87a0e1.jpg" alt="Chrome Arcology Transit kit low-poly 3D kit"><br><strong>Chrome Arcology Transit kit</strong></a><br><sub>60 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/chronos-hearth-kit-4827fd.md"><img src="covers/chronos-hearth-kit-4827fd.jpg" alt="Chronos Hearth kit low-poly 3D kit"><br><strong>Chronos Hearth kit</strong></a><br><sub>61 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/clockwork-hand-adornments-kit-3aeccc.md"><img src="covers/clockwork-hand-adornments-kit-3aeccc.jpg" alt="Clockwork Hand Adornments kit low-poly 3D kit"><br><strong>Clockwork Hand Adornments kit</strong></a><br><sub>50 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/coast-and-boardwalk-d883fd.md"><img src="covers/coast-and-boardwalk-d883fd.jpg" alt="Coast and Boardwalk low-poly 3D kit"><br><strong>Coast and Boardwalk</strong></a><br><sub>62 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/construction-site-9e40b0.md"><img src="covers/construction-site-9e40b0.jpg" alt="Construction Site low-poly 3D kit"><br><strong>Construction Site</strong></a><br><sub>62 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/coral-reef-a7128a.md"><img src="covers/coral-reef-a7128a.jpg" alt="Coral Reef low-poly 3D kit"><br><strong>Coral Reef</strong></a><br><sub>54 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/countryside-railway-9b4c57.md"><img src="covers/countryside-railway-9b4c57.jpg" alt="Countryside Railway low-poly 3D kit"><br><strong>Countryside Railway</strong></a><br><sub>103 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/cozy-farm-cc979f.md"><img src="covers/cozy-farm-cc979f.jpg" alt="Cozy Farm low-poly 3D kit"><br><strong>Cozy Farm</strong></a><br><sub>60 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/dragons-lair-dark-dragon-782570.md"><img src="covers/dragons-lair-dark-dragon-782570.jpg" alt="Dragons Lair low-poly 3D kit"><br><strong>Dragons Lair</strong></a><br><sub>62 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/dia-de-muertos-f2f8f8.md"><img src="covers/dia-de-muertos-f2f8f8.jpg" alt="Día de Muertos kit low-poly 3D kit"><br><strong>Día de Muertos kit</strong></a><br><sub>62 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/emerald-gilded-runes-kit-abfc30.md"><img src="covers/emerald-gilded-runes-kit-abfc30.jpg" alt="Emerald Gilded Runes kit low-poly 3D kit"><br><strong>Emerald Gilded Runes kit</strong></a><br><sub>60 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/frontier-town-a0085b.md"><img src="covers/frontier-town-a0085b.jpg" alt="Frontier Town low-poly 3D kit"><br><strong>Frontier Town</strong></a><br><sub>61 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/grimlight-denizens-kit-a6dc02.md"><img src="covers/grimlight-denizens-kit-a6dc02.jpg" alt="Grimlight Denizens kit low-poly 3D kit"><br><strong>Grimlight Denizens kit</strong></a><br><sub>63 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/halloween-night-46ade4.md"><img src="covers/halloween-night-46ade4.jpg" alt="Halloween Night low-poly 3D kit"><br><strong>Halloween Night</strong></a><br><sub>61 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/hospital-kit-2ebfcb.md"><img src="covers/hospital-kit-2ebfcb.jpg" alt="Hospital kit low-poly 3D kit"><br><strong>Hospital kit</strong></a><br><sub>57 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/japanese-suburban-city-street-baa482.md"><img src="covers/japanese-suburban-city-street-baa482.jpg" alt="Little Tokyo kit low-poly 3D kit"><br><strong>Little Tokyo kit</strong></a><br><sub>57 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/loot-lode-kit-63191e.md"><img src="covers/loot-lode-kit-63191e.jpg" alt="Loot &amp; Lode kit low-poly 3D kit"><br><strong>Loot &amp; Lode kit</strong></a><br><sub>67 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/medieval-village-kit-ca0b43.md"><img src="covers/medieval-village-kit-ca0b43.jpg" alt="Medieval Village Kit low-poly 3D kit"><br><strong>Medieval Village Kit</strong></a><br><sub>60 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/mediterranean-island-village-4ac936.md"><img src="covers/mediterranean-island-village-4ac936.jpg" alt="Mediterranean Island Village low-poly 3D kit"><br><strong>Mediterranean Island Village</strong></a><br><sub>60 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/modern-restaurant-cafe-01ea4c.md"><img src="covers/modern-restaurant-cafe-01ea4c.jpg" alt="Modern Restaurant Cafe kit low-poly 3D kit"><br><strong>Modern Restaurant Cafe kit</strong></a><br><sub>60 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/the-ultimate-rpg-character-a066e1.md"><img src="covers/the-ultimate-rpg-character-a066e1.jpg" alt="Mythic Character Vault low-poly 3D kit"><br><strong>Mythic Character Vault</strong></a><br><sub>68 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/nature-forest-kit-f29d6a.md"><img src="covers/nature-forest-kit-f29d6a.jpg" alt="Nature &amp; Forest Kit low-poly 3D kit"><br><strong>Nature &amp; Forest Kit</strong></a><br><sub>59 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/neighborhood-pathways-kit-a992cf.md"><img src="covers/neighborhood-pathways-kit-a992cf.jpg" alt="Neighborhood Pathways kit low-poly 3D kit"><br><strong>Neighborhood Pathways kit</strong></a><br><sub>61 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/nyc-city-kit-fbca88.md"><img src="covers/nyc-city-kit-fbca88.jpg" alt="New York City Kit low-poly 3D kit"><br><strong>New York City Kit</strong></a><br><sub>93 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/office-794453.md"><img src="covers/office-794453.jpg" alt="Office low-poly 3D kit"><br><strong>Office</strong></a><br><sub>60 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/office-reefscape-kit-1afd7c.md"><img src="covers/office-reefscape-kit-1afd7c.jpg" alt="Office Reefscape kit low-poly 3D kit"><br><strong>Office Reefscape kit</strong></a><br><sub>60 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/pirate-cove-2ebea4.md"><img src="covers/pirate-cove-2ebea4.jpg" alt="Pirate Cove kit low-poly 3D kit"><br><strong>Pirate Cove kit</strong></a><br><sub>61 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/racing-cars-kit-660d53.md"><img src="covers/racing-cars-kit-660d53.jpg" alt="Retro Cars Kit low-poly 3D kit"><br><strong>Retro Cars Kit</strong></a><br><sub>29 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/skatepark-0922a9.md"><img src="covers/skatepark-0922a9.jpg" alt="Skatepark kit low-poly 3D kit"><br><strong>Skatepark kit</strong></a><br><sub>60 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/salvage-commons-d0be9f.md"><img src="covers/salvage-commons-d0be9f.jpg" alt="Sky Town low-poly 3D kit"><br><strong>Sky Town</strong></a><br><sub>62 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/space-base-kit-cf65de.md"><img src="covers/space-base-kit-cf65de.jpg" alt="Space Base Kit low-poly 3D kit"><br><strong>Space Base Kit</strong></a><br><sub>61 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/spaceship-wars-kit-234642.md"><img src="covers/spaceship-wars-kit-234642.jpg" alt="Spaceship Wars Kit low-poly 3D kit"><br><strong>Spaceship Wars Kit</strong></a><br><sub>29 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/stadium-5db167.md"><img src="covers/stadium-5db167.jpg" alt="Stadium low-poly 3D kit"><br><strong>Stadium</strong></a><br><sub>71 parts</sub></td>
</tr>
<tr>
<td align="center" valign="top" width="33%"><a href="kits/this-is-a-whimsical-dd1bde.md"><img src="covers/this-is-a-whimsical-dd1bde.jpg" alt="Storybook Sandbox low-poly 3D kit"><br><strong>Storybook Sandbox</strong></a><br><sub>63 parts</sub></td>
<td align="center" valign="top" width="33%"><a href="kits/symphony-stagecraft-kit-bf2de0.md"><img src="covers/symphony-stagecraft-kit-bf2de0.jpg" alt="Symphony Stagecraft kit low-poly 3D kit"><br><strong>Symphony Stagecraft kit</strong></a><br><sub>64 parts</sub></td>
</tr>
</table>

### In production

- [Ancient Egypt](kits/ancient-egypt-3a3a52.md), 70 parts so far
- [Contemporary Santiago de Chile](kits/contemporary-santiago-de-chile-b5eb99.md), 8 parts so far
- [Contemporary Tokyo Downtown](kits/contemporary-tokyo-downtown-da1b75.md), 94 parts so far
- [Dungeon & Crypt](kits/dungeon-crypt-c27d93.md), 67 parts so far
- [Easter Island (Rapa Nui)](kits/easter-island-rapa-nui-368e86.md), 59 parts so far
- [Hollywood Backlot 1960s-70s](kits/hollywood-golden-age-backlot-5cd700.md), 73 parts so far
- [Hotel Casino kit](kits/casino-3dd029.md), 122 parts so far
- [Industrial Freight Yard](kits/warehouse-and-logistics-activity-f7e79d.md), 59 parts so far
- [Insect World kit](kits/insect-world-e44b9f.md), 58 parts so far
- [Medieval Japan](kits/medieval-japan-cb01ad.md), 60 parts so far
- [Mind's Canvas](kits/create-a-60-asset-7641fe.md), 60 parts so far
- [Mythic Menagerie](kits/create-a-60-asset-eef19e.md), 60 parts so far
- [Myths of Olympus](kits/myths-of-olympus-d03622.md), 71 parts so far
- [Open Plan](kits/open-plan-b2ebd3.md), 63 parts so far
- [Prehistoric Valley](kits/prehistoric-valley-8638dc.md), 59 parts so far
- [Research Lab](kits/research-lab-9b9b5d.md), 61 parts so far
- [Roadside Americana](kits/roadside-americana-50d40c.md), 60 parts so far
- [Three Kingdoms Settlements](kits/three-kingdoms-settlements-a-1e817b.md), 64 parts so far
- [University](kits/university-959b66.md), 61 parts so far
- [Warlord Horsemen kit](kits/warlord-horsemen-kit-ea3863.md), 51 parts so far

## Browse by type

| Type | Models |
|---|--:|
| [Characters](models/characters.md) | 208 |
| [Animals](models/animals.md) | 386 |
| [Buildings](models/buildings.md) | 701 |
| [Vehicles](models/vehicles.md) | 282 |
| [Props](models/props.md) | 2,597 |
| [Terrain](models/terrain.md) | 22 |
| [Attachments](models/attachments.md) | 48 |
| [Nano](models/nano.md) | 86 |
| [Hands](models/hands.md) | 2 |

Looking for something specific? Search [polyfork.dev/assets](https://polyfork.dev/assets), or ask for a model that is not here yet on the [requests board](https://polyfork.dev/requests).

## For tools and agents

From a shell, the [CLI](https://www.npmjs.com/package/polyfork) searches and fetches one model at a time: `npx polyfork search <words>`, then `npx polyfork add <id>`, with `--json` for structured output. [`catalog.json`](catalog.json) lists every model with its links, and the [API](https://polyfork.dev/llms.txt) needs no key for free models.

## What is in this repository

An index: names, links and small kit covers. **There are no model files here**, they stay on polyfork.dev, so a link always gets the latest version of a model. The list is generated from the live catalogue.

## Licence

Free models can be used in personal and commercial projects, changed however you like, and need no attribution. Their mesh files (GLB, FBX, USD, OBJ) are also [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/): share or re-host them as long as each keeps its credit line, which every model's page gives. The `.mjs` source and the HD editions are not CC BY. The [full terms](https://polyfork.dev/licensing) apply, and [LICENSE.md](LICENSE.md) covers this index.
