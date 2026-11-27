//
//  AudioTapStorage.swift
//  ScreenRecorderKit
//
//  Created by Александр Алгашев on 27.11.2026.
//

import AVFoundation
import MediaToolbox
import OSLog

/**
 Хранилище аудиотапа: формат обработки и очередь сэмплов.

 Разделяет состояние между коллбэками `MTAudioProcessingTap`
 на аудиопотоке и чтением сэмплов на главном потоке.
 */
final class AudioTapStorage {
    /**
     Описание формата звука тапа из prepare-коллбэка.
     */
    var formatDescription: CMAudioFormatDescription?
    /**
     Время айтема плеера на момент старта записи.
     */
    var offset = CMTime.zero
    /**
     Признак активной записи: сэмплы копятся только при записи.
     */
    var isRecording = false

    /**
     Очередь готовых звуковых сэмплов к записи.
     */
    private var samples: [CMSampleBuffer] = []
    /**
     Блокировка очереди между аудиопотоком и главным потоком.
     */
    private let lock = NSLock()
    /**
     Уже записанные ошибки тапа: каждая причина пишется один раз —
     коллбэк срабатывает на аудиопотоке сотни раз в секунду.
     */
    private var loggedErrors = Set<String>()
    /**
     Число вызовов process-коллбэка тапа за запись.
     */
    private var processCalls = 0
    /**
     Число сэмплов, поставленных в очередь записи.
     */
    private var enqueuedCount = 0

    /**
     Обрабатывает звуковые данные тапа на аудиопотоке.

     Забирает исходные сэмплы у тапа, упаковывает их
     в `CMSampleBuffer` с меткой времени записи
     и ставит в очередь на запись.
     - Parameter tap: Аудиотап обработки.
     - Parameter numberFrames: Запрошенное число звуковых кадров.
     - Parameter bufferList: Список звуковых буферов тапа.
     - Parameter numberFramesOut: Число предоставленных кадров.
     - Parameter flagsOut: Флаги начала и конца потока.
     */
    func process(
        tap: MTAudioProcessingTap,
        numberFrames: CMItemCount,
        bufferList: UnsafeMutablePointer<AudioBufferList>,
        numberFramesOut: UnsafeMutablePointer<CMItemCount>,
        flagsOut: UnsafeMutablePointer<MTAudioProcessingTapFlags>
    ) {
        self.lock.lock()
        self.processCalls += 1
        self.lock.unlock()
        var timeRange = CMTimeRange()
        var framesOut: CMItemCount = 0
        var sourceFlags: MTAudioProcessingTapFlags = 0
        let status = MTAudioProcessingTapGetSourceAudio(
            tap,
            numberFrames,
            bufferList,
            &sourceFlags,
            &timeRange,
            &framesOut
        )
        numberFramesOut.pointee = framesOut
        flagsOut.pointee = sourceFlags
        guard status == noErr else {
            self.logOnce("getSourceAudio", detail: "статус \(status)")
            return
        }
        // Пустой вывод — штатная ситуация на конце потока
        guard framesOut > 0 else { return }
        // Тап живёт на айтеме и после остановки записи — без лога
        guard self.isRecording else { return }
        guard let formatDescription = self.formatDescription else {
            self.logOnce("format", detail: "prepare не вернул описание формата")
            return
        }

        // Метка времени сэмпла отсчитывается от начала айтема:
        // сдвигается на момент старта записи
        let pts = CMTimeSubtract(timeRange.start, self.offset)
        guard CMTimeCompare(pts, .zero) >= 0 else {
            self.logOnce("timing", detail: "сэмпл до старта записи")
            return
        }

        // Звуковые буферы собираются в единый блок данных сэмпла
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        let length = buffers.reduce(0) { $0 + Int($1.mDataByteSize) }
        var blockBuffer: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(
            allocator: nil,
            memoryBlock: nil,
            blockLength: length,
            blockAllocator: nil,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: length,
            flags: 0,
            blockBufferOut: &blockBuffer
        ) == noErr, let blockBuffer else {
            self.logOnce("blockBuffer", detail: "не создан блок данных")
            return
        }
        var offset = 0
        for buffer in buffers {
            guard let data = buffer.mData else {
                self.logOnce("mData", detail: "пустой звуковой буфер")
                continue
            }
            let copied = CMBlockBufferReplaceDataBytes(
                with: data,
                blockBuffer: blockBuffer,
                offsetIntoDestination: offset,
                dataLength: Int(buffer.mDataByteSize)
            )
            if copied != noErr {
                self.logOnce("copy", detail: "статус \(copied)")
            }
            offset += Int(buffer.mDataByteSize)
        }

        var sample: CMSampleBuffer?
        guard CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil,
            dataBuffer: blockBuffer,
            formatDescription: formatDescription,
            sampleCount: framesOut,
            presentationTimeStamp: pts,
            packetDescriptions: nil,
            sampleBufferOut: &sample
        ) == noErr, let sample else {
            self.logOnce("sample", detail: "не создан звуковой сэмпл")
            return
        }
        self.enqueue(sample)
    }
    /**
     Пишет ошибку тапа в лог один раз на причину.
     - Parameter reason: Короткий идентификатор причины ошибки.
     - Parameter detail: Детали ошибки.
     */
    private func logOnce(_ reason: String, detail: String) {
        guard self.loggedErrors.insert(reason).inserted else { return }
        Logger.recorder?.error(
            "AudioTap \(reason, privacy: .public): \(detail, privacy: .public)"
        )
    }
    /**
     Ставит звуковой сэмпл в очередь записи.
     - Parameter sample: Звуковой сэмпл с меткой времени записи.
     */
    func enqueue(_ sample: CMSampleBuffer) {
        self.lock.lock()
        defer { self.lock.unlock() }
        self.samples.append(sample)
        self.enqueuedCount += 1
    }
    /**
     Возвращает и обнуляет статистику тапа за запись.
     - Returns: Число вызовов process и число поставленных в очередь сэмплов.
     */
    func takeStatistics() -> (calls: Int, enqueued: Int) {
        self.lock.lock()
        defer { self.lock.unlock() }
        defer {
            self.processCalls = 0
            self.enqueuedCount = 0
        }
        return (self.processCalls, self.enqueuedCount)
    }
    /**
     Забирает все накопленные звуковые сэмплы из очереди.
     - Returns: Массив сэмплов в порядке поступления.
     */
    func dequeueAll() -> [CMSampleBuffer] {
        self.lock.lock()
        defer { self.lock.unlock() }
        defer { self.samples.removeAll() }
        return self.samples
    }


}
