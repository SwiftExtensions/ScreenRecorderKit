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

 Пишет иерархию view главного окна приложения в видеофайл:
 на каждый кадр `CADisplayLink` рендерит слой окна в пиксель-буфер
 и отдаёт его `AVAssetWriter`. Системное согласие на запись экрана
 не требуется — захватывается рендер собственного приложения,
 поэтому запись можно начинать автоматически по сигналу.

 Ограничение: записывается только иерархия view —
 видео, камера и защищённый контент не захватываются.
 */
final class Recorder: NSObject {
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
     Главное окно приложения для захвата.
     */
    private var recordWindow: UIWindow? {
        let sceneWindows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        let appWindows = sceneWindows.filter {
            $0.windowLevel == .normal && !$0.isHidden
        }
        return appWindows.first { $0.isKeyWindow } ?? appWindows.first
    }

    /**
     Запускает запись экрана приложения.
     - Parameter completion: Вызывается после фактического старта записи или с ошибкой.
     */
    func startRecording(completion: ((Error?) -> Void)? = nil) {
        guard let window = self.recordWindow else {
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
        guard let window = self.recordWindow,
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
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: Int(self.frameSize.width),
            height: Int(self.frameSize.height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else { return }

        // Контекст пиксель-буфера считает начало координат снизу слева:
        // отражаем ось Y под систему координат иерархии view
        context.translateBy(x: 0.0, y: self.frameSize.height)
        context.scaleBy(x: self.scale, y: -self.scale)
        window.layer.render(in: context)

        let time = CMTime(
            seconds: link.timestamp - self.startTimestamp,
            preferredTimescale: 600
        )
        adaptor.append(buffer, withPresentationTime: time)
    }


}
