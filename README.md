# Nothing Sound

Нативный музыкальный сервис для iPhone в стиле Nothing UI: SwiftUI,
iOS 17+, портрет, без внешних зависимостей. Bundle ID
`com.tima.nothingsound`, версия 1.1.0 (2). **Работает без API-ключей**
сразу после установки.

Это своё приложение с нуля, а не модификация чужого SoundCloud IPA.
Никаких внутренних API (`api-v2`), скрапинга `client_id` из сайта и чужих
ключей в коде нет.

## Что умеет

**Без ключей** (главный сценарий, сразу после установки):

- **Каталог · полные треки** — открытый каталог Audius (публичный API
  для сторонних приложений, ключи не нужны, только
  `app_name=NothingSound`): тренды и жанры Electronic / Hip-Hop / Lo-Fi /
  Pop / Rock / House на главной, поиск, полные треки стримятся в плеер.
  Несколько хостов Audius с failover по кругу; сервис бывает медленным,
  поэтому есть экран загрузки в точечном стиле и кнопка «Повторить».
- **Хиты · 30 сек** — чарт и поиск Deezer, честно подписано: это превью
  по 30 секунд (бейдж «30 СЕК» на карточках). Грузится быстро, поэтому
  музыка есть, даже если каталог тормозит.
- **SoundCloud по ссылке** — вставь ссылку вида
  `soundcloud.com/артист/трек`, трек откроется в официальном
  embed-плеере SoundCloud (`w.soundcloud.com/player`) в приложении.
- **Плеер** — очередь из текущего списка, следующий/предыдущий, шаффл,
  повтор (выкл/очередь/один), перемотка по waveform-полоскам, мини-плеер
  и полноэкранный с точечным кольцом прогресса, фоновое воспроизведение
  и управление с экрана блокировки.
- **Локальная библиотека** — избранное, история и свои плейлисты для
  треков всех источников (JSON в Documents, переживает обновление
  с 1.0.0).
- Тёмная/светлая тема Nothing UI: чёрный/белый + красный акцент,
  точечная матрица, моноширинные подписи капсом.

**Необязательно, со своими ключами SoundCloud API** (Настройки, внизу,
хранятся в Keychain): поиск треков/артистов/плейлистов внутри SoundCloud
и жанровые подборки через официальный API.

## Про ключи API — честно

Ключи не нужны для каталога, хитов и ссылок. Они нужны только для
поиска внутри SoundCloud через его официальный API
`https://api.soundcloud.com` с OAuth (Client Credentials flow:
`POST https://secure.soundcloud.com/oauth/token`). Для этого нужны
**собственные** Client ID и Client Secret: регистрация приложения на
[soundcloud.com/you/apps](https://soundcloud.com/you/apps) — сейчас это
доступно на тарифе Artist Pro. Ключи вводятся в приложении
(Настройки → SoundCloud API), проверяются кнопкой «Сохранить и проверить»
и хранятся только в Keychain на телефоне. В репозитории ключей нет и быть
не должно.

## Как собрать

Локально на Mac или в GitHub Actions (macos-15-intel):

```sh
brew install xcodegen   # если ещё нет
./build-ipa.sh
```

Скрипт декодирует иконку из `AssetsB64/AppIcon.png.b64`, генерирует
AppIcon, собирает Release/iphoneos без подписи, ставит ad-hoc подпись
(как в рабочих сборках Expressive Keys / Nothing Clock), проверяет её и
упаковывает `NothingSound-v1.0.0.ipa` (имя файла и тег релиза намеренно
не меняются: Build.yml захардкожен на них, новая версия перезаливается
поверх; внутри приложения версия 1.1.0). Ставить тем же способом, что
остальные IPA.

### Workflow для GitHub Actions

Файл `.github/workflows/Build.yml` добавляется вручную в репозитории
(интеграция не может создавать workflow-файлы):

```yaml
name: Build IPA

on:
  push:
    branches: [main]
  workflow_dispatch:

permissions:
  contents: write

jobs:
  build:
    runs-on: macos-15-intel
    steps:
      - uses: actions/checkout@v4
      - name: Install XcodeGen
        run: brew install xcodegen
      - name: Build IPA
        run: |
          chmod +x build-ipa.sh
          ./build-ipa.sh
      - name: Publish release
        env:
          GH_TOKEN: ${{ github.token }}
        run: |
          gh release create "v1.0.0" NothingSound-v1.0.0.ipa \
            --title "Nothing Sound v1.0.0" \
            --notes "Nothing Sound 1.0.0 (com.tima.nothingsound), ad-hoc signed IPA." \
            || gh release upload "v1.0.0" NothingSound-v1.0.0.ipa --clobber
```

## Структура

```
project.yml                  XcodeGen: один target NothingSound, iOS 17,
                             UIBackgroundModes audio
build-ipa.sh                 иконка + сборка + ad-hoc подпись + IPA
AppIcon.png                  иконка 1024x1024 (точечное кольцо + красный play)
AssetsB64/AppIcon.png.b64    та же иконка в base64 (текст для репозитория)
NothingSound/
  NothingSoundApp.swift      @main, табы, мини-плеер, шиты плеера/embed
  Theme.swift                тема Nothing, точечный шрифт A-Z, глиф-кольцо
  Models.swift               трек всех источников (каталог/Deezer/SoundCloud),
                             локальная библиотека, Keychain, форматирование
  CatalogAPI.swift           без ключей: Audius (полные треки, failover хостов)
                             и Deezer (превью 30 сек, свежий URL при игре)
  SoundCloudAPI.swift        официальный API: OAuth client credentials,
                             поиск/жанры/resolve/стримы, ошибки по-русски
  PlayerManager.swift        AVPlayer, очередь/шаффл/повтор, Now Playing,
                             remote commands, фоновая сессия
  Components.swift           строка трека, карточки, embed-плеер по ссылке,
                             шиты артиста/плейлиста/добавления в плейлист
  HomeView.swift             главная: каталог/хиты/SoundCloud, жанры, история
  SearchView.swift           поиск по каталогу/хитам/SoundCloud с дебаунсом
  LibraryView.swift          избранное, свои плейлисты, история
  SettingsView.swift         тема, о приложении, ключи API (необязательно)
  PlayerViews.swift          мини-плеер и полноэкранный плеер с waveform
```
