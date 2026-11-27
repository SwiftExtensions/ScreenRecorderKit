//
//  ViewController.swift
//  ScreenRecorderDemo
//
//  Created by Александр Алгашев on 04.12.2026.
//

import AVFoundation
import AVKit
import Photos
import UIKit

import AVPlayerUI
import ScreenRecorderKit

/**
 Контроллер демо-приложения рекордера экрана.
 */
final class ViewController: UIViewController {
    /**
     Рекордер экрана.
     */
    private let screenRecorder = ScreenRecorder()
    /**
     Метка состояния записи.
     */
    private let statusLabel = UILabel()
    /**
     Индикатор записи экрана.
     */
    private let recIndicator = RecordingIndicatorView()
    /**
     Стек кнопок управления записью.
     */
    private let buttonStack = UIStackView()
    /**
     Кнопка старта записи: отключается во время записи.
     */
    private lazy var startButton = self.makeButton(
        title: "Старт записи",
        action: #selector(self.startTapped)
    )
    /**
     Кнопка остановки записи: отключается, пока запись не идёт.
     */
    private lazy var stopButton = self.makeButton(
        title: "Стоп",
        action: #selector(self.stopTapped)
    )
    /**
     Представление плеера для воспроизведения тестового потока.
     */
    private let playerView = PlayerView()
    /**
     Плеер тестового потока: его кадры подмешиваются в запись экрана.
     */
    private let player = AVPlayer()

    override func viewDidLoad() {
        super.viewDidLoad()

        self.view.backgroundColor = .systemBackground
        self.setupPlayer()
        self.setupStack()
        self.setupRecIndicator()
        self.setupSettingsButton()
    }

