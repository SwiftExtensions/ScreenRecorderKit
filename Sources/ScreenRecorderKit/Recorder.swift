//
//  Recorder.swift
//  ScreenRecorderKit
//
//  Created by Александр Алгашев on 27.11.2026.
//

import AVFoundation
import OSLog
import UIKit

/**
 Рекордер экрана приложения.

 Координирует запись видеофайла: на каждый кадр `CADisplayLink`
 рендерит иерархию view окна (`ViewRecorder`), дорисовывает
 кадры видеоплеера (`VideoRecorder`) и звуковые сэмплы
 (`AudioRecorder`) и отдаёт результат `AVAssetWriter`.

 Системное согласие на запись экрана не требуется —
 захватывается рендер собственного приложения,
 поэтому запись можно начинать автоматически по сигналу.

 Ограничение: камера и защищённый контент не захватываются.
 */
final class Recorder: NSObject {
    /**
     Плеер, кадры и звук текущего айтема которого
     подмешиваются в запись.
     */
    weak var player: AVPlayer? {
        get { self.videoRecorder.player }
        set {
            self.videoRecorder.player = newValue
            self.audioRecorder.player = newValue
        }
    }
    /**
     Представление плеера: его прямоугольник на экране
     заполняется кадром видео.
     */
    weak var playerView: UIView? {
        get { self.videoRecorder.playerView }
        set { self.videoRecorder.playerView = newValue }
    }

    /**
     Рекордер иерархии view окна приложения.
     */
    private let viewRecorder = ViewRecorder()
    /**
     Рекордер кадров видеоплеера.
     */
    private let videoRecorder = VideoRecorder()
    /**
     Рекордер звука видеоплеера.
     */
    private let audioRecorder = AudioRecorder()
    /**
     Писатель видеофайла.
     */
    private var writer: AVAssetWriter?
    /**
     Адаптер пиксель-буферов видеовхода писателя.
     */
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    /**
     Связка с обновлением экрана для захвата кадров.
     */
    private var displayLink: CADisplayLink?
    /**
     Метка первого захваченного кадра для отсчёта времени видео.
     */
    private var startTimestamp: CFTimeInterval = 0.0
    /**
     URL выходного видеофайла.
     */
    private var outputURL: URL?
    /**
     Размер кадра видео в пикселях.
     */
    private var frameSize = CGSize.zero
    /**
     Масштаб экрана для перевода points в пиксели.
     */
    private var scale: CGFloat = 1.0

    /**
     Признак выполнения записи экрана.
     */
    var isRecording: Bool {
        self.writer != nil
    }

    /**
     Запускает запись экрана приложения.
     - Parameter completion: Вызывается после фактического старта записи или с ошибкой.
     */
    func startRecording(completion: ((Error?) -> Void)? = nil) {
        guard let window = self.viewRecorder.recordWindow else {
            completion.receive(ScreenRecorderError.recorderUnavailable)
            return
        }

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScreenRecording-\(UUID().uuidString).mp4")
        do {
            try self.startWriter(window: window, output: outputURL)
            completion.receive(nil)
        } catch {
            Logger.recorder?.error(
                "startRecording Ошибка: \(error.localizedDescription, privacy: .public)"
            )
            completion.receive(error)
        }
    }
    /**
     Останавливает запись экрана и завершает видеофайл.
     - Parameter completion: Вызывается с URL файла записи или с ошибкой.
     */
    func stopRecording(completion: ((Result<URL, Error>) -> Void)? = nil) {
        guard let writer = self.writer, let outputURL = self.outputURL else { return }

        self.displayLink?.invalidate()
        self.displayLink = nil
        self.writer = nil
        self.adaptor = nil
        self.outputURL = nil
        self.audioRecorder.reset()

        writer.inputs.forEach { $0.markAsFinished() }
        writer.finishWriting {
            if writer.status == .completed {
                completion.receive(.success(outputURL))
            } else {
                let error = writer.error ?? ScreenRecorderError.recorderUnavailable
                Logger.recorder?.error(
                    "stopRecording Ошибка: \(error.localizedDescription, privacy: .public)"
                )
                completion.receive(.failure(error))
            }
        }
    }

    /**
     Создаёт и запускает писатель видеофайла с захватом кадров окна.
     - Parameter window: Окно приложения для захвата.
     - Parameter outputURL: URL выходного видеофайла.
     - Throws: Ошибка создания или запуска писателя.
     */
    private func startWriter(
        window: UIWindow,
        output outputURL: URL
    ) throws {
        let scale = window.screen.scale
        let size = CGSize(
            width: window.bounds.width * scale,
            height: window.bounds.height * scale
        )
        let writer = try AVAssetWriter(url: outputURL, fileType: .mp4)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(size.width),
                AVVideoHeightKey: Int(size.height)
            ]
        )
        input.expectsMediaDataInRealTime = true
        writer.add(input)
        // Звуковая дорожка добавляется только при назначенном плеере
        if let audioInput = self.audioRecorder.makeInput() {
            writer.add(audioInput)
        }
        self.adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                kCVPixelBufferWidthKey as String: Int(size.width),
                kCVPixelBufferHeightKey as String: Int(size.height)
            ]
        )
        guard writer.startWriting() else {
            throw writer.error ?? ScreenRecorderError.recorderUnavailable
        }
        writer.startSession(atSourceTime: .zero)

        self.writer = writer
        self.outputURL = outputURL
        self.frameSize = size
        self.scale = scale
        self.startTimestamp = 0.0

        let link = CADisplayLink(target: self, selector: #selector(self.captureFrame(_:)))
        link.add(to: .main, forMode: .common)
        self.displayLink = link
    }
    /**
     Захватывает текущий кадр окна приложения в видеофайл.
     - Parameter link: Связка с обновлением экрана.
     */
    @objc private func captureFrame(_ link: CADisplayLink) {
        guard let window = self.viewRecorder.recordWindow,
              let adaptor = self.adaptor,
              adaptor.assetWriterInput.isReadyForMoreMediaData,
              let pool = adaptor.pixelBufferPool else { return }
        if self.startTimestamp == 0.0 {
            self.startTimestamp = link.timestamp
        }

        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess,
              let buffer = pixelBuffer else { return }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = self.viewRecorder.makeContext(
            for: buffer, frameSize: self.frameSize
        ) else { return }

        self.viewRecorder.render(
            window: window,
            into: context,
            scale: self.scale,
            frameSize: self.frameSize
        )
        // Кадр видео и оверлеи плеера дорисовываются после иерархии view:
        // слой плеера рендерится непрозрачным и накрыл бы кадр
        self.videoRecorder.draw(in: context, window: window)

        let time = CMTime(
            seconds: link.timestamp - self.startTimestamp,
            preferredTimescale: 600
        )
        adaptor.append(buffer, withPresentationTime: time)
        // Звуковые сэмплы плеера вытягиваются каждый кадр записи
        self.audioRecorder.drain()
    }


}
