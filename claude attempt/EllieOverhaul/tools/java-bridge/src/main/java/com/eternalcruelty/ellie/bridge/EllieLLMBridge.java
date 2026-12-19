package com.eternalcruelty.ellie.bridge;

import me.zed_0xff.zombie_buddy.Exposer.LuaClass;
import se.krka.kahlua.integration.annotations.LuaMethod;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

/** Async Ollama transport. Network workers never call Lua or game APIs. */
@LuaClass(name = "EllieLLMBridge")
public final class EllieLLMBridge {
    private static final long TIMEOUT_SECONDS = 300;
    private static final ExecutorService WORKERS = Executors.newFixedThreadPool(2, r -> {
        Thread thread = new Thread(r, "EllieLLM-HTTP");
        thread.setDaemon(true);
        return thread;
    });
    private static final HttpClient HTTP = HttpClient.newBuilder()
            .connectTimeout(Duration.ofSeconds(10)).executor(WORKERS).build();
    private static final ConcurrentLinkedQueue<Result> RESULTS = new ConcurrentLinkedQueue<>();
    private static final ConcurrentHashMap<String, List<Message>> HISTORY = new ConcurrentHashMap<>();
    private static final Object HISTORY_LOCK = new Object();
    private static final Path HISTORY_FILE = Path.of(System.getProperty("user.home"),
            "Zomboid", "Lua", "EllieLLM_chat_history_java.txt");
    private static boolean historyLoaded;

    private record Result(String id, boolean ok, String value) {}
    private record Message(String role, String content) {}

    private EllieLLMBridge() {}

    @LuaMethod(name = "EllieLLMSubmit", global = true)
    public static boolean submit(String id, String endpoint, String model, String system,
                                 String user, String maxTokens, boolean chat, String conversation) {
        System.out.println("[EllieOverhaul][LLM] submit entered id=" + id
                + " endpoint=" + endpoint + " model=" + model + " chat=" + chat);
        if (blank(id) || blank(endpoint) || blank(model)) {
            System.out.println("[EllieOverhaul][LLM] submit rejected: id, endpoint, or model is blank");
            return false;
        }
        // Preserve the previous bridge's 'local' auto-select behavior for the model installed by this setup.
        if ("local".equalsIgnoreCase(model)) model = "hf.co/2Beyes/Aurum-4B-Uncensored-GGUF:Q4_K_M";
        int tokenLimit;
        try {
            tokenLimit = Math.max(32, Math.min(4096, Integer.parseInt(maxTokens)));
        } catch (Exception ex) {
            System.out.println("[EllieOverhaul][LLM] invalid maxTokens for id=" + id + ": " + safeMessage(ex));
            return false;
        }

        String safeSystem = system == null ? "" : system;
        String safeUser = user == null ? "" : user;
        String key = endpoint.trim().replaceAll("/+$", "").toLowerCase()
                + "|" + model + "|" + (conversation == null ? "" : conversation);
        List<Message> messages = chat
                ? historyFor(key, safeSystem, safeUser)
                : List.of(new Message("system", safeSystem), new Message("user", safeUser));
        String payload = "{\"model\":" + json(model)
                + ",\"messages\":" + messagesJson(messages)
                + ",\"stream\":false,\"temperature\":0.9,\"max_tokens\":" + tokenLimit
                + ",\"reasoning_effort\":\"none\"}";

        HttpRequest request;
        try {
            request = HttpRequest.newBuilder(URI.create(endpoint.replaceAll("/+$", "")
                    + "/v1/chat/completions"))
                    .timeout(Duration.ofSeconds(TIMEOUT_SECONDS))
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(payload, StandardCharsets.UTF_8))
                    .build();
        } catch (Exception ex) {
            System.out.println("[EllieOverhaul][LLM] invalid endpoint for id=" + id + ": " + safeMessage(ex));
            RESULTS.add(new Result(id, false, "Invalid endpoint: " + safeMessage(ex)));
            return true;
        }

