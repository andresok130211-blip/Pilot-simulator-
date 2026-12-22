КОМПЛЕКТ №28 — НЕБО, ОБЛАКА И АТМОСФЕРА
Godot 4.x | PC + Android

СОДЕРЖИМОЕ
1. procedural_day_sky.gdshader — процедурное дневное небо и солнечный диск.
2. volumetric_clouds_halfres.gdshader — процедурные облака с half-resolution проходом.
3. cirrus_high_clouds.gdshader — тонкие высокие перистые облака.
4. storm_clouds_sky.gdshader — тёмное штормовое небо и параметр вспышки молнии.
5. sunset_atmosphere_sky.gdshader — закатный градиент и солнечное свечение.
6. night_sky_stars.gdshader — ночное небо со звёздами и мерцанием.
7. horizon_haze_sky.gdshader — атмосферная дымка у горизонта.
8. distance_fog_aircraft_surfaces.gdshader — расстояний туман для Spatial-материалов.

ПОДКЛЮЧЕНИЕ SKY SHADERS
- Создайте ShaderMaterial, назначьте sky shader, затем создайте Sky resource и укажите этот материал в Sky Material.
- Назначьте Sky в Environment (Background = Sky).
- Для солнечного направления и реального освещения сцены используйте DirectionalLight3D.
- Для volumetric_clouds_halfres включён use_half_res_pass: расчёт облаков идёт на половинном разрешении для снижения нагрузки.
- Параметр lightning_flash у storm_clouds_sky можно менять из GDScript для вспышек; это только визуальная вспышка неба, не молния в сцене.

DISTANCE FOG
- distance_fog_aircraft_surfaces — spatial shader-заготовка для материалов объектов. FOG зависит от локального VERTEX; для больших сцен лучше использовать встроенный Fog в Environment или отдельную систему, которая корректно учитывает мировую дистанцию до камеры.
- Не назначайте этот shader вместо полноценного PBR-материала: это демонстрационная основа, её нужно объединить с ALBEDO/NORMAL_MAP/ROUGHNESS конкретного материала.

PC + ANDROID
- Для PC можно использовать детальные sky shaders и облачные слои.
- Для Android уменьшайте сложность шума, число октав и разрешение sky pass; volumetric fog Godot доступен только в Forward+, не в Mobile/Compatibility.
- Sky shader рисует фон и сам по себе не создаёт геометрические облака, тени облаков на земле или физически корректное рассеяние атмосферы.
- Для физически более реалистичного неба сравните встроенный PhysicalSkyMaterial; он использует физически основанную модель, но дороже простого ProceduralSkyMaterial.
- Облачные тени, погодные фронты, осадки и видимость ВПП требуют дополнительных систем сцены.

ВАЖНО
Исходники созданы, но не скомпилированы и не проверены в вашем проекте. Для точной интеграции нужно назначить ShaderMaterial/Sky в Environment и проверить рендерер Godot и целевые устройства.

ОФИЦИАЛЬНЫЕ ИСТОЧНИКИ
https://docs.godotengine.org/en/latest/tutorials/shaders/shader_reference/sky_shader.html
https://docs.godotengine.org/en/4.5/tutorials/3d/environment_and_post_processing.html
https://docs.godotengine.org/en/stable/classes/class_sky.html
https://docs.godotengine.org/en/4.6/classes/class_physicalskymaterial.html
