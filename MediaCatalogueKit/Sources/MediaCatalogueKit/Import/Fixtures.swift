import AVFoundation
import CoreVideo
import Foundation

/// Generates small valid audio files, for tests and the UI-testing seed.
public enum SilentWAV {
    public static func data(seconds: Double, sampleRate: Int = 8000) -> Data {
        let sampleCount = Int(seconds * Double(sampleRate))
        let dataSize = UInt32(sampleCount * 2)
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36) + dataSize)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(sampleRate))
        append(UInt32(sampleRate * 2))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: Array("data".utf8))
        append(dataSize)
        data.append(Data(count: Int(dataSize)))
        return data
    }

    public static func write(to url: URL, seconds: Double) throws {
        try data(seconds: seconds).write(to: url)
    }
}

/// Generates a small H.264 video of a solid colour, for tests and the UI-testing seed. `creationDate` is
/// embedded as the file's creation date metadata.
public enum TestVideo {
    public static func write(
        to url: URL, seconds: Int, width: Int = 320, height: Int = 180, creationDate: Date? = nil
    ) async throws {
        let framesPerSecond = 10
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        if let creationDate {
            let item = AVMutableMetadataItem()
            item.identifier = .commonIdentifierCreationDate
            item.value = ISO8601DateFormatter().string(from: creationDate) as NSString
            item.dataType = kCMMetadataBaseDataType_UTF8 as String
            writer.metadata = [item]
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)

        for frame in 0..<(seconds * framesPerSecond) {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(5))
            }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
            guard let buffer else { throw CocoaError(.fileWriteUnknown) }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) {
                // BGRA: a teal field, so the thumbnail is recognisably not black.
                let pixels = base.bindMemory(to: UInt32.self, capacity: CVPixelBufferGetDataSize(buffer) / 4)
                for index in 0..<(CVPixelBufferGetBytesPerRow(buffer) / 4 * height) {
                    pixels[index] = 0xFF20_9E9E
                }
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: Int32(framesPerSecond)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }
}
