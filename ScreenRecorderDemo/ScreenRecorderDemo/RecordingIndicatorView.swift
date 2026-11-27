//
//  RecordingIndicatorView.swift
//  ScreenRecorderDemo
//
//  Created by Александр Алгашев on 04.12.2026.
//

import UIKit

/**
 Индикатор записи экрана: пульсирующая точка, подпись `REC` и счетчик времени.
 */
final class RecordingIndicatorView: UIView {
    /**
     Красная точка индикатора записи.
     */
    private let dotView = UIView()
    /**
     Метка длительности записи.
     */
    private let durationLabel = UILabel()
    /**
     Момент начала записи для счетчика времени.
     */
    private var startDate: Date?
    /**
     Таймер обновления счетчика времени записи.
     */
    private var durationTimer: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.setupView()
    }
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /**
     Устанавливает состояние записи: показывает или скрывает индикатор.
     - Parameter isRecording: `true`, если запись выполняется.
     */
    func setRecording(_ isRecording: Bool) {
        if isRecording {
            self.startDate = Date()
            self.durationLabel.text = "00:00"
            self.durationTimer = Timer.scheduledTimer(
                withTimeInterval: 1.0, repeats: true
            ) { [weak self] _ in
                self?.updateDurationLabel()
            }
            // Появление с пружинной анимацией из миниатюры
            self.alpha = 0.0
            self.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
            self.isHidden = false
            UIView.animate(
                withDuration: 0.5,
                delay: 0.0,
                usingSpringWithDamping: 0.6,
                initialSpringVelocity: 0.5,
                options: [.allowUserInteraction]
            ) {
                self.alpha = 1.0
                self.transform = .identity
            }
            UIView.animate(
                withDuration: 0.8,
                delay: 0.0,
                options: [.repeat, .autoreverse, .allowUserInteraction]
            ) {
                self.dotView.alpha = 0.2
            }
        } else {
            self.durationTimer?.invalidate()
            self.durationTimer = nil
            self.startDate = nil
            self.dotView.layer.removeAllAnimations()
            self.dotView.alpha = 1.0
            // Скрытие с затуханием и уменьшением
            UIView.animate(
                withDuration: 0.2,
                animations: {
                    self.alpha = 0.0
                    self.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
                },
                completion: { _ in
                    self.isHidden = true
                    self.alpha = 1.0
                    self.transform = .identity
                }
            )
        }
    }

    /**
     Настраивает содержимое индикатора.
     */
    private func setupView() {
        self.dotView.backgroundColor = .systemRed
        self.dotView.layer.cornerRadius = 8.0
        self.dotView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            self.dotView.widthAnchor.constraint(equalToConstant: 16.0),
            self.dotView.heightAnchor.constraint(equalToConstant: 16.0)
        ])

        let label = UILabel()
        label.text = "REC"
        label.font = .monospacedSystemFont(ofSize: 17.0, weight: .bold)
        label.textColor = .systemRed

        self.durationLabel.text = "00:00"
        self.durationLabel.font = .monospacedDigitSystemFont(ofSize: 17.0, weight: .bold)
        self.durationLabel.textColor = .label

        let stack = UIStackView(arrangedSubviews: [
            self.dotView, label, self.durationLabel
        ])
        stack.axis = .horizontal
        stack.spacing = 8.0
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: self.topAnchor),
            stack.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: self.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: self.bottomAnchor)
        ])
        self.isHidden = true
    }
    /**
     Обновляет текст счетчика времени записи.
     */
    private func updateDurationLabel() {
        guard let startDate = self.startDate else { return }
        let seconds = Int(Date().timeIntervalSince(startDate))
        self.durationLabel.text = String(
            format: "%02d:%02d", seconds / 60, seconds % 60
        )
    }


}
