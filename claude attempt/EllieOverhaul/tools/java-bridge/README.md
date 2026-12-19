# Ellie Overhaul — ZombieBuddy Java transport

This replaces the Python file-polling HTTP bridge with an asynchronous Java HTTP client exposed to Lua by ZombieBuddy.

## Verified against the supplied ZombieBuddy JAR

The implementation targets ZombieBuddy **2.3.4**. Its loader requires these entries in the versioned mod's `mod.info`:

```ini
require=\GirlfriendMod,\ZombieBuddy
loadModAfter=\GirlfriendMod,\ZombieBuddy
javaJarFile=media/java/client/EllieOverhaul.jar
javaPkgName=com.eternalcruelty.ellie.bridge
zbVersionMin=2.3.4
```

The Java class is annotated with `@Exposer.LuaClass` and exposes `EllieLLMSubmit`,
`EllieLLMPoll`, and `EllieLLMAvailable` as Lua globals. The worker thread only
performs HTTP work; Lua polls results on the game thread.

## Build requirements

- JDK 25
- Gradle 9.1 or newer (Java 25 toolchain support)
- The same ZombieBuddy 2.3.4 JAR used by the game
- The Project Zomboid Java libraries for the installed Build 42 version (the
  Kahlua `LuaMethod` annotation is supplied by the game, not ZombieBuddy)

From PowerShell, in this directory:

```powershell
gradle build -PzombieBuddyJar="C:\Path\To\ZombieBuddy.jar" -PpzJavaDir="C:\Path\To\ProjectZomboid\java"
```

The `pzJavaJar` argument can point directly to the supplied `projectzomboid.jar`.
Alternatively, use `-PpzJavaDir` for a directory containing the game's Java JAR dependencies.
The Java 25 compiler reads the game's version-69 classes; `--release 17` keeps the
bridge output compatible with Java 17 bytecode. The output is:

```
build/libs/EllieOverhaul.jar
```

Copy that file to:

```
Contents/mods/EllieOverhaul/42/media/java/client/EllieOverhaul.jar
```

The matching `mod.info` entries are already committed. Do not enable the new
transport until this JAR has been built and copied into the mod folder.

## Runtime behavior

- Requests use `{endpoint}/v1/chat/completions`.
- `stream=false`, temperature 0.9, a 300-second request timeout, and
  `reasoning_effort=none` are used.
- The UI's `local` model setting maps to the Aurum 4B model installed in the
  current development setup. An explicitly selected model is passed through.
- Chat history is persisted by endpoint, model, and conversation ID in
  `Zomboid/Lua/EllieLLM_chat_history_java.txt`. The previous Python bridge's
  JSON history file is left untouched but is not imported by this first Java
  transport version.
- The Python bridge files are no longer read by the new Lua transport.

## Validation status

The supplied ZombieBuddy and Project Zomboid JARs contain the required compile-time
classes. A final JAR has not yet been built in this environment because it only has
JDK 21 and no Gradle installation; Java 25 and Gradle 9.1+ are required to compile
against the Project Zomboid version-69 classes. The game has not been launched for
an integration test. Keep a backup of the save before first testing.
