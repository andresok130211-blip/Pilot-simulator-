# Политика конфиденциальности / Privacy Policy — Pilot Sim 3D

**Кратко:** игра не требует регистрации, не показывает рекламу, не содержит встроенных покупок и не собирает личные данные.

## Что хранится на устройстве
Прогресс, настройки и кэш карт (спутниковые плитки, дороги, здания) сохраняются только в памяти приложения и удаляются вместе с ним.

## Какие данные уходят в сеть
- **Карты и местность.** Для отрисовки местности игра запрашивает плитки снимков (EOX Sentinel-2 cloudless, `tiles.maps.eox.at`) и данные OpenStreetMap (`overpass-api.de`). В запросах передаются только координаты области; ваш IP-адрес виден этим сервисам, как при любом обращении в интернет.
- **Погода.** Для реальных METAR игра обращается к `aviationweather.gov` (код аэропорта).
- **Отзыв (только если вы сами нажали «Отправить»).** В сообщение попадают текст отзыва и отчёт о работе: модель устройства, версия Android, видеодрайвер, разрешение экрана, FPS, объём памяти, события полёта и ошибки движка. Имя, почта, номер телефона, рекламные идентификаторы и местоположение не собираются. Отправка идёт в Telegram-бота разработчика или через GitHub Issues (публичная страница).
- **Проверка обновлений (только во внутренних тестовых сборках).** Запрос к GitHub Releases за номером сборки. В сборке для магазина отключена.

## Разрешения Android
Только `INTERNET`.

## Дети
Игра не направлена на сбор данных о детях и не требует никаких данных.

## Контакт
Вопросы и запросы на удаление отзыва: https://github.com/andresok130211-blip/Pilot-simulator-/issues

---

**Summary (English):** Pilot Sim 3D has no accounts, ads or in-app purchases and collects no personal data. It downloads map tiles (EOX, OpenStreetMap/Overpass) and METAR weather (aviationweather.gov). Feedback is sent only when you tap “Send” and contains your text plus device model, GPU, FPS, memory and engine errors. The only Android permission is INTERNET.
