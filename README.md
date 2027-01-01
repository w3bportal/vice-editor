# Motion6ix

A replay editor, face mocap and film studio for FasterMP servers, by Vice Republic. It was called Vice Editor before, so the folder and the in-game help still use that name. Record what happens around you while you play, then film it again with your own cameras and save it as a video.

## Before you install

**The editor does not work on the normal FasterMP client.** It needs a client that has the `clips` functions and `camera.place` (listed below). They record the scene, play it back and write the video file. That client is not part of this repository. Without it, the resource loads but does nothing.

Not every feature has been tried in the game yet.

## What it does

- **Record:** `/record` starts and stops a clip.
- **Camera:** place keyframes, follow or look at a target, change field of view, focus, roll and shake.
- **Timeline:** cut between ready-made angles or let Auto Edit do it. Add slow motion, explosions, camera shake, flashes, titles and recorded voices.
- **Scene and Sky:** add props, people with poses, cars, smoke, fog and neon lights. Set the time and weather of the clip.
- **Effects, Filters and Lights:** picture settings, 17 filters and five studio lights.
- **Export:** save a video or a photo. Films have no game sound, only the voices on the timeline.

It works with keyboard and mouse or a controller, in English, Spanish, French and Portuguese. Which tabs and rows appear depends on what the client supports.

## Install

1. Copy the `vice-editor` folder into your server's `resources` folder. Keep the folder name: the client only gives these functions to a resource called `vice-editor`.
2. Restart the server. The resource starts by itself (`autostart = true` in `resource.toml`).

| Command | What it does |
|---|---|
| `/record` | Starts or stops a recording. Holding both sticks (L3 + R3) does the same. |
| `/editor` | Opens the editor. |
| `/photo` | Freezes the moment and opens it in the editor. |

The command names, limits, title phrases and quality levels are in `vice-editor/config.luau`.

The [XEL framework](https://github.com/xel-framework/xel) is optional. With it, the editor also checks that the player has a character and is not cuffed or down. The links to Vice Republic's own scripts (`vice-lang`, `vice-pause`, `vice-tasks`, `txadmin-menu`) are optional too.

## What the client must provide

The editor checks for `clips.record` and `camera.place` when it starts. The other groups switch on more features.

| Functions | Used for |
|---|---|
| `clips.record`, `recording`, `list`, `picture`, `delete` | Recording and managing clips |
| `clips.open`, `loading`, `close`, `play`, `state`, `seen`, `targets`, `target` | Playing a clip back |
| `clips.film`, `film_state`, `film_hold`, `film_stop` | Saving a video |
| `clips.photo`, `photo_state`, `grade`, `dress` | Photo studio, picture settings, cars and people |
| `clips.sky`, `city`, `wear` | Scene and Sky tabs, street life, other clothes |
| `clips.blast` | Explosions |
| `clips.voices`, `voices_ready`, `voice_open`, `voice_go`, `voice_state`, `voice_end`, `voice_list`, `voice_delete` | Voices |
| `clips.faces`, `face_can` | Recorded faces |
| `camera.place`, `camera.mouse` | The editor's camera |

`vice-editor/client.luau` shows how each one is called and what it returns.

## License

Vice Republic's own files are under the [MIT License](LICENSE). You can use, change and share them, also commercially, as long as you keep the copyright notice.

These parts belong to others and keep their own licenses:

| Files | From | License |
|---|---|---|
| `looks.luau`, `pieces.luau` | [XEL framework](https://github.com/xel-framework/xel). In `looks.luau` only a comment about the license was added. Vice Republic changed `pieces.luau` in December 2026: tops, pants and shoes can be taken off (`BARE`, `Pieces.strip`). | LGPL-3.0-or-later: `licenses/LGPL-3.0.txt`, `licenses/GPL-3.0.txt`, `licenses/XEL-NOTICE.txt` |
| Names and hashes in `things.luau` | [Kerosene](https://github.com/ACDevkit/Kerosene) | MIT: `licenses/Kerosene-MIT.txt` |
| Outfit, Barlow Condensed and Mr Dafoe fonts | See the `OFL` files in `vice-editor/ui` | SIL Open Font License |

This is a fan project. It is not made or approved by the game's makers.
