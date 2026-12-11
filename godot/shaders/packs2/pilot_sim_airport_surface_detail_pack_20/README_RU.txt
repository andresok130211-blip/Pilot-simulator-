PILOT SIM — AIRPORT SURFACE MICRODETAIL PACK 20
Godot 4 spatial shaders | Desktop + Android

Интернет-источники, использованные при подготовке:
- Godot 4.4 Spatial Shader reference:
  https://docs.godotengine.org/en/4.4/tutorials/shaders/shader_reference/spatial_shader.html
- Godot renderer feature comparison:
  https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html
- Godot PBR feature list (roughness/metallic, ORM, normal mapping, parallax):
  https://docs.godotengine.org/en/latest/about/list_of_features.html

Содержимое:
1. runway_micro_aggregate_pbr.gdshader — мелкозернистый асфальт ВПП.
2. apron_concrete_expansion_joints.gdshader — швы бетонных плит перрона.
3. runway_grooved_pavement.gdshader — процедурная имитация поперечных/продольных канавок.
4. runway_marking_worn_paint.gdshader — изношенная краска разметки по маске.
5. taxiway_rubber_tire_deposits.gdshader — резиновые следы колёс.
6. apron_oil_fuel_spill.gdshader — масляные/топливные пятна с глянцем.
7. airport_drainage_grate.gdshader — металлическая решётка водоотвода.
8. deicing_pad_residue_pbr.gdshader — остатки противообледенительной жидкости на бетоне.

Технические примечания:
- Материалы используют стандартный spatial shader pipeline Godot 4 и PBR-параметры ALBEDO, NORMAL_MAP, ROUGHNESS и METALLIC.
- Для большинства шейдеров нужны собственные карты масок и PBR-текстуры; назначайте их в ShaderMaterial.
- Швы, канавки и решётка — визуальная процедурная детализация, не реальная геометрия.
- Для Android выбирайте умеренные UV scale и разрешения текстур; избегайте чрезмерно плотных процедурных узоров.
- Эти файлы подготовлены по документации, но не компилировались и не тестировались в вашем проекте.
- Godot Mobile и Compatibility имеют отличия от Forward+; SSR и volumetric fog не следует считать доступными на всех рендерах.