    /**
     Настраивает плеер тестового потока и его представление.
     */
    private func setupPlayer() {
        self.playerView.player = self.player
        // Кадры плеера подмешиваются в запись экрана
        self.screenRecorder.player = self.player
        self.screenRecorder.playerView = self.playerView

        self.playerView.backgroundColor = .black
        self.playerView.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(self.playerView)
        let layoutGuide = self.view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            self.playerView.topAnchor.constraint(
                equalTo: layoutGuide.topAnchor, constant: 16.0
            ),
            self.playerView.leadingAnchor.constraint(
                equalTo: layoutGuide.leadingAnchor
            ),
            self.playerView.trailingAnchor.constraint(
                equalTo: layoutGuide.trailingAnchor
            ),
            self.playerView.heightAnchor.constraint(
                equalTo: self.playerView.widthAnchor,
                multiplier: 9.0 / 16.0
            )
        ])

        // Тестовый HLS-поток Apple
        let streamURL = URL(
            string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"
        )!
        self.player.replaceCurrentItem(with: AVPlayerItem(url: streamURL))
        self.player.play()
    }

    /**
     Обрабатывает результат запуска записи.
     - Parameter error: Ошибка запуска или `nil` при успехе.
     */
    private func handleStartResult(_ error: Error?) {
        if let error {
            self.showError(error)
        } else {
            self.updateRecordingState(true)
        }
    }
    /**
     Обрабатывает результат остановки записи.

     При успехе спрашивает сохранение записи в фотогалерею.
     - Parameter result: URL файла записи или ошибка остановки.
     */
    private func handleStopResult(_ result: Result<URL, Error>) {
        self.updateRecordingState(self.screenRecorder.isRecording)
        switch result {
        case .success(let fileURL):
            self.askSaveToGallery(fileURL)
        case .failure(let error):
            self.showError(error)
        }
    }
    /**
     Спрашивает сохранение записи в фотогалерею.

     При сохранении исходный файл удаляется после записи в галерею,
     при отказе — сразу.
     - Parameter fileURL: URL файла записи.
     */
    private func askSaveToGallery(_ fileURL: URL) {
        let alert = UIAlertController(
            title: "Запись остановлена",
            message: "Сохранить видео в фотогалерею?",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { [weak self] _ in
            self?.screenRecorder.saveToPhotoLibrary(fileURL) { [weak self] result in
                switch result {
                case .success(let asset):
                    self?.showSavedAlert(asset)
                case .failure(let error):
                    self?.showError(error)
                }
            }
        })
        alert.addAction(UIAlertAction(title: "Не сохранять", style: .destructive) { _ in
            try? FileManager.default.removeItem(at: fileURL)
        })
        self.present(alert, animated: true)
    }

    /**
     Показывает алерт с ошибкой рекордера.

     При отсутствии доступа к фото предлагает переход
     в настройки приложения.
     - Parameter error: Ошибка рекордера или системная ошибка.
     */
    private func showError(_ error: Error) {
        let alert: UIAlertController
        if let recorderError = error as? ScreenRecorderError,
           case .photoAccessDenied = recorderError {
            alert = UIAlertController(
                title: "Нет доступа к фото",
                message: recorderError.localizedDescription,
                preferredStyle: .alert
            )
            if let url = URL(string: UIApplication.openSettingsURLString) {
                alert.addAction(UIAlertAction(title: "Настройки", style: .default) { _ in
                    UIApplication.shared.open(url)
                })
            }
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        } else {
            alert = UIAlertController(
                title: "Ошибка записи",
                message: error.localizedDescription,
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK", style: .default))
        }
        self.present(alert, animated: true)
    }
    /**
     Показывает алерт об успешном сохранении с открытием видео.

     Asset доступен только при разрешении на чтение галереи:
     при его наличии видео открывается во встроенном плеере,
     иначе предлагается переход в приложение «Фото» —
     запись и так последняя в «Недавних».
     - Parameter asset: Сохранённый asset видео или `nil`.
     */
    private func showSavedAlert(_ asset: PHAsset?) {
        let alert = UIAlertController(
            title: "Запись сохранена",
            message: "Видео сохранено в фотогалерею.",
            preferredStyle: .alert
        )
        if let asset {
            alert.addAction(UIAlertAction(title: "Открыть видео", style: .default) { [weak self] _ in
                self?.playAsset(asset)
            })
        } else {
            alert.addAction(UIAlertAction(title: "Открыть Фото", style: .default) { _ in
                guard let url = URL(string: "photos-redirect://") else { return }
                UIApplication.shared.open(url)
            })
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        self.present(alert, animated: true)
    }
    /**
     Открывает сохранённое видео во встроенном плеере.
     - Parameter asset: Сохранённый asset видео.
     */
    private func playAsset(_ asset: PHAsset) {
        PHCachingImageManager().requestPlayerItem(forVideo: asset, options: nil) { [weak self] item, _ in
            guard let item else { return }
            DispatchQueue.main.async {
                let player = AVPlayer(playerItem: item)
                let playerController = AVPlayerViewController()
                playerController.player = player
                self?.present(playerController, animated: true) {
                    player.play()
                }
            }
        }
    }

    /**
     Настраивает стек кнопок и метки состояния.

     Стек прижат к нижней части экрана под представлением плеера.
     */
    private func setupStack() {
        self.statusLabel.textAlignment = .center
        self.statusLabel.text = "Запись не идёт"
        self.stopButton.isEnabled = false

        let stack = self.buttonStack
        [
            self.statusLabel,
            self.startButton,
            self.stopButton
        ].forEach(stack.addArrangedSubview)
        stack.axis = .vertical
        stack.spacing = 16.0
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(stack)
        let layoutGuide = self.view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: self.view.centerXAnchor),
            stack.leadingAnchor.constraint(
                greaterThanOrEqualTo: self.view.leadingAnchor, constant: 32.0
            ),
            stack.trailingAnchor.constraint(
                lessThanOrEqualTo: self.view.trailingAnchor, constant: -32.0
            ),
            stack.bottomAnchor.constraint(
                equalTo: layoutGuide.bottomAnchor, constant: -24.0
            )
        ])
    }
    /**
     Настраивает индикатор записи по центру над стеком кнопок.
     */
    private func setupRecIndicator() {
        self.recIndicator.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(self.recIndicator)
        NSLayoutConstraint.activate([
            self.recIndicator.centerXAnchor.constraint(
                equalTo: self.view.centerXAnchor
            ),
            self.recIndicator.bottomAnchor.constraint(
                equalTo: self.buttonStack.topAnchor, constant: -24.0
            )
        ])
    }
    /**
     Добавляет кнопку настроек приложения в правый верхний угол.
     */
    private func setupSettingsButton() {
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "gearshape"),
            style: .plain,
            target: self,
            action: #selector(self.settingsTapped)
        )
    }
    /**
     Создаёт кнопку действия.
     - Parameter title: Заголовок кнопки.
     - Parameter action: Обработчик нажатия.
     - Returns: Кнопка действия.
     */
    private func makeButton(title: String, action: Selector) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        configuration.cornerStyle = .medium
        let button = UIButton(configuration: configuration)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    /**
     Обрабатывает нажатие кнопки старта записи.
     */
    @objc private func startTapped() {
        self.screenRecorder.startRecording { [weak self] error in
            self?.handleStartResult(error)
        }
    }
    /**
     Обрабатывает нажатие кнопки остановки записи.
     */
    @objc private func stopTapped() {
        self.screenRecorder.stopRecording { [weak self] result in
            self?.handleStopResult(result)
        }
    }
    /**
     Обрабатывает нажатие кнопки перехода в настройки приложения.
     */
    @objc private func settingsTapped() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
    /**
     Обновляет индикатор и метку состояния записи.
     - Parameter isRecording: `true`, если запись выполняется.
     */
    private func updateRecordingState(_ isRecording: Bool) {
        self.statusLabel.text = isRecording ? "Запись идёт…" : "Запись не идёт"
        self.recIndicator.setRecording(isRecording)
        self.startButton.isEnabled = !isRecording
        self.stopButton.isEnabled = isRecording
    }


}
