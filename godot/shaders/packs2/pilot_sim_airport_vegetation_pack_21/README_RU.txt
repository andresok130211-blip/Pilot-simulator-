КОМПЛЕКТ №21 — РАСТИТЕЛЬНОСТЬ АЭРОПОРТА
Godot 4 Spatial Shaders | PC + Android

СОДЕРЖИМОЕ
- airport_grass_blade_wind.gdshader — покачивание отдельных травинок.
- grass_field_color_variation.gdshader — вариации оттенка травяного поля.
- bush_leaf_cluster_pbr.gdshader — PBR-листва кустарников с alpha cutout.
- tree_bark_pbr.gdshader — PBR-кора.
- tree_foliage_wind.gdshader — движение листвы деревьев и backlight.
- dry_grass_edge_wear.gdshader — сухая трава и цветовые пятна у покрытия.
- airport_ground_vegetation_blend.gdshader — смешивание почвы и травы по vertex color.
- wind_bent_reeds.gdshader — колышущиеся камыши/высокая трава.

ПОДКЛЮЧЕНИЕ
1. Скопируйте .gdshader в проект Godot.
2. Создайте ShaderMaterial и назначьте соответствующий Shader.
3. Передайте текстуры через Inspector в uniforms.
4. Для ветра задайте UV.y как маску высоты (0 у основания, 1 на верхушке).
   Для tree_foliage_wind используйте COLOR.r как маску подвижности ветвей/листьев.
5. Для airport_ground_vegetation_blend задайте COLOR.r как маску:
   0 = почва, 1 = трава.

ВАЖНО
- Шейдеры меняют материал и уже существующие вершины; они НЕ создают геометрию травы,
  кустов или деревьев. Нужны mesh/модели, достаточная плотность вершин, текстуры,
  MultiMeshInstance3D/инстансинг и настройка LOD.
- Для alpha cutout используйте подготовленную альфа-текстуру. Порог alpha_cutoff
  подбирайте под конкретную листву.
- Ветровая деформация заметна только на геометрии с достаточным количеством вершин.
  Для дерева раскрасьте COLOR.r по маске ветвей; для травы — UV.y.
- Для Android уменьшайте плотность MultiMesh, дальность прорисовки, размер текстур
  и количество слоёв листвы. Используйте более простые варианты материалов.
- На аэродроме не размещайте высокую растительность в зонах безопасности ВПП/РД;
  держите деревья и кусты за пределами эксплуатационных зон.
- Параметры — стартовые, их нужно подстроить под масштаб сцены, ветер и текстуры.
- Эти файлы подготовлены с учётом документации, но не проверены компиляцией
  внутри вашего проекта. Перед массовым применением проверьте каждый ShaderMaterial.

ИСТОЧНИКИ ДОКУМЕНТАЦИИ
https://docs.godotengine.org/en/latest/tutorials/shaders/making_trees.html
https://docs.godotengine.org/en/latest/tutorials/shaders/shader_reference/spatial_shader.html
https://docs.godotengine.org/en/4.4/tutorials/shaders/shader_reference/spatial_shader.html
