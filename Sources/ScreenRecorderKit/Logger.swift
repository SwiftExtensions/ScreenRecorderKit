//
//  Logger.swift
//  ScreenRecorderKit
//
//  Created by Александр Алгашев on 27.11.2026.
//

import OSLog

/**
 Логгеры кита.

 Логирование выключено по умолчанию и включается
 методом `ScreenRecorder.verbose()`. Логи фильтруются
 в Console.app по subsystem `ScreenRecorderKit` и категории класса.
 */
extension Logger {
    /**
     Признак подробного логирования.
     */
    static var isVerbose = false

    /**
     Логгер рекордера экрана, `nil` при выключенном логировании.
     */
    static var recorder: Logger? {
        self.isVerbose
            ? Logger(subsystem: "ScreenRecorderKit", category: "Recorder")
            : nil
    }
    /**
     Логгер фотогалереи, `nil` при выключенном логировании.
     */
    static var photoLibrary: Logger? {
        self.isVerbose
            ? Logger(subsystem: "ScreenRecorderKit", category: "PhotoLibrary")
            : nil
    }
    
    
}
