# Changelog

Все значимые изменения проекта документируются в этом файле.

Формат основан на [Keep a Changelog](https://keepachangelog.com/ru/1.1.0/),
версионирование — [Semantic Versioning](https://semver.org/lang/ru/).

## [0.1.0] — предстоящий релиз

### Добавлено

- Запись экрана приложения в видеофайл без системного диалога согласия —
  захват иерархии view через `CADisplayLink` и `AVAssetWriter`
- `ScreenRecorder.startRecording` — запуск записи по сигналу из приложения
- `ScreenRecorder.stopRecording` — остановка записи с возвратом `Result<URL, Error>`
- `ScreenRecorder.stopRecording(after:)` — отложенная остановка записи
- `ScreenRecorder.saveToPhotoLibrary` — сохранение файла в фотогалерею
  с возвратом `Result<PHAsset?, Error>`
- `ScreenRecorder.requestPhotoAccess` — заблаговременный запрос
  доступа к фотогалерее
- `ScreenRecorder.verbose()` — включение подробного логирования
  через `os.Logger`, по умолчанию выключено
- Ошибки `ScreenRecorderError`: `photoAccessDenied`, `recorderUnavailable`
  с локализованными описаниями
- Демо-приложение `ScreenRecorderDemo`: индикатор записи со счётчиком,
  выбор сохранения в галерею, предпросмотр записанного видео
