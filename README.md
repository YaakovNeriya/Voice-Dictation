# Voice Dictation Assistant for Ubuntu

A lightweight, blazing-fast, and robust voice dictation tool built for Linux environments (tuned for Ubuntu Wayland/X11). It harnesses Google Chrome's built-in Web Speech API for highly accurate speech-to-text conversion and seamlessly pastes the dictated text into your active window.

## Features
- **Toggle Workflow:** Press your global shortcut once to open the dictation bubble. Press it again to instantly finish dictating, close the bubble, and paste the text.
- **Auto-Close:** Automatically finalizes the text and closes the window after a configurable period of silence.
- **Smart Voice Commands:** Control the dictation entirely with your voice! 
  - Delete the last word (e.g., `"מחק מילה"`)
  - Clear all text (e.g., `"מחק הכל"`)
  - Paste and press Enter instantly (e.g., `"שלח הודעה"`)
  - Close without saving (e.g., `"בטל מלל"`)
- **Punctuation Support:** Automatically replaces words like "נקודה" with `.` and "רד שורה" with `\n` (new line) seamlessly.
- **Debug Mode:** See exactly how the speech engine is interpreting your words, making it easy to find transcription errors and add them to your synonym lists.
- **No API Keys Required:** Uses the browser's native engine, meaning it's completely free and unlimited.

## Dependencies
This tool relies on standard Linux utilities to manage window focus and clipboard manipulation:
- `google-chrome`: The core engine for the Web Speech API.
- `wmctrl`: For bringing the dictation window to the front and ensuring it is "always on top".
- `ydotool`: For simulating keystrokes to paste text (`ctrl+v`) and press Enter in Wayland.
- `wl-clipboard` (specifically `wl-copy`): For copying the dictated text to the clipboard under Wayland (falls back to `xclip` if on X11).
- `python3`: Runs a lightweight, ephemeral local HTTP server for fast inter-process communication.

## Installation & Setup
1. Download this repository to a permanent location (e.g., `~/scripts/Voice_conversion`).
2. Make the main wrapper script executable:
   ```bash
   chmod +x run_dictation.sh
   ```
3. Set up a global keyboard shortcut in Ubuntu:
   - Go to **Settings > Keyboard > Custom Shortcuts** (or Keyboard Shortcuts).
   - Add a new shortcut (e.g., `Super + Q`).
   - Set the command to the absolute path of the script, for example:
     `/home/yaakov/Personal folder/scripts/Voice_conversion/run_dictation.sh`

## Configuration (`config.js`)
All settings are externalized in the `config.js` file for easy customization. You don't need to know how to code to tweak the tool.
- **Timers:** 
  - `silenceTimerMs`: Time (in ms) of silence required before the engine forcefully finalizes a sentence.
  - `closeTimerMs`: Total time (in ms) of silence before the window auto-closes and pastes the text.
- **Commands & Punctuation:** You can add as many synonyms as you want to the arrays inside `COMMANDS` to make the system more resilient to transcription errors.
- **Debug Mode:** Set `debugMode: 1` to paste both the raw and processed transcripts side-by-side.

## How it works under the hood
1. The bash script spins up an ephemeral Python server with a dynamic port.
2. It launches an "app-mode" Chrome window containing the `dictation_bubble.html` UI.
3. The JavaScript UI processes the incoming voice stream, executes commands, and sends the final string to the Python server via a POST request.
4. The server drops the text into a temporary file and exits.
5. The bash wrapper script detects the server exit, reads the text, copies it to the clipboard, and simulates a `Ctrl+V` keypress using `ydotool` on the previously active window.
