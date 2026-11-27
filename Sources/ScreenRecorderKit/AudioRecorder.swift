//
//  AudioRecorder.swift
//  ScreenRecorderKit
//
//  Created by Александр Алгашев on 27.11.2026.
//

import AVFoundation
import MediaToolbox
import OSLog

/**
 Рекордер звука видеоплеера.

 Подключает `MTAudioProcessingTap` к звуковым дорожкам
 текущего айтема плеера через `AVMutableAudioMix`: тап копирует
 проходящие звуковые сэмплы в очередь, откуда они
 дорисовываются в звуковую дорожку видеофайла.
 */
final class AudioRecorder {
    /**
     Плеер, звук текущего айтема которого подмешивается в запись.
     */
    weak var player: AVPlayer?

    /**
     Хранилище аудиотапа с форматом и очередью сэмплов.
     */
    private let storage = AudioTapStorage()
    /**
     Звуковой вход писателя для записи звука видео.
     */
    private var audioInput: AVAssetWriterInput?
    /**
     Аудиотап обработки звука айтема плеера.
     */
    private var tap: MTAudioProcessingTap?
    /**
     Уже записанные ошибки установки: каждая причина
     пишется один раз — установка повторяется каждый кадр.
     */
    private var loggedErrors = Set<String>()
    /**
     Число сэмплов, принятых звуковым входом писателя за запись.
     */
    private var appendedCount = 0

    /**
     Создаёт звуковой вход писателя и подключает тап к айтему плеера.
     - Returns: Звуковой вход для `AVAssetWriter` или nil без плеера.
     */
    func makeInput() -> AVAssetWriterInput? {
        guard let item = self.player?.currentItem else {
            Logger.recorder?.debug("makeInput: нет текущего айтема плеера")
            return nil
        }

        self.storage.offset = item.currentTime()
        self.loggedErrors.removeAll()
        self.appendedCount = 0
        _ = self.storage.takeStatistics()
        self.installTap(on: item)
        let audioInput = AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 2,
                AVSampleRateKey: 44_100.0,
                AVEncoderBitRateKey: 128_000
            ]
        )
        audioInput.expectsMediaDataInRealTime = true
        self.audioInput = audioInput
        self.storage.isRecording = true
        return audioInput
    }
    /**
     Сбрасывает состояние звукового входа после остановки записи.
     */
    func reset() {
        self.storage.isRecording = false
        let statistics = self.storage.takeStatistics()
        Logger.recorder?.info(
            "Аудио: тап установлен \(self.tap != nil, privacy: .public), process вызван \(statistics.calls, privacy: .public), в очередь \(statistics.enqueued, privacy: .public), записано \(self.appendedCount, privacy: .public)"
        )
        self.audioInput = nil
    }
    /**
     Дорисовывает звуковые сэмплы плеера в звуковую дорожку видео.

     Накопленные тапом сэмплы вытягиваются из очереди
     и прикладываются к звуковому входу писателя.
     */
    func drain() {
        guard let audioInput = self.audioInput else { return }
        // Установка тапа повторяется, пока он не встанет:
        // у неготового айтема дорожки появляются позже
        if self.tap == nil, let item = self.player?.currentItem {
            self.installTap(on: item)
        }
        for sample in self.storage.dequeueAll() {
            guard audioInput.isReadyForMoreMediaData else {
                self.logOnce("notReady", detail: "звуковой вход не готов принять сэмпл")
                break
            }
            if audioInput.append(sample) {
                self.appendedCount += 1
            } else {
                self.logOnce("append", detail: "писатель отклонил сэмпл")
            }
        }
    }

    /**
     Подключает аудиотап к звуковым дорожкам айтема плеера.

     Тап встраивается в цепочку звука через `AVMutableAudioMix`:
     звук продолжает воспроизводиться, а копия сэмплов
     уходит в очередь записи.
     - Parameter item: Айтем плеера для подключения тапа.
     */
    private func installTap(on item: AVPlayerItem) {
        let audioTracks = item.tracks
            .compactMap { $0.assetTrack }
            .filter { $0.mediaType == .audio }
        guard !audioTracks.isEmpty else {
            self.logOnce(
                "noAudioTracks",
                detail: "у айтема нет звуковых дорожек"
            )
            return
        }

        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: Unmanaged.passRetained(self.storage).toOpaque(),
            init: { _, clientInfo, tapStorageOut in
                tapStorageOut.pointee = clientInfo
            },
            finalize: { tap in
                Unmanaged<AudioTapStorage>
                    .fromOpaque(MTAudioProcessingTapGetStorage(tap))
                    .release()
            },
            prepare: { tap, _, processingFormat in
                let storage = Unmanaged<AudioTapStorage>
                    .fromOpaque(MTAudioProcessingTapGetStorage(tap))
                    .takeUnretainedValue()
                var description: CMAudioFormatDescription?
                CMAudioFormatDescriptionCreate(
                    allocator: nil,
                    asbd: processingFormat,
                    layoutSize: 0,
                    layout: nil,
                    magicCookieSize: 0,
                    magicCookie: nil,
                    extensions: nil,
                    formatDescriptionOut: &description
                )
                storage.formatDescription = description
            },
            unprepare: { tap in
                Unmanaged<AudioTapStorage>
                    .fromOpaque(MTAudioProcessingTapGetStorage(tap))
                    .takeUnretainedValue()
                    .formatDescription = nil
            },
            process: { tap, numberFrames, _, bufferList, numberFramesOut, flagsOut in
                Unmanaged<AudioTapStorage>
                    .fromOpaque(MTAudioProcessingTapGetStorage(tap))
                    .takeUnretainedValue()
                    .process(
                        tap: tap,
                        numberFrames: numberFrames,
                        bufferList: bufferList,
                        numberFramesOut: numberFramesOut,
                        flagsOut: flagsOut
                    )
            }
        )
        var tap: MTAudioProcessingTap?
        let status = MTAudioProcessingTapCreate(
            nil,
            &callbacks,
            kMTAudioProcessingTapCreationFlag_PostEffects,
            &tap
        )
        guard status == noErr, let tap else {
            self.logOnce("create", detail: "тап не создан, статус \(status)")
            return
        }

        let mix = AVMutableAudioMix()
        mix.inputParameters = audioTracks.map { track in
            let parameters = AVMutableAudioMixInputParameters(track: track)
            parameters.audioTapProcessor = tap
            return parameters
        }
        item.audioMix = mix
        self.tap = tap
    }
    /**
     Пишет ошибку установки в лог один раз на причину.
     - Parameter reason: Короткий идентификатор причины ошибки.
     - Parameter detail: Детали ошибки.
     */
    private func logOnce(_ reason: String, detail: String) {
        guard self.loggedErrors.insert(reason).inserted else { return }
        Logger.recorder?.error(
            "installTap \(reason, privacy: .public): \(detail, privacy: .public)"
        )
    }


}
