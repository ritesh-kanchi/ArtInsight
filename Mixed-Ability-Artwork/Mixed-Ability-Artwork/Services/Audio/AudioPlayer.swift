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

    /// Plays `url` from the start, or from `startTime` when given.
    func playAudio(url: URL, from startTime: TimeInterval = 0) {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.playback, mode: .default, options: [])
            try audioSession.setActive(true)
            
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.delegate = self
            if startTime > 0, let player = audioPlayer, startTime < player.duration {
                player.currentTime = startTime
            }
            isPlaying = audioPlayer?.play() ?? false
        } catch {
            isPlaying = false
        }
    }

    func pause() {
        audioPlayer?.pause()
        isPlaying = false
    }

    /// Continues after `pause()`. Returns false when nothing is loaded.
    @discardableResult
    func resume() -> Bool {
        guard let player = audioPlayer else { return false }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        isPlaying = player.play()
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
