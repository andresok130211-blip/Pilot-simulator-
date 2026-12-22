КОМПЛЕКТ №22 — ПЫЛЬ, ГРЯЗЬ, ПЕСОК И СЛЕДЫ ШИН
Godot 4 | PC + Android

СОДЕРЖИМОЕ
1. runway_dust_particles.gdshader — частицы пыли с ветровым переносом.
2. tire_kickup_particles.gdshader — выброс пыли/грязи от колёс.
3. jet_blast_ground_dust_particles.gdshader — пыль от струи реактивного двигателя.
4. sand_drift_particles.gdshader — низовой перенос песка ветром.
5. dust_cloud_billboard.gdshader — полупрозрачный материал облака пыли.
6. runway_tire_rubber_marks.gdshader — резиновые следы на покрытии.
7. mud_splatter_decal.gdshader — брызги грязи по альфа-маске.
8. gravel_sand_ground_pbr.gdshader — PBR-поверхность песка/гравия.
9. oil_dirt_stain_decal.gdshader — масляные и грязевые пятна.

ПРИМЕНЕНИЕ
- Первые четыре файла имеют тип shader_type particles. Назначайте их в
  ParticleProcessMaterial через ShaderMaterial для GPUParticles3D.
- Для видимого результата GPUParticles3D нужны Draw Pass mesh (например QuadMesh)
  и материал Spatial на этом mesh. Для пыли используйте dust_cloud_billboard.gdshader.
- Декали следов и пятен размещайте над поверхностью без z-fighting; используйте
  отдельные плоскости/Decal-ноды и подходящие альфа-текстуры.
- Для rubber marks задайте UV так, чтобы направление следов совпадало с движением самолёта.
- Материал gravel_sand_ground_pbr требует albedo, normal и roughness текстуры.

ВАЖНО
- Particle shader управляет движением частиц, а Spatial shader отвечает за их вид.
  Это разные материалы/этапы; один файл не заменяет всю систему GPUParticles3D.
- Частицы не создают следы автоматически на земле: для постоянных следов нужны Decal,
  изменяемая текстура или отдельная геометрия.
- Для Android снижайте amount, lifetime, размер частиц и число одновременно активных
  систем; используйте простую Quad-геометрию и небольшие текстуры.
- Эффекты струи двигателя должны использоваться осторожно: реальные пыль и debris
  зависят от типа покрытия, тяги, расстояния и направления потока.
- Файлы подготовлены с учётом документации Godot 4, но не проверены компиляцией
  внутри вашего проекта. Проверьте particle shader и spatial shader в редакторе
  вашей версии Godot до интеграции.

ДОКУМЕНТАЦИЯ
https://docs.godotengine.org/en/4.4/tutorials/shaders/shader_reference/particle_shader.html
https://docs.godotengine.org/en/4.4/tutorials/shaders/shader_reference/spatial_shader.html
