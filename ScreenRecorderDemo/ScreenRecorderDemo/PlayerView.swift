//
//  PlayerView.swift
//  ScreenRecorderDemo
//
//  Created by Александр Алгашев on 27.11.2026.
//

import AVFoundation
import UIKit

/**
 Представление вывода видео плеера на `AVPlayerLayer`.
 */
final class PlayerView: UIView {
    /**
     Слой вывода видео плеера.
     */
    private var playerLayer: AVPlayerLayer {
        self.layer as! AVPlayerLayer
    }
    /**
     Плеер, выводимый представлением.
     */
    var player: AVPlayer? {
        get { self.playerLayer.player }
        set { self.playerLayer.player = newValue }
    }

    /**
     Класс слоя представления — `AVPlayerLayer`.
     */
    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }


}
