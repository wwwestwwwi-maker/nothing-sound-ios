# Nothing Sound

Нативный музыкальный клиент для iPhone в стиле Nothing UI поверх
**официального** SoundCloud API: SwiftUI, iOS 17+, портрет, без внешних
зависимостей. Bundle ID `com.tima.nothingsound`, версия 1.0.0 (1).

Это своё приложение с нуля, а не модификация чужого SoundCloud IPA.
Никаких внутренних API (`api-v2`), скрапинга `client_id` из сайта и чужих
ключей в коде нет.

## Что умеет

**Без ключей API** (сразу после установки):

- **Слушать по ссылке** — вставь ссылку вида `soundcloud.com/артист/трек`,
  трек откроется в официальном embed-плеере SoundCloud
  (`w.soundcloud.com/player`) прямо в приложении.
- **Локальная библиотека** — избранное, история и свои плейлисты
  (создание, переименование, удаление). Метаданные треков хранятся в JSON
  в Documents и переживают перезапуск.

**С ключами API** (вводятся в Настройках, хранятся в Keychain):

- **Главная** — подборки по жанрам: Electronic, Hip-Hop, Lo-Fi, Pop, Rock,
  House (запросы `GET /tracks?genres=…&access=playable`).
- **Поиск** с дебаунсом: треки, артисты, плейлисты
  (`GET /tracks`, `/users`, `/playlists`), у артиста — его треки,
  у плейлиста — его состав.
- **Плеер** — стрим через `GET /tracks/{urn}/streams` в AVPlayer:
  очередь из текущего списка, следующий/предыдущий, шаффл, повтор
  (выкл/очередь/один), перемотка по waveform-полоскам, мини-плеер над
  таб-баром и полноэкранный плеер с точечным кольцом прогресса.
- **Фоновое воспроизведение** (`UIBackgroundModes: audio`,
  `AVAudioSession .playback`), Now Playing на экране блокировки и в
  Dynamic Island, управление с гарнитуры/экрана блокировки
  (play/pause/next/prev/seek).
- Лайк (локально), добавить в свой плейлист, открыть оригинал на
  SoundCloud, поделиться ссылкой.
- Тёмная/светлая тема Nothing UI: чёрный/белый + красный акцент,
  точечная матрица, моноширинные подписи капсом.

Ошибки API показываются по-русски: 401 — ключи отклонены, 429 — слишком
много запросов, трек без стрима — честное сообщение с предложением открыть
оригинал.

## Про ключи API — честно

Поиск и стримы внутри приложения работают только через официальный API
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
упаковывает `NothingSound-v1.0.0.ipa`. Ставить тем же способом, что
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
  Models.swift               SCTrack/SCUser/SCPlaylist, локальная библиотека
                             (JSON в Documents), Keychain, форматирование
  SoundCloudAPI.swift        официальный API: OAuth client credentials,
                             поиск/жанры/resolve/стримы, ошибки по-русски
  PlayerManager.swift        AVPlayer, очередь/шаффл/повтор, Now Playing,
                             remote commands, фоновая сессия
  Components.swift           строка трека, карточки, embed-плеер по ссылке,
                             шиты артиста/плейлиста/добавления в плейлист
  HomeView.swift             главная: ссылка, жанровые подборки, история
  SearchView.swift           поиск треков/артистов/плейлистов с дебаунсом
  LibraryView.swift          избранное, свои плейлисты, история
  SettingsView.swift         ключи API (Keychain), тема, о приложении
  PlayerViews.swift          мини-плеер и полноэкранный плеер с waveform
```
