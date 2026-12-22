PILOT SIM — COCKPIT REALISM PACK 18
Godot 4 spatial shaders | Desktop + Android

Содержимое:
1. cockpit_glass_reflection_layer.gdshader — слой бликов/отражений на стекле кабины.
2. cockpit_display_glass_coating.gdshader — покрытие стекла дисплея, лёгкие разводы.
3. mfd_screen_emission_crt.gdshader — эмиссия MFD с тонкими scanlines и пиксельной сеткой.
4. instrument_backlight_soft.gdshader — мягкая подсветка приборных масок.
5. cockpit_worn_plastic_pbr.gdshader — пластик панели с износом.
6. cockpit_anodized_switch_metal.gdshader — анодированный металл переключателей и гравировка.
7. cockpit_fingerprint_smudges.gdshader — отпечатки/разводы на поверхности.
8. cockpit_canopy_condensation_film.gdshader — слой конденсата на фонаре кабины.

ВАЖНО:
- Это исходники Godot 4; они не компилировались в проекте.
- Для большинства материалов нужны собственные texture maps и корректная UV-развёртка.
- Стеклянные слои могут требовать настройки порядка прозрачности и сортировки.
- MFD shader ожидает готовую текстуру экрана; сам не создаёт авионику/данные.
- Для Android уменьшите scanline_density, разрешение текстур и количество прозрачных слоёв.
- Некоторые эффекты являются художественной аппроксимацией, а не физически точной оптикой.
