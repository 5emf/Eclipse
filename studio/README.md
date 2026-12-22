# Eclipse for Roblox Studio

This is an opt-in Studio client for an experience you control. It packages the small marked launcher in the repository's Eclipse.lua plus four modules. It does not run the legacy runtime. Its panels, settings, performance switch and audio controls apply to this client only.

## Install

1. Download [Eclipse.rbxmx](Eclipse.rbxmx) with GitHub's **Download raw file** button.
2. In Studio, insert the file under **StarterPlayer → StarterPlayerScripts**. Check that **Eclipse** is a LocalScript with **EclipseAccess** underneath, and that **Audio**, **Core** and **View** sit inside that module. Install one copy. Do not import the entire root script.
3. Playtest. In Voice, type `start a timer for 10 seconds` and choose **Run command**. Hide the window and restore it from the bottom bar.
4. For live recognition, publish your own experience, enable its microphone setting, and set **VoiceChatService → UseAudioApi** to **Enabled**. Use a voice-eligible account with microphone permission. If voice chat should not broadcast in your experience, review **EnableDefaultVoice** and any custom voice routing before using the mic. Eclipse does not change those settings.
5. Select **Start mic → Start listening**. Speak a short phrase, pause and wait for recognition. **Stop** disconnects Eclipse recognition only. Your existing game chat may still be live. Check Roblox's own microphone control to mute it.

See Roblox's [speech recognition guide](https://create.roblox.com/docs/tutorials/use-case-tutorials/audio/speech-to-text) and [audio objects and voice list](https://create.roblox.com/docs/audio/objects).

## What to say

Start each spoken command with **Eclipse**. Typed commands accept the same phrases without the wake word. No chat text or script commands are executed.

| Try | Result |
| --- | --- |
| Open settings, open voice, open accessibility, open speak, open social | Open a panel |
| Enable performance mode, disable performance mode | Update this dashboard at 1 Hz or 4 Hz |
| Start a timer, start a timer for two minutes, cancel timer | Default 5 minutes, accepts integer seconds or minutes up to one hour |
| Switch to my podcast profile, reset my audio settings | Apply the Podcast or Standard Speak and caption settings |
| Hide interface, show interface, conversation mode | Collapse or restore panels. Conversation keeps captions on |
| Captions on, captions off, start dictation, stop dictation | Control your own subtitles and notepad |
| Stop playback, stop listening | Clear playback or disconnect recognition |

Command matching is English only. For timers use digits, one through ten, fifteen, twenty, thirty, or sixty. The access panel shows the last recognized utterance, a rolling word count and a manual refresh of the most recent 24 activity events. WPM is approximate, especially for languages without spaces. The panel can be hidden without stopping the microphone. Activity entries do not retain transcripts.

## Speak and Social

- Choose a voice, save favorites and tag phrases by language or collection. Select the collection button to cycle categories. **Play / queue** previews locally, using the selected voice without automatic translation. Each entry remembers its playback settings. A full queue holds ten entries including the active one. **Cancel** removes that line. **Stop and clear** destroys playback. A timeout releases stalled items after two minutes. Roblox availability, moderation and service limits apply.
- Pronunciation rules replace individual English words before synthesis. The final request must fit 300 characters. The board holds 40 phrases and sorts by play requests. During local playback Eclipse ignores recognition results except wake-word stop commands. Use headphones or stop listening before Speak to avoid speaker feedback.
- The social dashboard is a personal organizer. Enter a name and note, favorite contacts, record a preferred volume as a reminder, and add willing participants to a plan. Log it to the journal. Participation choices are reminders and never authorize actions. No messages, invites or changes to another player's audio are made.
- All data is session-only. Notes, saved phrases, contacts, journal and preferences disappear when the session ends. No custom remote events, audio files, analytics, HTTP requests or data stores are used. Roblox handles speech recognition and synthesis. Avoid entering sensitive information.

## Build and test

From the repo root, run `node studio/build.mjs` to regenerate the model. The generator extracts only the marked block from Eclipse.lua. The tests are excluded from the model.

To run the offline tests, install `luau-web@1.4.0` in a disposable checkout with `npm install --ignore-scripts --no-save --no-package-lock luau-web@1.4.0`, then run `node studio/tests/run.mjs`. These tests compile all four modules and exercise commands, state, GUI actions and mocked audio. They cannot establish live voice availability, speech accuracy, latency or layout.

For a live acceptance test use a private test experience. Check muted and unavailable states, repeated commands, a spoken timer, note dictation, caption contrast, two queued previews, cancellation, a respawn, then stop recognition. Verify that the app's audio folders disappear without removing the player's existing microphone. Test phone layout and gamepad selection before rollout.
