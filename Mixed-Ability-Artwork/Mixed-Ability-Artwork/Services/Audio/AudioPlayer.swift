//
//  AudioPlayer.swift
//  Mixed-Ability-Artwork
//
//  Created by Kevin Xiao on 6/27/24.
//

import Foundation
import AVFoundation

class AudioPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var isPlaying: Bool = false
    var audioPlayer: AVAudioPlayer?
    
    /// The playback position, or 0 when nothing is loaded.
    var currentTime: TimeInterval { audioPlayer?.currentTime ?? 0 }

    /// Plays `url` from the start, or from `startTime` when given. The audio system
    /// starts on `AudioWork`'s queue, since that can block for seconds.
    func playAudio(url: URL, from startTime: TimeInterval = 0) async {
        let player: AVAudioPlayer? = await AudioWork.run { [weak self] in
            guard (try? Self.activatePlayback()) != nil,
                  let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
            player.delegate = self
            if startTime > 0, startTime < player.duration {
                player.currentTime = startTime
            }
            player.play()
            return player
        }
        audioPlayer = player
        isPlaying = player?.isPlaying ?? false
    }

    private static func activatePlayback() throws {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playback, mode: .default, options: [])
        try audioSession.setActive(true)
    }

    func pause() {
        audioPlayer?.pause()
        isPlaying = false
    }

    /// Continues after `pause()`. Returns false when nothing is loaded.
    @discardableResult
    func resume() async -> Bool {
        guard let player = audioPlayer else { return false }
        isPlaying = await AudioWork.run {
            try? Self.activatePlayback()
            return player.play()
        }
        return true
    }

    func seek(to time: TimeInterval) {
        guard let player = audioPlayer else { return }
        player.currentTime = min(max(0, time), player.duration)
    }
    
    func stopAudio() {
        audioPlayer?.stop()
        audioPlayer = nil
        isPlaying = false
    }
    
    /// The length of the audio file at `url`, without playing it.
    static func duration(of url: URL) -> TimeInterval? {
        try? AVAudioPlayer(contentsOf: url).duration
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        isPlaying = false
    }
}
