# Audio and sound effects

All bundled sounds are CC0. Credits are in `CREDITS.md` and `Resources/CREDITS.txt`.

## Sound packs

`CardSoundSet` (`Sources/GlassSolitaireEngine/Persistence/PlayerProfile.swift`) has two packs. Deck is the default. An older `"classic"` value, or any unknown value, reads as Deck.

| Pack | Folder | Loader |
| --- | --- | --- |
| Deck | `Resources/DeckSounds` | `DeckSounds` (`Sources/GlassSolitaireApp/DeckSounds.swift`) |
| Casino | `Resources/CasinoSounds` | `CasinoSounds` (`Sources/GlassSolitaireApp/CasinoSounds.swift`) |
| Win sounds, shared | `Resources/VictorySounds` | `VictorySoundBank` (`DeckSounds.swift`), clip ids in `VictorySounds` (`Persistence/SoundSettings.swift`) |

`BundledSoundFolder.locate` finds a folder in the app bundle. Development builds may also search the source tree (`AssetLibrary.allowsDevelopmentSearch`).

## Events

`SoundEvent` (`Persistence/SoundSettings.swift`): `deal01` (opening deal), `dealwaste` (draw from stock), `turnwaste` (turn the waste), `move`, `drop`, `victory`, `specialVictory`. `droppair` shares the `drop` settings. `SoundEvent.forClipName(_:)` maps clip names, including `gamewon` and `gamewonSpecial`, to events.

`AppModel.noteMove(_:placedByDrag:)` chooses the event for a committed move:

- Stock deal: `dealwaste`, or `turnwaste` when the label is "Turn the waste".
- Pair or single removal: `droppair` or `drop`.
- Transfer or Accordion move: `drop` when the player dragged and dropped the cards, `move` when the app moved them (double click, click-to-move, VoiceOver, intents).

The opening deal plays only the `deal01` clip. The deal animation's departure and landing cues (`CardMotionSoundCue`) play no sound of their own (`playDealMotionCues(_:)`).

## Settings

`SoundSettings` stores `masterVolume`, `reversedUndoEnabled` (default on), and per-event `SoundEventSettings` (`enabled`, `selection`, `volume`). `selection` is `random` or a clip id. Per-event choices are stored separately for each pack.

Deck defaults: `deal01-4-full-deal`, `dealwaste-5-draw-from-stock`, `turnwaste-4-card-tap`, `drop-2-card-slap`, random moves. Win defaults: `06-steeldrum-subindo` for a win and `03-fanfarra-classica` for a special win. A special win is the first win of a game or a win that beats the previous win of that game in moves or time (`VictorySounds.isSpecialWin`).

Settings > Sound (`SoundSettingsTab` in `SoundSettingsView.swift`) has the on/off switch, the pack picker, reversed undo, and a per-event section (`SoundEventRow`, `SoundClipPopUp`, `SoundVolumeSlider`) with preview and Reset to Defaults. The Game menu has Sound and Sound Pack pickers.

## Playback

`SoundBoard` (`AssetSession.swift`) plays clips with `AVAudioPlayer` and caches players and data.

- `play(_:)` picks a variation for the event, respecting the event settings and volumes, and records `lastStartedClip`.
- `playDeal(duration:)` plays the opening deal. The deal sound takes priority and fades out any playing sound, including a win sound.
- `DealAudioSynthesizer` (`DealAudioSynthesizer.swift`) fits the deal clip to the deal animation length without changing pitch: short deals cut into the ending tail, long deals loop the middle card-flick segment with 32 ms equal-power crossfades. `WAVFile` (`WAVFile.swift`) parses and rewrites PCM WAV data.
- Undo plays the clip recorded for that move backwards (`playReversed(_:)`) when reversed undo is on; otherwise it plays the `undo` clip. Redo plays the recorded clip forward (`playForward(_:)`), or the `redo` clip. `AppModel` records the clip of each move by undo depth in `moveSoundClips`.
- Replay is silent except during auto-complete.

## Silence in the test host

While `WhatsNewRelease.isRunningTests` is true, every `SoundBoard` start path (`play`, `playDeal`, `preview`, `playReversed`, `playForward`) forces the player's volume to 0. There is no opt-in and no exception: the test host never opens audible output. Clip choice, `lastStartedClip`, deal duration, reversed undo and the single-voice counters still run, so audio tests keep the same checks without sound.

`SoundBoard.enabled` and `PlayerProfile.soundEnabled` keep their values, so the Sound switch in Settings and the Game menu behaves as usual. Outside the test host, volume follows the sound settings. `SoundBoard(runningTests: false)` lets a test check that path. `audibleVolumeViolations` / `SoundBoard.audibleVolumeViolationsUnderTest` count any player left above volume 0 under the test host and must stay 0.

## Tests

`Tests/GlassSolitaireAppTests/CC0SoundEngineTests.swift`, `OpeningDealSoundAndReserveTests.swift`, `TestHostSoundMuteTests.swift`.
