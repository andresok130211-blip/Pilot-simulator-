КОМПЛЕКТ №25 — НОЧНОЕ ОСВЕЩЕНИЕ АЭРОПОРТА
Godot 4.x | PC + Android

СОДЕРЖИМОЕ
1. runway_edge_light_emissive.gdshader — огни края ВПП.
2. runway_centerline_lights.gdshader — осевые огни ВПП.
3. taxiway_blue_edge_lights.gdshader — синие огни краёв рулёжных дорожек.
4. approach_lighting_system.gdshader — огни системы захода на посадку.
5. airport_floodlight_fixture.gdshader — материал корпуса и светящейся панели прожектора.
6. night_emissive_windows.gdshader — окна терминала с маской освещённых окон.
7. light_beam_cone_fog.gdshader — условный световой конус для геометрии прожектора.
8. aircraft_beacon_strobe_emission.gdshader — импульсный маяк/проблесковый огонь самолёта.

ПОДКЛЮЧЕНИЕ
- Создайте ShaderMaterial и назначьте соответствующий .gdshader.
- Для огней ВПП и рулёжных дорожек используйте отдельные небольшие mesh-объекты или инстансинг. Не делайте один огромный прозрачный mesh на весь аэропорт.
- Для night_emissive_windows назначьте window_mask: белые области текстуры обозначают светящиеся окна, чёрные — выключенные. Используйте UV-развёртку фасада.
- Для airport_floodlight_fixture передавайте в COLOR.r маску лампы: значения около 1 — светящаяся часть, около 0 — корпус.
- Для light_beam_cone_fog нужна отдельная геометрия конуса/объёма с UV от основания к вершине. Эффект — художественная полупрозрачная добавка, а не физическая модель рассеяния.
- Эмиссия сама по себе не освещает окружающие объекты. Для реального освещения покрытия, самолётов и терминалов добавьте Light3D: SpotLight3D/OmniLight3D, настройте тени и GI отдельно.
- Glow/Bloom настраивается в Environment (Glow) или через подходящий постпроцессинг. Эмиссия материала только создаёт яркий HDR-сигнал.

PC И ANDROID
- PC: можно сочетать emissive-материалы, Light3D, тени и Forward+ volumetric fog.
- Android: используйте Mobile renderer, уменьшите число динамических источников света, отключите тени у большинства дальних огней, объединяйте повторяющиеся объекты через MultiMeshInstance3D и используйте менее дорогой обычный Fog.
- Godot Volumetric Fog официально поддерживается только Forward+, не Mobile/Compatibility. На Android этот эффект не должен быть обязательным.
- Для большого количества огней предпочтительнее emissive-геометрия и небольшое число настоящих источников света возле игрока/самолёта.

ВАЖНО
- Все шейдеры подготовлены как исходные файлы Godot Shader Language (.gdshader).
- Они не были скомпилированы и проверены внутри вашего проекта.
- Эффекты не заменяют полноценную систему освещения, GI, физические источники света или постобработку.
- Для корректного вида требуются подходящие UV, маски, геометрия и настройка сцены.

ИСПОЛЬЗОВАННЫЕ ОФИЦИАЛЬНЫЕ ИСТОЧНИКИ
https://docs.godotengine.org/en/4.4/tutorials/3d/volumetric_fog.html
https://docs.godotengine.org/en/latest/tutorials/3d/lights_and_shadows.html
https://docs.godotengine.org/en/latest/tutorials/3d/environment_and_post_processing.html
