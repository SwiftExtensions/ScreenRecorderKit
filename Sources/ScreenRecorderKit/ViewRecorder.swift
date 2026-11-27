//
//  ViewRecorder.swift
//  ScreenRecorderKit
//
//  Created by Александр Алгашев on 27.11.2026.
//

import UIKit

/**
 Рекордер иерархии view приложения.

 Находит главное окно приложения и рендерит его слой
 в контекст пиксель-буфера видеокадра.
 */
final class ViewRecorder {
    /**
     Главное окно приложения для захвата.
     */
    var recordWindow: UIWindow? {
        let sceneWindows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        let appWindows = sceneWindows.filter {
            $0.windowLevel == .normal && !$0.isHidden
        }
        return appWindows.first { $0.isKeyWindow } ?? appWindows.first
    }

    /**
     Создаёт графический контекст поверх пиксель-буфера видеокадра.
     - Parameter buffer: Пиксель-буфер видеокадра.
     - Parameter frameSize: Размер кадра видео в пикселях.
     - Returns: Контекст для рендера кадра или nil.
     */
    func makeContext(
        for buffer: CVPixelBuffer,
        frameSize: CGSize
    ) -> CGContext? {
        CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: Int(frameSize.width),
            height: Int(frameSize.height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        )
    }
    /**
     Рендерит иерархию view окна в контекст видеокадра.

     Контекст пиксель-буфера считает начало координат снизу слева:
     ось Y отражается под систему координат иерархии view.
     - Parameter window: Окно приложения.
     - Parameter context: Контекст пиксель-буфера видеокадра.
     - Parameter scale: Масштаб экрана для перевода points в пиксели.
     - Parameter frameSize: Размер кадра видео в пикселях.
     */
    func render(
        window: UIWindow,
        into context: CGContext,
        scale: CGFloat,
        frameSize: CGSize
    ) {
        context.translateBy(x: 0.0, y: frameSize.height)
        context.scaleBy(x: scale, y: -scale)
        window.layer.render(in: context)
    }


}
