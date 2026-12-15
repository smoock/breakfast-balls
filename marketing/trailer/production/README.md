# Breakfast Balls launch trailer

This 40-second edit uses the game at e220348 and the portraits in `game/assets/portraits`. The opening miss, retry and final putt belong to one round on Golden Hour. Rory’s drive on Amen & Eggs and Jon’s bunker save on Pink Sunday are intercut between the retry and putt.

The MP4 is 1920 × 1080 at 60 fps with 48 kHz stereo AAC. The JPEG is a separate YouTube thumbnail. The optional SRT describes music and sound effects. There is no dialogue. Keep the caption file separate when uploading the MP4.

## Edit and render

On the production Mac, use an imported checkout of the Godot 4.7.2 project, a graphics display, Python 3 with NumPy, Node 22, FFmpeg with libx264 and ffprobe. The title uses Shrikhand under the included OFL license and Avenir Next from macOS.

Run `bash marketing/trailer/production/render.sh` from the project root with the `GODOT` environment variable set to your Godot executable if it is outside PATH. This rebuilds the MP4 and thumbnail using the supplied WAV. It installs the canvas renderer in a scratch folder, outside the game dependencies. Allow about 2 GB of temporary storage. Set `CUT` to a new absolute folder to keep multiple versions. The default is `/private/tmp/bbcut`. Use `--reuse-frames` only after a complete capture with the same camera file.

- `scout.gd` tests eight physical shots, including alternate outcomes. `camera.gd` samples the simulation, retimes the action and directs the camera. The film adds lighting, focus, a dimple shader, spray and a close-up finish to the ball dropping into the cup. The four-way montage combines separate turns for the trailer.
- `cut.cjs` draws the titles, mascot, transitions, cards and thumbnail. After capture, run `NODE_PATH=/private/tmp/bbcut/node_modules node marketing/trailer/production/cut.cjs 345 840 2130` to inspect individual frames with the default scratch folder.
- `Second Serving.wav` is the 24-bit music master. The original composition is in G major at 120 BPM. Open `score.mid` in a DAW to edit the arrangement. The exact sound in `score.py` requires the individual GarageBand and Logic instrument samples installed on the production Mac. Running that script replaces the WAV and MIDI.
- `foley.py` synthesizes the individual effects in `/private/tmp/bbfoley`. `mix.py` places the cues and writes the final stereo mix into the scratch folder.

## Creative references

The [Golf With Your Friends launch trailer](https://www.youtube.com/watch?v=no_IUGXGFEI) informed the ball-following shots and playful feature copy. The [Untitled Goose Game launch trailer](https://www.youtube.com/watch?v=5OrLdnOUEkY) was a reference for visual comedy. The [Hades launch trailer](https://www.youtube.com/watch?v=Bz8l935Bv0Y) inspired the move from character art into gameplay and the final title reveal. No footage, artwork or music from these trailers is used.
