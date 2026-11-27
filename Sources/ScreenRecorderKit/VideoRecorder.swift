//
//  VideoRecorder.swift
//  ScreenRecorderKit
//
//  Created by Александр Алгашев on 27.11.2026.
//

import AVFoundation
import UIKit

/**
 Рекордер кадров видеоплеера.

 Захватывает декодированные кадры текущего айтема `AVPlayer`
 через `AVPlayerItemVideoOutput` и дорисовывает их
 в прямоугольник `playerView` поверх иерархии view,
 вместе с оверлеями внутри `playerView`.
 */
final class VideoRecorder {
    /**
     Плеер, кадры текущего айтема которого подмешиваются в запись.
     */
    weak var player: AVPlayer?
    /**
     Представление плеера: его прямоугольник на экране
     заполняется кадром видео.
     */
    weak var playerView: UIView?

    /**
     Видеовыход плеера для получения декодированных кадров.
     */
    private lazy var videoOutput = AVPlayerItemVideoOutput(
        pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
    )
    /**
     Контекст Core Image для преобразования кадров видео.
     */
    private let ciContext = CIContext()
    /**
     Последний захваченный кадр видео: рисуется,
     пока новый кадр не поступил от плеера.
     */
    private var lastVideoImage: CGImage?

    /**
     Дорисовывает кадр видео плеера и оверлеи `playerView` в кадр записи.

     Вызывается после рендера иерархии view: слой плеера
     рендерится непрозрачным и накрыл бы кадр видео.
     - Parameter context: Контекст пиксель-буфера видеокадра.
     - Parameter window: Окно приложения.
     */
    func draw(in context: CGContext, window: UIWindow) {
        self.drawVideoFrame(window: window, context: context)
        self.drawPlayerViewOverlays(context: context)
    }
    /**
     Дорисовывает текущий кадр видео плеера в прямоугольник `playerView`.

     Контекст уже переведён в систему координат view
     (ось Y отражена, масштаб применён).
     - Parameter window: Окно приложения.
     - Parameter context: Контекст пиксель-буфера видеокадра.
     */
    private func drawVideoFrame(window: UIWindow, context: CGContext) {
        guard let player = self.player,
              let playerView = self.playerView,
              let playerItem = player.currentItem else { return }

        // Видеовыход подключается к текущему айтему плеера:
        // при смене айтема переподключается автоматически
        if !playerItem.outputs.contains(self.videoOutput) {
            playerItem.add(self.videoOutput)
        }
        let itemTime = playerItem.currentTime()
        var displayTime = CMTime()
        if self.videoOutput.hasNewPixelBuffer(forItemTime: itemTime),
           let buffer = self.videoOutput.copyPixelBuffer(
               forItemTime: itemTime, itemTimeForDisplay: &displayTime
           ) {
            let image = CIImage(cvPixelBuffer: buffer)
            self.lastVideoImage = self.ciContext.createCGImage(
                image, from: image.extent
            )
        }
        // Прямоугольник плеера на экране в координатах окна
        guard let image = self.lastVideoImage else { return }
        let rect = playerView.convert(playerView.bounds, to: window)
        // Кадр рисуется отражённым по оси Y: контекст переведён
        // в систему координат view, иначе видео выйдет вверх ногами
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1.0, y: -1.0)
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }
    /**
     Дорисовывает оверлеи поверх `playerView` после кадра видео.

     Оверлеи (метки, контролы) рендерятся иерархией view до кадра
     видео и накрываются им — поэтому перерисовываются отдельно.
     Собираются не только сабвью `playerView`, но и все вью
     выше него в иерархии окна: соседние контролы и метки могут
     располагаться поверх плеера, не будучи его сабвью.
     - Parameter context: Контекст пиксель-буфера видеокадра.
     */
    private func drawPlayerViewOverlays(context: CGContext) {
        guard let playerView = self.playerView,
              let window = playerView.window else { return }

        for view in self.overlayViews(above: playerView) where !view.isHidden {
            let origin = view.convert(view.bounds.origin, to: window)
            context.saveGState()
            context.translateBy(x: origin.x, y: origin.y)
            view.layer.render(in: context)
            context.restoreGState()
        }
    }
    /**
     Собирает вью, отображаемые выше `playerView` в иерархии.

     Включает сабвью `playerView` и соседние вью, идущие после него
     на каждом уровне иерархии вплоть до корня окна.
     - Parameter view: Представление плеера.
     - Returns: Вью, отображаемые выше `playerView`.
     */
    private func overlayViews(above view: UIView) -> [UIView] {
        var result = view.subviews
        var current = view
        while let superview = current.superview {
            let siblings = superview.subviews
            if let index = siblings.firstIndex(of: current) {
                result += siblings.suffix(from: index + 1)
            }
            current = superview
        }
        return result
    }


}
