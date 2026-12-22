PILOT SIM — WATER & REFLECTIONS PACK 16
Godot 4 spatial shaders | Desktop + Android targets

Содержимое:
- airport_water_surface.gdshader — базовая водная поверхность с двумя normal maps.
- water_ripple_procedural.gdshader — процедурная рябь.
- water_fresnel_reflection.gdshader — Fresnel-подсветка скользящих углов; не трассирует отражения.
- rain_impact_rings.gdshader — кольца от дождевых капель на плоскости.
- water_edge_foam.gdshader — пена у кромки, использует noise texture.
- water_puddle_mirror.gdshader — маска луж и волнистые блики.
- underwater_depth_tint.gdshader — приближённое окрашивание по локальной глубине/координате.
- water_caustics_light.gdshader — анимированный узор каустики по текстуре.

ВАЖНО:
1. Это исходники шейдеров Godot 4, но они не компилировались в вашем проекте.
2. Fresnel — не полноценные SSR/planar reflections. Для отражений настройте отражающий источник/экранный эффект отдельно.
3. Для реалистичного результата подготовьте seamless normal/noise/caustics textures и puddle mask.
4. Для Android используйте меньшие текстуры, ограничьте прозрачные слои и отключайте дорогие эффекты на слабых устройствах.
5. underwater_depth_tint требует корректной геометрии/UV и может потребовать адаптации под конкретную сцену.
