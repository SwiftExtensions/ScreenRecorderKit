//
//  PhotoLibrary.swift
//  ScreenRecorderKit
//
//  Created by Александр Алгашев on 27.11.2026.
//

import Foundation
import OSLog
import Photos

/**
 Фотогалерея устройства.

 Запрашивает доступ на добавление файлов
 и сохраняет видеозаписи в фотогалерею.
 */
final class PhotoLibrary {
    /**
     Запрашивает разрешение на добавление файлов в фотогалерею.

     При наличии решения пользователя системный диалог
     не показывается, и комплишен вызывается сразу.
     - Parameter completion: Вызывается с результатом: `true`, если доступ разрешён.
     */
    static func requestAuthorization(_ completion: @escaping (Bool) -> Void) {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited:
            completion(true)
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                completion(status == .authorized || status == .limited)
            }
        default:
            completion(false)
        }
    }
    /**
     Сохраняет видеофайл в фотогалерею и удаляет исходный файл.

     Asset сохранённого видео возвращается только при наличии
     доступа на чтение галереи — при доступе «только добавление»
     возвращается `nil`, хотя видео сохранено успешно.
     - Parameter fileURL: URL видеофайла.
     - Parameter completion: Вызывается с asset видео, `nil` при его
       недоступности на чтение, или с ошибкой сохранения.
     */
    func saveVideo(
        at fileURL: URL,
        completion: ((Result<PHAsset?, Error>) -> Void)? = nil
    ) {
        var assetIdentifier: String?
        PHPhotoLibrary.shared().performChanges {
            let request = PHAssetChangeRequest.creationRequestForAssetFromVideo(
                atFileURL: fileURL
            )
            assetIdentifier = request?.placeholderForCreatedAsset?.localIdentifier
        } completionHandler: { success, error in
            // Исходный файл удаляется после сохранения в фотогалерею
            try? FileManager.default.removeItem(at: fileURL)
            if let error {
                Logger.photoLibrary?.error("saveVideo Ошибка: \(error.localizedDescription, privacy: .public)")
                completion.receive(.failure(error))
            } else {
                // Под доступом «только добавление» чтение галереи
                // недоступно: asset вернётся nil при сохранённом видео
                let asset = assetIdentifier.flatMap { identifier in
                    PHAsset.fetchAssets(
                        withLocalIdentifiers: [identifier],
                        options: nil
                    ).firstObject
                }
                Logger.photoLibrary?.debug("Видео сохранено в фотогалерею")
                completion.receive(.success(asset))
            }
        }
    }


}
