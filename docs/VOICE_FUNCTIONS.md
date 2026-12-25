# Roblox voice functions Eclipse knows about

Collected from Eclipse's own history (first anti VC ban, commit 0e84049; the V2-only one, f42c526, up to build 321), the
AK Admin dump (branch `ccr-83cbed05-mkflit`), Novoline's calls kept in the first Eclipse files, and M7 V2. Nothing copied.
"Seen in" = that script really calls it; only the owner can confirm what works in a live game.

| Function | What it does | Seen in |
|---|---|---|
| `VoiceChatService:leaveVoice()` / `:joinVoice()` | leave / join the server's voice | first Eclipse bypass (V1 and V2), M7 |
| `VoiceChatService:getInternalGroupId()` / `:getInternalSessionId()` | the voice group / session you are in | AK Admin, before every mute / unmute |
| `VoiceChatService:IsVoiceEnabledForUserIdAsync(id)` | may this account use voice (false after a ban) | Eclipse alts, voice commands |
| `VoiceChatInternal:PublishPause(on)` | your mute: others stop hearing you | all of them |
| `VoiceChatInternal:IsPublishPaused()` | reads that switch | first Eclipse bypass V2 |
| `VoiceChatInternal:SubscribePause(id, on)` | stop hearing one player | Eclipse mute / hide (from Novoline) |
| `VoiceChatInternal.StateChanged` | voice joined / left; the handlers the bypass switches off | all of them |
| `VoiceChatInternal.ParticipantsStateChanged` | who joined, left, talks | Eclipse, Roblox's own scripts |
| `AudioDeviceInput` on the Player | a player's mic: `Muted`, `Volume`, `Active` | AK Admin (hide = Muted + Volume 0), M7 |
| `CoreGui` ... `toggle_mic_mute` > `IntegrationIconFrame` > `IntegrationIcon` > `1` | the top bar's mic picture; `.../MicLight/Muted.png` = muted | first Eclipse bypass, M7 |

## Which handlers the bypass switches off

| Script | Handlers off | Waits |
|---|---|---|
| Eclipse V1 | from the 7th | leave, 3 s, off, 3 s, join |
| **Eclipse V2 (worked up to build 321, used again since 326)** | **from the 7th** | **1 s, leave, 2 s, off, 2 s, join, 1 s** |
| M7 "revised" | from the 8th | leave, 3 s, off, 3 s, join |
| M7 "classic" | all | mic open 4 s, leave, 2 s, off, 1 s, join |
| Eclipse 322-325 | all | the M7 classic order |

Eclipse must not connect to `StateChanged` itself: its handler would be counted (VoiceHold did from build 244 to 325).

## Unmute

AK Admin's unmute closes the switch, waits one second and opens it. Eclipse opens it at once and falls back to AK's order
when `IsPublishPaused` still reads closed after 1.5 s.

## What a live report showed (place 15546218972, build 326)

- `leaveVoice`, `joinVoice`, `getInternalGroupId`, `getInternalSessionId`, `PublishPause`, `IsPublishPaused` all answer.
- Every player has an `AudioDeviceInput` directly in the Player. Nobody reads `Muted` true; quiet players read `Active` false.
- Before the bypass the owner's mic read `Active` true (icon `MicLight/Unmuted0.png`), after joining again `Active` false with
  the publish switch open: `Active` has to be switched on again (M7 does that on each unmute, no older script did).
- `StateChanged` has 7 handlers, none readable as a Lua function; the bypass switches off the 7th.
- An AudioAnalyzer wired to another player's mic connects.

Also in Roblox's API (names from the @rbxts/types typings, not tried): `VoiceChatInternal:JoinByGroupId(id, muted)`, `:Leave()`,
`:GetParticipants()`, `:IsSubscribePaused(id)`, `:SubscribePauseAll(on)`, `:GetMicDevices()`, `.VoiceChatState`,
`VoiceChatService.UseAudioApi`. (`ParticipantsStateChanged` is not in those typings but exists, see below.)

## How Roblox itself switches a mic on (client 0.751.0.7511605, scripts and full API dump published by MaximumADHD/Roblox-Client-Tracker; read, not copied)

- The server owns `AudioDeviceInput.Active`. The client asks for it with the RemoteEvent `RobloxReplicatedStorage.SetUserActive`:
  `FireServer(true)` / `FireServer(false)`; the server sets `Active` on that player's mic devices and it comes back to everyone.
- When voice ends (also when the bypass leaves) Roblox's client sends `false`. After joining again it sends `true` from its state
  handler, the one the bypass switches off, so the mic stayed `Active` false. Setting `Active` only on the client was undone within
  0.1 s in the owner's log, together with the publish switch.
- So: unmute = `PublishPause(false)` + `SetUserActive(true)`, mute = `PublishPause(true)` + `SetUserActive(false)` (build 329).
- `ParticipantsStateChanged` is real (script security): its third argument lists `isMuted`, `isMutedLocally`, `isSignalActive`,
  `subscriptionCompleted`, `subscriptionFailed`. `PlayerMicActivitySignalChange` gives `{ isActive }` for your own mic.
- `VoiceChatService:rejoinVoice()` exists; `leaveVoice` can take a `VoiceClientLeaveReasons`.
- Members the typings do not show, on the mic device: `IsReady`, `Streaming`, `MutedByLocalUser`, `DictationEnabled`, `EchoCancellation`,
  `GainControl`, `NoiseSuppression`. `MC.API` in Eclipse.lua holds the whole list and `vc debug` looks each one up.
- Roblox's voice manager takes your mic off its list of users when voice ends and puts it back on "Joined". If it misses that (the
  bypass disables the handler in between), it closes the mic as soon as the server says it records, and its own mic button is ignored.
  Build 330 therefore tells the disabled handler about the rejoin before it goes quiet for good.

## How the others build their voice UI (read for build 332)

| | M7 V2 | AK Admin | Eclipse 332 |
|---|---|---|---|
| Needs the bypass | no, every switch works alone | no UI, only `mute` / `unmute` | no with "Always show it" |
| Icons above heads | AudioAnalyzer per mic, 5 times a second, 42 studs, click = mute | - | the same idea, 10 times a second, 80 studs, plus voice's own talking flag |
| Self mute | sets the device's Muted and Active on this PC and the publish switch | publish switch | Roblox's own button, publish switch, server remote |
| Deafen | everyone + yourself | - | the same, and your mic comes back as it was |
| Status | banner "SELF MUTED / TALKING 00:12" | - | draggable button with state, clock and your level |
| Someone joins while deafened | muted at once | - | muted within half a second |
