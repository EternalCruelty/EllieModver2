Ellie Overhaul (for Girlfriend Mod) - v0.2.0

INSTALL
1. Copy  Contents/mods/EllieOverhaul  into  %USERPROFILE%/Zomboid/mods/
2. Enable "Girlfriend Mod (In the Spirit of Kate)" AND "Ellie Overhaul" (overhaul loads after).

THE F5 WINDOW  (opens by itself a few seconds after a game starts; tick box turns that off)
  Top:     LLM endpoint text box, Connect button, live status.
  Rule:    horizontal line.
  Below:   "Dialogue text": Ellie (shipped) / Original Girlfriend Mod (Emily) / Local LLM (live).
  F5 can be rebound in Options > Mods > Ellie Overhaul.

LOCAL LLM (singleplayer)
  Zomboid's Lua cannot send HTTP POST requests, so a small helper forwards the game's requests:
  1. Start your llama server, e.g.  llama-server -m your-model.gguf --port 8080
  2. Run  tools/run_bridge.bat  (or: python tools/ellie_llm_bridge.py). Python 3 only, nothing to install.
     Keep it open while you play. Custom folder:  --dir "D:/path/to/Zomboid/Lua"
  3. In the F5 window enter the endpoint (default http://localhost:11434) and press Connect.
     Status turns green: "Connected - <model>".
  4. Choose "Local LLM" and press Apply.
  Ellie's lines are generated in the background and played when ready. If one isn't ready (or the server is
  down) the shipped Ellie text plays instead. Menu chats (How are you, Joke, ...) wait up to 20 s for a
  generated line. Small instruct models (7-8B) work fine. Events with no LLM path: intro, gifts, together
  scenes, zombie-sighting warnings, barks (always shipped text).

WARDROBE
  Right-click next to Ellie > "Ellie: Wardrobe".
  Normal mode: pick from clothes and make-up in your inventory/bags and in containers or on the floor within
    3 tiles of you or Ellie. Chosen items are handed to her and leave their container.
  Debug mode: every clothing item in the game is offered and nothing is consumed. It turns on when the game runs
    in debug mode, or by ticking "Wardrobe debug mode" in Options > Mods > Ellie Overhaul.
  Left: rotating 3D preview. Right: slots, items, texture variant, colour. Apply / Reset / Return my clothes /
  Hair, skin, name (the original mod's style window).

TROUBLESHOOTING
  Console prefix: [EllieOverhaul]. Wardrobe or LLM problems: send me console.txt.
