//
//  Optional+Completion.swift
//  ScreenRecorderKit
//
//  Created by Александр Алгашев on 27.11.2026.
//

import Foundation

/**
 Опциональный комплишен метода.
 */
extension Optional {
    /**
     Передаёт значение комплишену на указанной очереди.
     - Parameter value: Передаваемое значение.
     - Parameter queue: Очередь вызова комплишена, по умолчанию `.main`.
     */
    func receive<Output>(
        _ value: Output,
        on queue: DispatchQueue = .main
    ) where Wrapped == (Output) -> Void {
        queue.async {
            self?(value)
        }
    }
    
    
}
