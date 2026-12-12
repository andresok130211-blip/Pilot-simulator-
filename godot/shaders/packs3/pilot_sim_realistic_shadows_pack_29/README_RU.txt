КОМПЛЕКТ №29 — REALISTIC SHADOWS (Godot 4)
Платформы: PC + Android

Содержимое:
01_pbr_shadow_receiver.gdshader — PBR-поверхность, принимающая реальные тени от Light3D.
02_aircraft_surface_shadow.gdshader — материал фюзеляжа/крыла с нормалями и PBR, принимает тени.
03_terrain_shadow_receiver.gdshader — грунт/земля с tiled albedo, normal и roughness.
04_foliage_shadow_caster.gdshader — листья с alpha scissor; подходит для листвы, которая должна участвовать в тенях.
05_shadow_to_opacity.gdshader — режим shadow_to_opacity для специальных прозрачных оверлеев/AR-композитинга.
06_aircraft_contact_shadow.gdshader — мягкая контактная тень под самолётом как дополнительный визуальный слой.
07_projected_cloud_shadow.gdshader — приближённая движущаяся маска облачной тени на земле; это не физическое затенение от облачной геометрии.
08_runway_shadow_receiver.gdshader — PBR-материал ВПП, принимает тени и поддерживает wetness.

ВАЖНО:
- Основные реальные тени создаются не этими шейдерами, а узлами DirectionalLight3D / OmniLight3D / SpotLight3D с включённым Shadow Enabled. Эти материалы по умолчанию не отключают приём теней.
- Для солнца используйте DirectionalLight3D. Для самолёта и объектов сцены включите Cast Shadow; для поверхностей оставьте Receive Shadows.
- Для DirectionalLight3D начните с PSSM 4 Splits, подберите Shadow Max Distance под размер видимой области и аккуратно настройте Bias / Normal Bias.
- Размер shadow map 4096 даёт более детальные тени, но дороже; для мобильных устройств начните с 2048 или ниже и уменьшите число одновременно тенящихся локальных источников света.
- Contact shadows в Godot доступны только в Forward+; на Android/Mobile и Compatibility полагайтесь на обычные shadow maps и более простые настройки.
- Файл 06 требует плоский mesh под самолётом с UV от 0 до 1, корректной ориентацией и прозрачным материалом. Это фейковая контактная тень, не замена shadow map.
- Файл 07 требует mesh-плоскость над поверхностью земли и подготовленную grayscale cloud-shadow mask; смещайте wind_offset из скрипта для движения маски.
- Файл 04 использует ALPHA_SCISSOR_THRESHOLD для вырезания листьев. Проверьте настройки Cast Shadow у соответствующего MeshInstance3D.
- Некоторые режимы/параметры и качество теней зависят от выбранного рендерера Godot и GPU. Shader-код не включает тени автоматически.
- Шейдеры созданы как исходные .gdshader. Они не интегрированы и не проверены компиляцией внутри вашего проекта.

Документация:
https://docs.godotengine.org/ru/4.5/tutorials/3d/lights_and_shadows.html
https://docs.godotengine.org/en/4.5/tutorials/3d/lights_and_shadows.html
https://docs.godotengine.org/en/4.6/tutorials/shaders/shader_reference/spatial_shader.html
https://docs.godotengine.org/en/4.5/classes/class_directionallight3d.html
