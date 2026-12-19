# Ellie Overhaul Java transport

This is the ZombieBuddy-backed replacement for the Python/file-based Ollama bridge.

## Requirements

- Project Zomboid Build 42
- Java 25 JDK
- ZombieBuddy 3.x
- Gradle
- The local Project Zomboid Java directory and the installed ZombieBuddy JAR

## Build

From this directory, run PowerShell:

```powershell
$env:JAVA_HOME = "C:\Path\To\JDK-25"
gradle build -PzombieBuddyJar="C:\Path\To\ZombieBuddy.jar" -PpzJavaDir="C:\Path\To\ProjectZomboid\Contents\Java"
```

The output is `build/libs/EllieOverhaul.jar`. Copy it to the Ellie mod's
`42/media/java/EllieOverhaul.jar`.

The Java API exposes these global Lua functions through ZombieBuddy:

- `EllieLLMAvailable()`
- `EllieLLMSubmit(id, endpoint, model, system, user, maxTokens)`
- `EllieLLMPoll()`

`EllieLLMSubmit` starts an asynchronous request to
`{endpoint}/v1/chat/completions`. The Java worker never calls Lua or game UI
code. Lua polls `EllieLLMPoll` on `Events.OnTick` and handles the result there.

## Important

The JAR must be built and installed before adding `javaJarFile` to the shipped
`mod.info`. This source project does not include ZombieBuddy or Project
Zomboid binaries. The bridge has not yet been validated inside the game; test
with a backup save before replacing the current Python bridge.
