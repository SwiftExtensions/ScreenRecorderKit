//
//  ScreenRecorderError.swift
//  ScreenRecorderKit
//
//  Created by Александр Алгашев on 04.12.2026.
//

import Foundation

/**
 Ошибка рекордера экрана.
 */
public enum ScreenRecorderError: Error {
    /**
     Доступ к фотогалерее не разрешён.
     */
    case photoAccessDenied
    /**
     Запись недоступна: нет окна приложения для захвата
     или не удалось создать видеофайл.
     */
    case recorderUnavailable
    
    
}

// MARK: - LocalizedError

extension ScreenRecorderError: LocalizedError {
    /**
     Локализованное описание ошибки для отображения пользователю.
     */
    public var errorDescription: String? {
        let description: String
        switch self {
        case .photoAccessDenied:
            description = "Нет доступа к фото. Разрешите доступ к фото в настройках приложения."
        case .recorderUnavailable:
            description = "Запись недоступна: не удалось захватить экран приложения."
        }
        
        return description
    }
    
    
}
