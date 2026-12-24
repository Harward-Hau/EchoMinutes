using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using EchoMinutes.Desktop.Models;

namespace EchoMinutes.Desktop.Services;

/// <summary>OpenAI 兼容 Chat Completions 客户端（非流式 + SSE 流式）+ 云端 ASR。</summary>
public sealed class ChatClient
{
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(300) };

    public static string? Endpoint(string raw)
    {
        var s = raw.Trim();
        if (!Uri.TryCreate(s, UriKind.Absolute, out var u)) return null;
        if (u.Scheme != "http" && u.Scheme != "https") return null;
        var path = u.AbsolutePath.TrimEnd('/');
        if (!path.EndsWith("/chat/completions", StringComparison.OrdinalIgnoreCase)) path += "/chat/completions";
        var builder = new UriBuilder(u) { Path = path };
        return builder.Uri.ToString();
    }

    private static void ApplyAuth(HttpRequestMessage req, ProviderConfig p)
    {
        var key = p.ApiKey.Trim();
        if (p.AuthStyle == AuthStyle.bearer) req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", key);
        else if (p.AuthStyle == AuthStyle.apiKeyHeader) req.Headers.TryAddWithoutValidation("api-key", key);
    }

    public static async Task<string> Complete(ProviderConfig p, List<Dictionary<string, object>> messages)
    {
        var url = Endpoint(p.BaseURL) ?? throw new Exception("接口地址无效，请检查 Base URL。");
        if (p.AuthStyle != AuthStyle.none && string.IsNullOrWhiteSpace(p.ApiKey)) throw new Exception("缺少 API Key，请在设置中填写。");
        using var req = new HttpRequestMessage(HttpMethod.Post, url);
        req.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("application/json"));
        ApplyAuth(req, p);
        var body = JsonSerializer.Serialize(new { model = p.Model, messages, stream = false });
        req.Content = new StringContent(body, Encoding.UTF8, "application/json");
        using var resp = await Http.SendAsync(req);
        var text = await resp.Content.ReadAsStringAsync();
        if (!resp.IsSuccessStatusCode) throw new Exception($"模型服务错误（{(int)resp.StatusCode}）：{ErrText(text, (int)resp.StatusCode)}");
        using var doc = JsonDocument.Parse(text);
        var content = doc.RootElement.GetProperty("choices")[0].GetProperty("message").GetProperty("content");
        return content.ValueKind == JsonValueKind.String ? content.GetString() ?? "" : "";
    }

    public static async Task Stream(ProviderConfig p, List<Dictionary<string, object>> messages, Action<string> onDelta)
    {
        if (!p.SupportsStreaming) { onDelta(await Complete(p, messages)); return; }
        var url = Endpoint(p.BaseURL) ?? throw new Exception("接口地址无效");
        using var req = new HttpRequestMessage(HttpMethod.Post, url);
        req.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("text/event-stream"));
        ApplyAuth(req, p);
        var body = JsonSerializer.Serialize(new { model = p.Model, messages, stream = true });
        req.Content = new StringContent(body, Encoding.UTF8, "application/json");
        using var resp = await Http.SendAsync(req, HttpCompletionOption.ResponseHeadersRead);
        var text = await resp.Content.ReadAsStringAsync();
        if (!resp.IsSuccessStatusCode) throw new Exception($"模型服务错误（{(int)resp.StatusCode}）：{ErrText(text, (int)resp.StatusCode)}");
        foreach (var raw in text.Split('\n'))
        {
            var line = raw.Trim();
            if (!line.StartsWith("data:")) continue;
            var payload = line[5..].Trim();
            if (payload == "[DONE]") break;
            try
            {
                using var doc = JsonDocument.Parse(payload);
                var delta = doc.RootElement.GetProperty("choices")[0].GetProperty("delta");
                if (delta.TryGetProperty("content", out var c) && c.ValueKind == JsonValueKind.String)
                    onDelta(c.GetString() ?? "");
            }
            catch { /* 忽略非标准行 */ }
        }
    }

    /// <summary>云端语音转写（兼容 OpenAI /audio/transcriptions verbose_json）。</summary>
    public static async Task<(List<TranscriptUtterance> Utterances, string Language)> Transcribe(
        ProviderConfig p, string audioPath, string fileName)
    {
        if (!p.HasAsr) throw new Exception("未配置语音转写接口，请在「设置 → 模型服务」填写 ASR 接口。");
        using var form = new MultipartFormDataContent();
        var bytes = await File.ReadAllBytesAsync(audioPath);
        var fileContent = new ByteArrayContent(bytes);
        fileContent.Headers.ContentType = new MediaTypeHeaderValue(Mime(fileName));
        form.Add(fileContent, "file", fileName);
        form.Add(new StringContent(string.IsNullOrWhiteSpace(p.AsrModel) ? "whisper-1" : p.AsrModel), "model");
        form.Add(new StringContent("verbose_json"), "response_format");
        form.Add(new StringContent("segment"), "timestamp_granularities[]");
        using var req = new HttpRequestMessage(HttpMethod.Post, p.AsrEndpoint.Trim()) { Content = form };
        ApplyAuth(req, p);
        using var resp = await Http.SendAsync(req);
        var text = await resp.Content.ReadAsStringAsync();
        if (!resp.IsSuccessStatusCode) throw new Exception($"语音转写失败（{(int)resp.StatusCode}）：{ErrText(text, (int)resp.StatusCode)}");
        using var doc = JsonDocument.Parse(text);
        var root = doc.RootElement;
        var lang = root.TryGetProperty("language", out var l) ? l.GetString() ?? "und" : "und";
        var list = new List<TranscriptUtterance>();
        if (root.TryGetProperty("segments", out var segs) && segs.ValueKind == JsonValueKind.Array)
        {
            foreach (var s in segs.EnumerateArray())
            {
                var t = s.TryGetProperty("text", out var tv) ? tv.GetString()?.Trim() ?? "" : "";
                if (string.IsNullOrEmpty(t)) continue;
                var start = s.TryGetProperty("start", out var sv) ? sv.GetDouble() : 0;
                var end = s.TryGetProperty("end", out var ev) ? ev.GetDouble() : start;
                list.Add(new TranscriptUtterance { Start = start, End = Math.Max(start, end), SpeakerId = "S1", Text = t, Language = Detect(t) });
            }
        }
        else if (root.TryGetProperty("text", out var full) && !string.IsNullOrWhiteSpace(full.GetString()))
        {
            var t = full.GetString()!.Trim();
            list.Add(new TranscriptUtterance { Start = 0, End = 0, SpeakerId = "S1", Text = t, Language = Detect(t) });
        }
        return (list, lang);
    }

    private static string Detect(string t) =>
        System.Text.RegularExpressions.Regex.IsMatch(t, "[\u3400-\u9FFF]")
            ? (System.Text.RegularExpressions.Regex.IsMatch(t, "[A-Za-z]") ? "mixed" : "zh")
            : (System.Text.RegularExpressions.Regex.IsMatch(t, "[A-Za-z]") ? "en" : "und");

    private static string Mime(string name) => Path.GetExtension(name).ToLowerInvariant() switch
    {
        ".m4a" or ".mp4" or ".aac" => "audio/mp4",
        ".mp3" => "audio/mpeg",
        ".wav" => "audio/wav",
        ".ogg" => "audio/ogg",
        ".flac" => "audio/flac",
        _ => "audio/mpeg"
    };

    private static string ErrText(string raw, int status)
    {
        try
        {
            using var doc = JsonDocument.Parse(raw);
            var root = doc.RootElement;
            if (root.TryGetProperty("error", out var e))
                return (e.ValueKind == JsonValueKind.Object && e.TryGetProperty("message", out var m) ? m.GetString() : e.GetString()) ?? $"HTTP {status}";
            if (root.TryGetProperty("message", out var msg)) return msg.GetString() ?? $"HTTP {status}";
        }
        catch { }
        return raw.Length > 260 ? raw[..260] : (string.IsNullOrEmpty(raw) ? $"HTTP {status}" : raw);
    }
}
