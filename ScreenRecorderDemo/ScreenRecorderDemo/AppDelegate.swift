//
//  AppDelegate.swift
//  ScreenRecorderDemo
//
//  Created by Александр Алгашев on 04.12.2026.
//

import UIKit

import ScreenRecorderKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        // Подробное логирование кита в консоль
        ScreenRecorder.verbose()

        // Запрос доступа к фотогалерее при запуске:
        // страница приложения в настройках появляется,
        // когда приложение запросило разрешение
        ScreenRecorder.requestPhotoAccess()

        let window = UIWindow()
        window.rootViewController = UINavigationController(
            rootViewController: ViewController()
        )
        window.makeKeyAndVisible()
        self.window = window
        return true
    }


}
