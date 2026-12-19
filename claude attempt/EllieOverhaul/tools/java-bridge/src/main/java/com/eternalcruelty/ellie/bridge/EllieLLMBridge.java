package com.eternalcruelty.ellie.bridge;

import se.krka.kahlua.integration.annotations.LuaMethod;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Async Ollama/OpenAI-compatible transport exposed to Kahlua by ZombieBuddy.
 *
 * The worker thread performs network I/O only. Lua polls completed results on
 * the game thread, so callbacks and UI/game APIs are never touched by a worker.
 */
public final class EllieLLMBridge {
    private static final long REQUEST_TIMEOUT_SECONDS = 300;
    private static final ExecutorService WORKERS = Executors.newFixedThreadPool(2, r -> {
        Thread t = new Thread(r, "EllieLLM-HTTP");
        t.setDaemon(true);
        return t;
    });
    private static final HttpClient HTTP = HttpClient.newBuilder()
            .connectTimeout(Duration.ofSeconds(10))
            .executor(WORKERS)
            .build();
    private static final ConcurrentLinkedQueue<Result> RESULTS = new ConcurrentLinkedQueue<>();
    private static final AtomicBoolean CLOSED = new AtomicBoolean(false);

    private EllieLLMBridge() {}

    private record Result(String id, boolean ok, String value) {}

    @LuaMethod(name = "EllieLLMSubmit", global = true)
    public static boolean submit(String id, String endpoint, String model,
                                 String system, String user, String maxTokens) {
        if (id == null || id.isBlank() || endpoint == null || endpoint.isBlank()
                || model == null || model.isBlank()) return false;
        final int tokenLimit;
        try {
            tokenLimit = Math.max(32, Math.min(4096, Integer.parseInt(maxTokens)));
        } catch (Exception ignored) {
            return false;
        }

        String url = endpoint.replaceAll("/+$", "") + "/v1/chat/completions";
        String payload = "{"
                + "\"model\":" + json(model) + ","
                + "\"messages\":["
                + "{\"role\":\"system\",\"content\":" + json(system == null ? "" : system) + "},"
                + "{\"role\":\"user\",\"content\":" + json(user == null ? "" : user) + "}"
                + "],"
                + "\"stream\":false,"
                + "\"temperature\":0.9,"
                + "\"max_tokens\":" + tokenLimit + ","
                + "\"reasoning_effort\":\"none\""
                + "}";

        HttpRequest request;
        try {
            request = HttpRequest.newBuilder(URI.create(url))
                    .timeout(Duration.ofSeconds(REQUEST_TIMEOUT_SECONDS))
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(payload, StandardCharsets.UTF_8))
                    .build();
        } catch (Exception e) {
            RESULTS.add(new Result(id, false, "Invalid endpoint: " + safeMessage(e)));
            return true;
        }

        try {
            CompletableFuture<HttpResponse<String>> future = HTTP.sendAsync(
                    request, HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
            future.orTimeout(REQUEST_TIMEOUT_SECONDS, TimeUnit.SECONDS)
                    .whenCompleteAsync((response, failure) -> {
                        if (failure != null) {
                            RESULTS.add(new Result(id, false, safeMessage(failure)));
                            return;
                        }
                        int status = response.statusCode();
                        if (status < 200 || status >= 300) {
                            String detail = jsonString(response.body(), "message");
                            if (detail == null || detail.isBlank()) detail = "HTTP " + status;
                            RESULTS.add(new Result(id, false, detail));
                            return;
                        }
                        String answer = completionText(response.body());
                        if (answer == null || answer.isBlank()) {
                            RESULTS.add(new Result(id, false, "The server returned no message content"));
                        } else {
                            RESULTS.add(new Result(id, true, answer));
                        }
                    }, WORKERS);
            return true;
        } catch (Exception e) {
            RESULTS.add(new Result(id, false, safeMessage(e)));
            return true;
        }
    }

    /** Returns one completed response in the Lua file-protocol format, or nil. */
    @LuaMethod(name = "EllieLLMPoll", global = true)
    public static String poll() {
        Result result = RESULTS.poll();
        if (result == null) return null;
        return "id=" + escape(result.id()) + "\n"
                + "ok=" + (result.ok() ? "1" : "0") + "\n"
                + (result.ok() ? "text=" : "error=") + escape(result.value()) + "\n"
                + "end=1";
    }

    @LuaMethod(name = "EllieLLMAvailable", global = true)
    public static boolean available() {
        return !CLOSED.get();
    }

    private static String completionText(String body) {
        // Locate choices[0].message.content without depending on a third-party JSON library.
        int choices = body.indexOf("\"choices\"");
        if (choices < 0) return null;
        int message = body.indexOf("\"message\"", choices);
        if (message < 0) return null;
        return jsonString(body.substring(message), "content");
    }

    private static String jsonString(String json, String key) {
        String marker = "\"" + key + "\"";
        int keyAt = json.indexOf(marker);
        if (keyAt < 0) return null;
        int colon = json.indexOf(':', keyAt + marker.length());
        if (colon < 0) return null;
        int i = colon + 1;
        while (i < json.length() && Character.isWhitespace(json.charAt(i))) i++;
        if (i >= json.length() || json.charAt(i) != '"') return null;
        i++;
        StringBuilder out = new StringBuilder();
        while (i < json.length()) {
            char c = json.charAt(i++);
            if (c == '"') return out.toString();
            if (c != '\\') {
                out.append(c);
                continue;
            }
            if (i >= json.length()) return null;
            char e = json.charAt(i++);
            switch (e) {
                case '"', '\\', '/' -> out.append(e);
                case 'b' -> out.append('\b');
                case 'f' -> out.append('\f');
                case 'n' -> out.append('\n');
                case 'r' -> out.append('\r');
                case 't' -> out.append('\t');
                case 'u' -> {
                    if (i + 4 > json.length()) return null;
                    try {
                        out.append((char) Integer.parseInt(json.substring(i, i + 4), 16));
                    } catch (NumberFormatException ex) {
                        return null;
                    }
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
                default -> {
                    if (c < 0x20) out.append(String.format("\\u%04x", (int) c));
                    else out.append(c);
                }
            }
        }
        return out.append('"').toString();
    }

    private static String escape(String value) {
        return value.replace("\\", "\\\\").replace("\r", "")
                .replace("\n", "\\n");
    }

    private static String safeMessage(Throwable error) {
        Throwable cause = error;
        while (cause.getCause() != null && cause.getCause() != cause) cause = cause.getCause();
        String message = cause.getMessage();
        if (message == null || message.isBlank()) message = cause.getClass().getSimpleName();
        return message.length() > 500 ? message.substring(0, 500) : message;
    }
}
