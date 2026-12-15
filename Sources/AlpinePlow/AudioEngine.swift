import AVFoundation
import Foundation

final class AudioEngine {
    private let engine = AVAudioEngine()
    private let musicPlayer = AVAudioPlayerNode()
    private let chimePlayer = AVAudioPlayerNode()
    private var isPrepared = false
    private var isPlaying = false

    func startMusic() -> Bool {
        guard !isPlaying else { return true }
        do {
            if !isPrepared {
                engine.attach(musicPlayer)
                engine.attach(chimePlayer)
                engine.connect(musicPlayer, to: engine.mainMixerNode, format: makeFormat())
                engine.connect(chimePlayer, to: engine.mainMixerNode, format: makeFormat())
                isPrepared = true
            }
            if !engine.isRunning {
                try engine.start()
            }
            musicPlayer.scheduleBuffer(makeMusicBuffer(), at: nil, options: .loops)
            musicPlayer.play()
            isPlaying = true
            return true
        } catch {
            NSLog("Could not start Alpine Plow audio: %@", error.localizedDescription)
            return false
        }
    }

    func stopMusic() {
        musicPlayer.stop()
        chimePlayer.stop()
        isPlaying = false
        engine.pause()
    }

    func playSnowChime(multiplier: Int) {
        guard isPlaying else { return }
        let frequency = 660.0 + Double(min(multiplier, 8)) * 55
        playTone(frequency: frequency, duration: 0.20, amplitude: 0.12)
    }

    private func playTone(frequency: Double, duration: Double, amplitude: Float) {
        let format = makeFormat()
        let frameCount = AVAudioFrameCount(format.sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channels = buffer.floatChannelData else { return }
        buffer.frameLength = frameCount
        for frame in 0..<Int(frameCount) {
            let progress = Double(frame) / Double(frameCount)
            let envelope = Float((1 - progress) * min(1, progress * 50))
            let sample = sin(2 * Double.pi * frequency * Double(frame) / format.sampleRate)
                + 0.3 * sin(2 * Double.pi * frequency * 2.01 * Double(frame) / format.sampleRate)
            let value = Float(sample) * amplitude * envelope
            channels[0][frame] = value
            channels[1][frame] = value
        }
        chimePlayer.stop()
        chimePlayer.scheduleBuffer(buffer)
        chimePlayer.play()
    }

    private func makeMusicBuffer() -> AVAudioPCMBuffer {
        let format = makeFormat()
        let frameCount = AVAudioFrameCount(format.sampleRate * 12)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)!
        let channels = buffer.floatChannelData!
        buffer.frameLength = frameCount
        let rootNotes = [146.83, 174.61, 130.81, 196.00]
        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / format.sampleRate
            let chordIndex = Int(time / 3) % rootNotes.count
            let root = rootNotes[chordIndex]
            let beat = Int(time * 1.25) % 4
            let melody = [1.0, 1.25, 1.5, 1.25][beat]
            let phrase = sin(2 * Double.pi * root * time) * 0.34
                + sin(2 * Double.pi * root * 1.5 * time) * 0.20
                + sin(2 * Double.pi * root * 2 * time) * 0.10
                + sin(2 * Double.pi * root * 3 * melody * time) * 0.045
            let slowPulse = 0.77 + 0.23 * sin(2 * Double.pi * time / 6)
            let value = Float(phrase * slowPulse) * 0.075
            channels[0][frame] = value
            channels[1][frame] = value
        }
        return buffer
    }

    private func makeFormat() -> AVAudioFormat {
        AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    }
}
