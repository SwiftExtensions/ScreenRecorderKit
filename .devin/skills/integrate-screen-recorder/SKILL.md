---
name: integrate-screen-recorder
description: Интеграция ScreenRecorderKit в iOS-приложение — подключение пакета, ключи Info.plist, API записи и сохранения
argument-hint: "[путь к проекту приложения]"
allowed-tools:
  - read
  - edit
  - grep
  - glob
  - exec
---

# Интеграция ScreenRecorderKit в iOS-приложение

`ScreenRecorderKit` пишет экран собственного приложения в видеофайл —
рендерит иерархию view через `CADisplayLink` + `AVAssetWriter`,
без системного диалога согласия ReplayKit. Запись можно запускать
автоматически по сигналу из приложения.

Актуальное API смотри в `Sources/ScreenRecorderKit/ScreenRecorder.swift`
и `README.md` репозитория библиотеки.

## 1. Подключение пакета

- SwiftPM: добавить `ScreenRecorderKit` как локальный пакет
  (File → Add Package Dependencies → Add Local) или по git-URL,
  линкануть продукт `ScreenRecorderKit` к таргету приложения.
- Платформа приложения: iOS 15.0+.
- Проверка: `import ScreenRecorderKit` в любом файле компилируется.

## 2. Info.plist приложения

Обязательные ключи — без них приложение крашится TCC при обращении к галерее:

- `NSPhotoLibraryAddUsageDescription` — сохранение записей в галерею
- `NSPhotoLibraryUsageDescription` — чтение сохранённых записей;
  нужен для `PHAsset.fetchAssets` / `requestPlayerItem` (предпросмотр)

## 3. Публичный API

```swift
import ScreenRecorderKit

let recorder = ScreenRecorder()

// Опционально: подробное логирование в os.Logger (по умолчанию выключено)
ScreenRecorder.verbose()

// Опционально: запрос доступа к фотогалерее заранее,
// чтобы диалог не выпадал в момент сохранения
ScreenRecorder.requestPhotoAccess()

// Опционально: подмешивание кадров и звука плеера в запись —
// кадр AVPlayerItem рисуется в прямоугольник playerView
// (UIView или класс на AVPlayerLayer), звук айтема пишется
// в звуковую дорожку. Назначаются только вместе
recorder.player = player
recorder.playerView = playerView

// Запись — разрешений не требует
recorder.startRecording { error in }

// Стоп — файл видео во временной директории
recorder.stopRecording { result in
    // result: Result<URL, Error>
}

// Отложенный стоп
recorder.stopRecording(after: 5.0) { result in }

// Сохранение в галерею — доступ к фото запрашивается здесь,
// если не был запрошен заранее
recorder.saveToPhotoLibrary(url) { result in
    // result: Result<PHAsset?, Error>
}
```

## 4. Тонкие места — обязательно учесть

- `stopRecording` возвращает временный файл: приложение само решает —
  сохранить в галерею или удалить.
- `saveToPhotoLibrary` возвращает `PHAsset?`: при доступе «только добавление»
  asset `nil` (видео сохранено, но читать галерею нельзя).
  Фолбэк UX: «Открыть Фото» через `photos-redirect://` — запись
  будет последней в «Недавних».
- Предпросмотр asset в приложении:
  `PHCachingImageManager().requestPlayerItem(forVideo:)` +
  `AVPlayerViewController`.
- Ошибки `ScreenRecorderError`: `.photoAccessDenied` (предложить переход
  в настройки `UIApplication.openSettingsURLString`), `.recorderUnavailable`
  (нет окна для захвата).
- Ограничения записи: только иерархия view — камера, карты и
  DRM-контент в кадр не попадают; в фоне запись на паузе.
- Связка `player`/`playerView` одна — несколько плееров записать нельзя.
  `playerView` ведёт себя как чёрный прямоугольник в иерархии view,
  кадр видео дорисовывается в его bounds поверх рендера окна;
  сабвью внутри `playerView` (контролы, метки) дорисовываются поверх кадра.
- Звук плеера пишется только для файловых медиа (mp4, mov, HLS-файлы локально):
  тап идёт через `AVMutableAudioMix`, а он не поддерживает HLS-потоки —
  система молча его игнорирует (поддержка для HLS есть только в iOS 26).
  При записи существующий `item.audioMix` перезаписывается — если приложение
  само задаёт микс (громкость, эквалайзер), предупредить.
- Отладка отсутствующего звука: с `ScreenRecorder.verbose()` при остановке
  пишется сводка `Аудио: тап установлен …, process вызван …, записано …` —
  `process вызван 0` означает игнор `audioMix` (HLS) либо айтем без звука.

## 5. Чек-лист интеграции

1. Пакет линканут, `import ScreenRecorderKit` компилируется.
2. Оба ключа в `Info.plist`.
3. `requestPhotoAccess()` вызван заранее (AppDelegate / viewDidLoad)
   или сознательно оставлен в точке сохранения.
4. UI: старт → `startRecording`, стоп → `stopRecording` → `Result<URL, Error>`.
5. После стопа: вопрос «сохранить?» → `saveToPhotoLibrary` →
   предпросмотр asset или `photos-redirect://`.
6. Если есть плеер: `player`/`playerView` назначены до старта записи,
   и приложение не выставляет свой `item.audioMix`.
7. Прогон на устройстве: запись → стоп → файл → сохранение →
   видео появилось в галерее; у файлового видео в записи есть звук.

Образец интеграции — `ScreenRecorderDemo` в репозитории библиотеки.
