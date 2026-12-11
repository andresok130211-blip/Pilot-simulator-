КОМПЛЕКТ №23 — ОБЛАКА И АТМОСФЕРА НА БОЛЬШОЙ ВЫСОТЕ
Godot 4 | PC + Android

СОДЕРЖИМОЕ
- procedural_high_altitude_sky.gdshader — градиентное небо, солнечный диск и ореол.
- volumetric_cloud_layer_sky.gdshader — процедурный слой облаков в half-resolution pass.
- cirrus_streaks_sky.gdshader — тонкие перистые облака.
- aircraft_contrail_ribbon.gdshader — материал следа самолёта.
- contrail_particle_motion.gdshader — перенос частиц конденсационного следа ветром.
- high_altitude_aerial_haze.gdshader — лёгкая экранная дымка/слой горизонта на геометрии.
- high_altitude_cloud_shadow.gdshader — движущаяся маска облачной тени для поверхности.
- thin_atmosphere_glow_sky.gdshader — тонкий атмосферный ореол.

ПОДКЛЮЧЕНИЕ
1. Sky-файлы назначайте в ShaderMaterial ресурса Sky (Sky > Material).
   Для нескольких sky-эффектов объединяйте логику в один sky shader: один Sky
   использует один материал.
2. Для облаков включён use_half_res_pass: это снижает стоимость вычислений.
   Настройте облачный слой через параметры coverage, scale и softness.
3. Contrail ribbon — материал на вытянутой ribbon-геометрии/mesh. Сам по себе
   он не создаёт след. Для динамического следа используйте GPUParticles3D
   с trail mesh или генерируемую ленту.
4. contrail_particle_motion.gdshader — ParticleProcess shader, а не материал
   отображения частиц. Для видимости задайте Draw Pass и отдельный Spatial material.
5. high_altitude_aerial_haze требует подходящей геометрии (например, большой
   полупрозрачной оболочки/слоя), корректных UV и аккуратного порядка прозрачности.
6. high_altitude_cloud_shadow использует маску облаков и предназначен для поверхности
   земли/объектов с UV, а не для реальной динамической тени от облаков.

ВАЖНО
- Эти шейдеры дают процедурные художественные эффекты, а не полноценную
  физически точную атмосферную модель, симуляцию облачной жидкости или rayleigh/
  mie scattering полного качества.
- Для настоящего volumetric fog используйте Environment.volumetric_fog и FogVolume
  там, где это поддерживает выбранный рендерер/устройство. Не путайте sky shader
  с FogVolume shader.
- В мобильном режиме выбирайте меньшую плотность облаков, минимизируйте число
  прозрачных слоёв и проверяйте производительность на целевом Android-устройстве.
- Для разных типов неба предпочтительно иметь отдельные пресеты материала и
  переключать их параметрами/ресурсами из GDScript.
- Файлы подготовлены по документации Godot 4, но не проверены компиляцией
  внутри вашего проекта. Проверьте их в точной версии движка и выбранном рендерере.

ДОКУМЕНТАЦИЯ
https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/sky_shader.html
https://docs.godotengine.org/en/latest/about/list_of_features.html
https://docs.godotengine.org/en/latest/tutorials/shaders/introduction_to_shaders.html
