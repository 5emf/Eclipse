# Menu sound pack

Drop audio files into `assets/sounds/incoming/` and push (any branch). The "Import menu sounds"
workflow converts them to .ogg, puts them in `assets/sounds/pack/` and lists them in
`assets/sounds/pack_v1.json`. Eclipse downloads that list at start-up and plays these sounds for
every player, in every UI style except Sword Art Online. A player's own file of the same name in
their executor's `Eclipse/sounds` folder still wins on their screen.

File names (upload prefixes such as `cdadd2d4-` are fine; .wav .mp3 .ogg .flac .m4a .aac .opus):

| Name | Plays when |
|---|---|
| Menu_Move | the pointer goes onto a button |
| Menu_Select | a button is clicked |
| Menu_Denied | an error / refusal note |
| Menu_Open | a window (or the whole UI) opens |
| Menu_Close | a window (or the whole UI) closes |
| Menu_Previous | a page / tab button going back |
| Menu_Next | a page / tab button going forward |
| Information | any other note |

Drop only some of them to replace just those; the others keep their current file. Each sound is
cut to 6 seconds and its metadata removed. `assets/sounds/pack/import_log.txt` says what happened.
Only put sounds here that you are allowed to share: the repository is public.