        try {
            System.out.println("[EllieOverhaul][LLM] HTTP request starting id=" + id
                    + " url=" + request.uri());
            CompletableFuture<HttpResponse<String>> call = HTTP.sendAsync(
                    request, HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
            call.orTimeout(TIMEOUT_SECONDS, TimeUnit.SECONDS).whenCompleteAsync((response, failure) -> {
                if (failure != null) {
                    System.out.println("[EllieOverhaul][LLM] HTTP request failed id=" + id
                            + ": " + safeMessage(failure));
                    RESULTS.add(new Result(id, false, safeMessage(failure)));
                    return;
                }
                System.out.println("[EllieOverhaul][LLM] HTTP response id=" + id
                        + " status=" + response.statusCode()
                        + " bodyChars=" + (response.body() == null ? 0 : response.body().length()));
                if (response.statusCode() < 200 || response.statusCode() >= 300) {
                    String detail = jsonString(response.body(), "message");
                    String error = blank(detail) ? "HTTP " + response.statusCode() : detail;
                    System.out.println("[EllieOverhaul][LLM] HTTP error id=" + id + ": " + error);
                    RESULTS.add(new Result(id, false, error));
                    return;
                }
                String answer = completionText(response.body());
                if (blank(answer)) {
                    System.out.println("[EllieOverhaul][LLM] response parse failed or content empty id=" + id);
                    RESULTS.add(new Result(id, false, "Server returned no message content"));
                    return;
                }
                if (chat) appendHistory(key, safeSystem, safeUser, answer);
                System.out.println("[EllieOverhaul][LLM] request succeeded id=" + id
                        + " answerChars=" + answer.length());
                RESULTS.add(new Result(id, true, answer));
            }, WORKERS);
            return true;
        } catch (Exception ex) {
            System.out.println("[EllieOverhaul][LLM] request dispatch failed id=" + id
                    + ": " + safeMessage(ex));
            RESULTS.add(new Result(id, false, safeMessage(ex)));
            return true;
        }
    }

    @LuaMethod(name = "EllieLLMPoll", global = true)
    public static String poll() {
        Result result = RESULTS.poll();
        if (result == null) return null;
        System.out.println("[EllieOverhaul][LLM] poll delivering id=" + result.id()
                + " ok=" + result.ok());
        return "id=" + escape(result.id()) + "\n"
                + "ok=" + (result.ok() ? "1" : "0") + "\n"
                + (result.ok() ? "text=" : "error=") + escape(result.value()) + "\nend=1";
    }

    @LuaMethod(name = "EllieLLMAvailable", global = true)
    public static boolean available() {
        return true;
    }

    private static List<Message> historyFor(String key, String system, String user) {
        synchronized (HISTORY_LOCK) {
            loadHistory();
            List<Message> saved = HISTORY.get(key);
            List<Message> messages = new ArrayList<>();
            if (saved == null || saved.isEmpty() || !saved.get(0).content().equals(system)) {
                messages.add(new Message("system", system));
            } else {
                messages.addAll(saved);
            }
            messages.add(new Message("user", user));
            return messages;
        }
    }

    private static void appendHistory(String key, String system, String user, String answer) {
        synchronized (HISTORY_LOCK) {
            loadHistory();
            List<Message> saved = HISTORY.computeIfAbsent(key, ignored -> new ArrayList<>());
            if (saved.isEmpty() || !saved.get(0).content().equals(system)) {
                saved.clear();
                saved.add(new Message("system", system));
            }
            saved.add(new Message("user", user));
            saved.add(new Message("assistant", answer));
            while (saved.size() > 41) saved.remove(1);
            saveHistory();
        }
    }

    private static void loadHistory() {
        if (historyLoaded) return;
        historyLoaded = true;
        if (!Files.isRegularFile(HISTORY_FILE)) return;
        try {
            for (String line : Files.readAllLines(HISTORY_FILE, StandardCharsets.UTF_8)) {
                String[] parts = line.split("\\t", 3);
                if (parts.length != 3) continue;
                String key = new String(Base64.getUrlDecoder().decode(parts[0]), StandardCharsets.UTF_8);
                String value = new String(Base64.getUrlDecoder().decode(parts[2]), StandardCharsets.UTF_8);
                HISTORY.computeIfAbsent(key, ignored -> new ArrayList<>()).add(new Message(parts[1], value));
            }
        } catch (Exception ex) {
            System.err.println("[EllieOverhaul] Chat history read failed: " + safeMessage(ex));
        }
    }

