КОМПЛЕКТ №26 — ПОВЕРХНОСТИ АЭРОПОРТА
Godot 4.x | PC + Android

8 шейдеров:
1 wet_asphalt_pbr — мокрый асфальт и маска влажности.
2 airport_concrete_pbr — бетон перрона и рулёжных дорожек.
3 runway_rubber_tire_marks — резиновые следы шин.
4 runway_paint_worn_markings — изношенная разметка.
5 puddle_surface_layer — отдельный слой луж с анимированной нормалью.
6 surface_cracks_detail — трещины и повреждения.
7 taxiway_oil_fuel_stains — масляные и топливные пятна.
8 wet_surface_reflection_overlay — простой экранный оверлей.

Подготовьте albedo, tangent-space normal, roughness, AO и маски. Для масок белое означает полный эффект, чёрное — отсутствие эффекта. Создайте ShaderMaterial, назначьте .gdshader и заполните текстурные параметры. Для луж используйте отдельную геометрию, избегайте z-fighting.

PC + Android: базовые PBR-материалы подходят обеим платформам. На Android уменьшайте размер текстур, число прозрачных слоёв и уникальных материалов. Screen-reading эффекты требуют осторожного применения. Normal-roughness screen texture поддерживается только Forward+, поэтому она не используется как обязательная функция.

ВАЖНО: исходники не скомпилированы и не проверены внутри вашего проекта. Результат зависит от текстур, UV, геометрии, освещения и настроек отражений. Экранный оверлей не является физически корректным отражением.

Официальные источники:
https://docs.godotengine.org/en/latest/tutorials/shaders/shader_reference/spatial_shader.html
https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html
https://docs.godotengine.org/en/4.4/tutorials/shaders/shader_reference/shading_language.html
