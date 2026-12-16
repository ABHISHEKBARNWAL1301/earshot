# Earshot

Live meeting transcripts for your AI tools. A small Mac app that writes down what's said in any call and takes screenshots when you ask, so Claude, Cursor, Codex or anything else can read it while the meeting is still going.

- **On-device.** Apple's speech model turns audio into text on your Mac. No API key, no cost, and no audio is saved.
- **Knows who's talking.** Your mic is "Me". Everything your Mac plays is "Them".
- **Plain files.** Every meeting gets its own folder in `~/Meetings`, with `transcript.md` and its screenshots.
- **Works with any AI tool**, through MCP or just the file.
- **Screenshots.** One button, or Control-Option-S from any app. Each one is linked at that moment in the transcript.

## Install

Needs macOS 26 or later and Apple's Command Line Tools (`xcode-select --install`).

```bash
./build.sh
cp -R build/Earshot.app /Applications/
open /Applications/Earshot.app
```

Press **Start**. macOS asks for **Microphone** and **Screen & System Audio Recording**. Earshot listens to the sound, and captures the screen only when you take a screenshot. You may need to reopen the app after allowing them.

## Connect your AI tool

Claude Code:

```bash
claude mcp add --scope user earshot -- /Applications/Earshot.app/Contents/MacOS/Earshot mcp
```

Claude Desktop, Cursor and most others:

```json
{
  "mcpServers": {
    "earshot": {
      "command": "/Applications/Earshot.app/Contents/MacOS/Earshot",
      "args": ["mcp"]
    }
  }
}
```

Then ask: *"What did they just ask, and what should I say?"*

| Tool | What it returns |
|---|---|
| `get_live_transcript` | The latest lines of the meeting happening now |
| `list_meetings` | Saved meetings, newest first |
| `get_meeting` | One full transcript |
| `get_screenshot` | A screenshot, newest first |

No MCP? Read `~/Meetings/live.md`. It exists only while a meeting is being recorded.

## Good to know

- **Tell people you're recording.** Many places require everyone's consent.
- **Sharing your screen?** The panel asks macOS to leave it out, but some versions and apps ignore that. Click the menu bar ear to hide it, or share one window instead of the whole screen.
- **Use headphones** if you can. Without them your mic hears the speakers too. Earshot drops most of those repeats, but not all.
- Pick the meeting's language in the ⋯ menu. Hindi and other Indian languages are supported.

Transcribe an existing audio file:

```bash
/Applications/Earshot.app/Contents/MacOS/Earshot transcribe call.m4a en-IN
```

## License

[MIT](LICENSE)
