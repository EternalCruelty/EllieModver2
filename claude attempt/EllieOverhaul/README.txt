Ellie Overhaul for Girlfriend Mod - v0.2.0

INSTALL
1. Copy Contents/mods/EllieOverhaul into %USERPROFILE%/Zomboid/mods/.
2. Enable Girlfriend Mod (In the Spirit of Kate) and Ellie Overhaul. Ellie Overhaul loads after it.
3. Start a test save first. This project targets Project Zomboid Build 42.

ELLIE / COMPANION RULES
Ellie is the 14-year-old Part I character. Interactions are strictly platonic.
Kissing, hugging, lap interactions, massages and shared-bed interactions are disabled.
The available social activities are friendly greetings, dancing and simple games.

THE F5 WINDOW
The dialogue window opens a few seconds after a game starts (turn this off with its checkbox).
Top: local LLM endpoint, Connect button and live connection status.
A horizontal rule separates the endpoint from the dialogue source selector.
Dialogue sources: bundled Ellie dialogue (offline) or local LLM generation.
F5 can be rebound in Options > Mods > Ellie Overhaul.

LOCAL LLM (SINGLEPLAYER)
1. Start a local OpenAI-compatible llama server, for example:
   llama-server -m your-model.gguf --port 8080
2. Run tools/run_bridge.bat (or: python tools/ellie_llm_bridge.py).
   Python 3 is required. Leave the bridge running while you play.
   Optional custom folder: --dir "D:/path/to/Zomboid/Lua"
3. In the F5 window, enter the server endpoint (default http://localhost:11434) and press Connect.
4. Wait for Connected, select Local LLM, then press Apply.
Generated lines are requested in the background. If the bridge or server is unavailable,
the bundled Ellie dialogue is used instead. The game and bridge communicate through files
in Zomboid/Lua; the bridge sends requests to the local server.

WARDROBE
Press F6 (rebindable in Options > Mods > Ellie Overhaul) to open the normal wardrobe. You can also right-click near Ellie and choose Ellie: Wardrobe.
Normal mode: clothes and make-up from your inventory/bags and containers within 3 tiles
of you or Ellie. Items are transferred from their source container when successfully equipped.
Floor items are intentionally excluded because world-item transfer needs separate handling.
Debug mode: all registered clothing items are listed; the mod creates new instances rather
than consuming source items. Enable it in Options > Mods > Ellie Overhaul or use game debug mode.
The window includes a rotating 3D preview, body slots, item list, texture variants and tint options.
Enter a preset name and use Save preset / Load preset to reuse outfits in future saves. Presets are stored in Zomboid/Lua, outside individual save folders. Apply outfits, reset the preview, or return items previously given to Ellie.

LIMITATIONS / TESTING
The mod depends on the original Girlfriend Mod framework and its Build 42 APIs.
Static code review does not replace an in-game test. Test on a backup save first.
If something fails, include console.txt and the exact action that caused it.


LLM CHAT
- Press T to open the singleplayer Ellie chat window. Press Return to send a message.
- The chat key can be changed in Options > Mods > Ellie Overhaul.
- Chat history is stored locally in Zomboid/Lua/EllieLLM_chat_history.json.
- History is reused only for the same normalized LLM endpoint, model, and Ellie conversation.
- The bridge keeps the personality instruction with the saved conversation and retains the most recent 20 exchanges.
- OpenAI-compatible chat-completions APIs are stateless, so the bridge must include saved conversation context with each request. The system instruction is stored once in the history, not duplicated as a new message each turn.
