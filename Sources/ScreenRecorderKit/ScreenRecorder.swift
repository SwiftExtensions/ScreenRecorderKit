//
//  ScreenRecorder.swift
//  ScreenRecorderKit
//
//  Created by Александр Алгашев on 04.12.2026.
//

import AVFoundation
import Foundation
import OSLog
import Photos
import UIKit

/**
 Рекордер экрана приложения с сохранением видео в фотогалерею.

 Организует работу `Recorder` и `PhotoLibrary`: пишет иерархию
 view приложения в видеофайл без системного диалога согласия —
 запись можно начинать автоматически по сигналу из приложения.

 Запись и сохранение разделены: `stopRecording` возвращает
 файл видео, решение о сохранении в фотогалерею принимает
 приложение — доступ к фото запрашивается только в `saveToPhotoLibrary`.

 Результаты операций сообщаются комплишенами методов —
 реакцию на них реализует приложение.

 Требования к приложению: ключи `NSPhotoLibraryAddUsageDescription`
 и `NSPhotoLibraryUsageDescription` в `Info.plist` — сохранённый
 asset возвращается для чтения (открытие записи в приложении).
 */
public final class ScreenRecorder {
    /**
     Плеер, кадры видео которого подмешиваются в запись экрана.

     Кадр текущего `AVPlayerItem` дорисовывается в прямоугольник
     `playerView` под иерархией view каждый кадр записи.
     Назначается вместе с `playerView`.
     */
    public weak var player: AVPlayer? {
        get { self.recorder.player }
        set { self.recorder.player = newValue }
    }
    /**
     Представление плеера: его прямоугольник на экране
     заполняется кадром видео при записи.
     */
    public weak var playerView: UIView? {
        get { self.recorder.playerView }
        set { self.recorder.playerView = newValue }
    }
    
    /**
     Признак выполнения записи экрана.
     */
    public var isRecording: Bool {
        self.recorder.isRecording
    }
    
    /**
     Рекордер экрана приложения.
     */
    private let recorder = Recorder()
    /**
     Фотогалерея для сохранения видеозаписей.
     */
    private let photoLibrary = PhotoLibrary()
    /**
     Отложенная задача остановки записи.
     */
    private var pendingStop: DispatchWorkItem?

    /**
     Создаёт рекордер экрана.
     */
    public init() {

    }

    /**
     Включает подробное логирование кита.

     По умолчанию логирование выключено. Логи смотрятся
     в Console.app по subsystem `ScreenRecorderKit`.
     */
    public static func verbose() {
        Logger.isVerbose = true
    }

    /**
     Запрашивает доступ к фотогалерее для сохранения записей.

     Предназначен для вызова заранее — до момента сохранения.
     При наличии решения пользователя системный диалог
     не показывается, и комплишен вызывается сразу.
     - Parameter completion: Вызывается на главном потоке
       с результатом: `true`, если доступ разрешён.
     */
    public static func requestPhotoAccess(completion: ((Bool) -> Void)? = nil) {
        PhotoLibrary.requestAuthorization { authorized in
            completion.receive(authorized)
        }
    }

    /**
     Запускает запись экрана приложения.

     Если остановка записи была отложена (`stopRecording(after:completion:)`),
     отложенная задача отменяется, и запись продолжается.
     Повторный вызов во время записи игнорируется.
     - Parameter completion: Вызывается на главном потоке
       после фактического старта записи или с ошибкой.
     */
    public func startRecording(completion: ((Error?) -> Void)? = nil) {
        if self.recorder.isRecording { return }

        self.cancelPendingStop()
        self.recorder.startRecording(completion: completion)
    }
    /**
     Останавливает запись экрана и возвращает файл видео.

     Файл записи находится во временной директории: решение
     о сохранении в фотогалерею принимает приложение —
     `saveToPhotoLibrary(_:completion:)`.
     - Parameter completion: Вызывается на главном потоке
       с URL файла записи или с ошибкой.
     */
    public func stopRecording(completion: ((Result<URL, Error>) -> Void)? = nil) {
        guard self.recorder.isRecording else { return }

        self.cancelPendingStop()
        self.recorder.stopRecording(completion: completion)
    }
    /**
     Останавливает запись экрана с задержкой и возвращает файл видео.

     - Parameter delay: Задержка остановки записи, с.
     - Parameter completion: Вызывается на главном потоке
       с URL файла записи или с ошибкой.
     */
    public func stopRecording(
        after delay: TimeInterval,
        completion: ((Result<URL, Error>) -> Void)? = nil
    ) {
        guard self.recorder.isRecording else { return }

        self.cancelPendingStop()
        let workItem = DispatchWorkItem { [weak self] in
            self?.recorder.stopRecording(completion: completion)
        }
        self.pendingStop = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }
    /**
     Сохраняет файл записи в фотогалерею и удаляет исходный файл.

     Запрашивает доступ к фотогалерее: при отсутствии разрешения
     завершается `ScreenRecorderError.photoAccessDenied`, и файл не удаляется.
     Asset сохранённого видео возвращается только при наличии
     доступа на чтение галереи — при доступе «только добавление»
     возвращается `nil`, хотя видео сохранено успешно.
     - Parameter fileURL: URL файла записи, полученный из `stopRecording`.
     - Parameter completion: Вызывается на главном потоке
       с asset видео, `nil` при его недоступности на чтение,
       или с ошибкой.
     */
    public func saveToPhotoLibrary(
        _ fileURL: URL,
        completion: ((Result<PHAsset?, Error>) -> Void)? = nil
    ) {
        PhotoLibrary.requestAuthorization { [weak self] authorized in
            guard authorized else {
                completion.receive(.failure(ScreenRecorderError.photoAccessDenied))
                return
            }
            self?.photoLibrary.saveVideo(at: fileURL, completion: completion)
        }
    }

    /**
     Отменяет отложенную задачу остановки записи.
     */
    private func cancelPendingStop() {
        self.pendingStop?.cancel()
        self.pendingStop = nil
    }


}
