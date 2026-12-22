PILOT SIM — FLIGHT & ENGINE EFFECTS PACK 19
Godot 4 spatial shaders | Desktop + Android

Содержимое:
1. propeller_disc_blur.gdshader — полупрозрачный диск вращающегося винта.
2. propeller_blade_motion.gdshader — PBR-материал лопасти; вращение задаёт родительский узел/контроллер.
3. jet_exhaust_shock_diamonds.gdshader — стилизованные ударные ромбы реактивной струи.
4. compressor_stall_vapor.gdshader — вихревые облака пара при срыве потока компрессора.
5. engine_mount_vibration.gdshader — небольшая вершинная вибрация деталей мотогондолы.
6. wing_flex_subtle.gdshader — визуальный прогиб крыла по UV.x.
7. static_discharge_corona.gdshader — свечение статических разрядов у кромок/антенн.
8. landing_gear_tire_heat.gdshader — тепловое свечение тормозов/колёс после посадки.

ВАЖНО:
- Это исходники Godot 4; они не компилировались в вашем проекте.
- Шейдеры дают визуальные эффекты, а не физическую модель двигателя или крыла.
- Для wing_flex_subtle UV.x должен идти от корня крыла к законцовке; для точного изгиба нужна подходящая сетка.
- Для propeller_disc_blur используйте отдельный диск/плоскость и настройте прозрачность.
- Передавайте throttle, load_factor, brake_temperature и другие параметры из GDScript.
- На Android отключайте второстепенные прозрачные эффекты и снижайте детализацию.