    private static void saveHistory() {
        try {
            Files.createDirectories(HISTORY_FILE.getParent());
            List<String> lines = new ArrayList<>();
            for (var entry : HISTORY.entrySet()) {
                String key = Base64.getUrlEncoder().withoutPadding()
                        .encodeToString(entry.getKey().getBytes(StandardCharsets.UTF_8));
                for (Message message : entry.getValue()) {
                    String value = Base64.getUrlEncoder().withoutPadding()
                            .encodeToString(message.content().getBytes(StandardCharsets.UTF_8));
                    lines.add(key + "\t" + message.role() + "\t" + value);
                }
            }
            Files.write(HISTORY_FILE, lines, StandardCharsets.UTF_8);
        } catch (Exception ex) {
            System.err.println("[EllieOverhaul] Chat history write failed: " + safeMessage(ex));
        }
    }

    private static String messagesJson(List<Message> messages) {
        StringBuilder out = new StringBuilder("[");
        for (int i = 0; i < messages.size(); i++) {
            if (i > 0) out.append(',');
            Message message = messages.get(i);
            out.append("{\"role\":").append(json(message.role()))
                    .append(",\"content\":").append(json(message.content())).append('}');
        }
        return out.append(']').toString();
    }

    private static String completionText(String body) {
        int choices = body.indexOf("\"choices\"");
        int message = choices < 0 ? -1 : body.indexOf("\"message\"", choices);
        return message < 0 ? null : jsonString(body.substring(message), "content");
    }

    private static String jsonString(String source, String key) {
        String marker = "\"" + key + "\"";
        int at = source.indexOf(marker);
        if (at < 0) return null;
        int colon = source.indexOf(':', at + marker.length());
        if (colon < 0) return null;
        int i = colon + 1;
        while (i < source.length() && Character.isWhitespace(source.charAt(i))) i++;
        if (i >= source.length() || source.charAt(i++) != '"') return null;
        StringBuilder out = new StringBuilder();
        while (i < source.length()) {
            char c = source.charAt(i++);
            if (c == '"') return out.toString();
            if (c != '\\') { out.append(c); continue; }
            if (i >= source.length()) return null;
            char e = source.charAt(i++);
            switch (e) {
                case '"', '\\', '/' -> out.append(e);
                case 'b' -> out.append('\b');
                case 'f' -> out.append('\f');
                case 'n' -> out.append('\n');
                case 'r' -> out.append('\r');
                case 't' -> out.append('\t');
                case 'u' -> {
                    if (i + 4 > source.length()) return null;
                    try { out.append((char) Integer.parseInt(source.substring(i, i + 4), 16)); }
                    catch (NumberFormatException ex) { return null; }
                    i += 4;
                }
                default -> out.append(e);
            }
        }
        return null;
    }

    private static String json(String value) {
        StringBuilder out = new StringBuilder("\"");
        for (int i = 0; i < value.length(); i++) {
            char c = value.charAt(i);
            switch (c) {
                case '"' -> out.append("\\\"");
                case '\\' -> out.append("\\\\");
                case '\n' -> out.append("\\n");
                case '\r' -> out.append("\\r");
                case '\t' -> out.append("\\t");
                default -> { if (c < 0x20) out.append(String.format("\\u%04x", (int)c)); else out.append(c); }
            }
        }
        return out.append('"').toString();
    }

    private static String escape(String value) {
        return value.replace("\\", "\\\\").replace("\r", "").replace("\n", "\\n");
    }

    private static boolean blank(String value) {
        return value == null || value.isBlank();
    }

    private static String safeMessage(Throwable error) {
        Throwable cause = error;
        while (cause.getCause() != null && cause.getCause() != cause) cause = cause.getCause();
        String message = cause.getMessage();
        if (blank(message)) message = cause.getClass().getSimpleName();
        return message.length() > 500 ? message.substring(0, 500) : message;
    }
}
