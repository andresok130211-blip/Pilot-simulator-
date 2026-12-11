КОМПЛЕКТ №24 — ДОЖДЬ, СНЕГ, ГРАД И ОБЛЕДЕНЕНИЕ
Godot 4 | PC + Android

СОДЕРЖИМОЕ
- rain_fall_particles.gdshader — падение дождевых частиц с ветром.
- snowfall_particles.gdshader — снег с боковым дрейфом и колебанием.
- hailstone_particles.gdshader — град с ускорением и условным отскоком от локальной плоскости Y=0.
- rain_streak_billboard.gdshader — анимированный материал дождевых полос.
- aircraft_ice_accumulation.gdshader — наледь на поверхностях самолёта по маске.
- windshield_condensation_droplets.gdshader — материал капель/искажений на стекле.
- runway_snow_slush_pbr.gdshader — снег и слякоть на покрытии.
- frosted_cockpit_glass.gdshader — иней на стекле кабины.

ПОДКЛЮЧЕНИЕ
1. Первые три файла — ParticleProcess shaders для GPUParticles3D. Назначайте их
   в process_material как ShaderMaterial. Укажите draw_pass_1 (например QuadMesh
   или SphereMesh) и отдельный Spatial ShaderMaterial для отображения частиц.
2. Для hailstone_particles плоскость столкновения задана упрощённо как локальная
   Y=0. Для реального столкновения с геометрией используйте particle collision nodes
   и настройку системы частиц в сцене.
3. rain_streak_billboard назначайте на вертикальные billboard-квадраты/ленты.
   Нужна streak_texture с прозрачным фоном.
4. aircraft_ice_accumulation требует базовую albedo, маску наледи и normal map.
   Маску наледи формируйте по зонам крыла, кромкам, воздухозаборникам и другим
   поверхностям — шейдер сам не определяет температуру и физическое обледенение.
5. windshield_condensation_droplets — эффект на отдельной геометрии/слое стекла.
   Для настоящего преломления изображения камеры понадобится корректный экранный
   sampler/доступ к viewport texture и отдельная настройка материала.
6. runway_snow_slush использует snow_mask и slush_noise; это визуальная маска,
   а не симуляция накопления снега или сцепления колёс.
7. frosted_cockpit_glass — отдельный материал/слой. Подстройте frost_coverage
   и frost_pattern под UV конкретного остекления.

ОГРАНИЧЕНИЯ И ПРОИЗВОДИТЕЛЬНОСТЬ
- Particle shaders работают с GPUParticles2D/3D; для отображения частиц нужен
  обычный CanvasItem/Spatial материал и draw pass.
- Для Android уменьшайте количество частиц, lifetime, размер текстур и число
  одновременно активных погодных систем. Для дождя лучше использовать локальные
  зоны вокруг камеры, а не заливать весь мир частицами.
- Эффекты не моделируют аэродинамику капель, реальную фазовую физику льда,
  температуру поверхности, сцепление шин или метеорологию.
- Шейдеры подготовлены с учётом документации, но не проверены компиляцией
  внутри вашего проекта. Проверьте в установленной версии Godot и выбранном
  рендерере до массового применения.

ДОКУМЕНТАЦИЯ
https://docs.godotengine.org/en/4.4/tutorials/shaders/shader_reference/particle_shader.html
https://docs.godotengine.org/en/stable/classes/class_gpuparticles3d.html
https://docs.godotengine.org/en/4.3/tutorials/shaders/shader_reference/spatial_shader.html
