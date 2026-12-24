using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using EchoMinutes.Desktop.Models;

namespace EchoMinutes.Desktop.Services;

/// <summary>可插拔账号同步客户端，遵循 docs/SYNC_API.md。后端暂缓，配置地址与令牌后即可启用。</summary>
public static class AccountSyncService
{
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(60) };

    public static async Task<(int Pushed, int Pulled, string Message)> SyncNow(
        AppSettings settings, MeetingStore store, List<Meeting> local)
    {
        if (!settings.SyncEnabled || string.IsNullOrWhiteSpace(settings.SyncBaseURL))
            return (0, 0, "未启用同步，请先到设置中配置服务地址。");
        var token = SecretStore.Get(SecretStore.SyncTokenKey);
        if (string.IsNullOrWhiteSpace(token)) return (0, 0, "未登录账号，请先填写访问令牌。");

        try
        {
            var root = settings.SyncBaseURL.TrimEnd('/');
            using var req = new HttpRequestMessage(HttpMethod.Get, $"{root}/meetings?limit=50");
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
            using var resp = await Http.SendAsync(req);
            if (!resp.IsSuccessStatusCode) return (0, 0, $"拉取失败（{(int)resp.StatusCode}）");
            var body = await resp.Content.ReadAsStringAsync();
            using var doc = JsonDocument.Parse(body);
            var remote = new List<Meeting>();
            foreach (var el in doc.RootElement.EnumerateArray())
            {
                var m = JsonSerializer.Deserialize<Meeting>(el.GetRawText(), ContractJson.Options);
                if (m != null) remote.Add(m);
            }

            int pulled = 0, pushed = 0;
            var localMap = local.ToDictionary(m => m.Id);
            foreach (var r in remote)
            {
                if (!localMap.TryGetValue(r.Id, out var l)) { store.Upsert(r); pulled++; }
                else if ((r.UpdatedAt ?? DateTime.MinValue) > (l.UpdatedAt ?? DateTime.MinValue))
                {
                    var byId = new Dictionary<string, TranscriptUtterance>();
                    foreach (var u in l.Utterances.Concat(r.Utterances)) byId[u.Id] = u;
                    r.Utterances = byId.Values.OrderBy(u => u.Start).ToList();
                    store.Upsert(r); pulled++;
                }
                else if ((l.UpdatedAt ?? DateTime.MinValue) > (r.UpdatedAt ?? DateTime.MinValue))
                {
                    await Put(root, token, l); pushed++;
                }
            }
            var remoteIds = remote.Select(r => r.Id).ToHashSet();
            foreach (var l in local) if (!remoteIds.Contains(l.Id)) { await Put(root, token, l); pushed++; }
            return (pushed, pulled, $"同步完成：上传 {pushed} 份，下载 {pulled} 份");
        }
        catch (Exception e) { return (0, 0, "同步失败：" + e.Message); }
    }

    private static async Task Put(string root, string token, Meeting m)
    {
        using var req = new HttpRequestMessage(HttpMethod.Put, $"{root}/meetings/{m.Id}");
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        req.Content = new StringContent(JsonSerializer.Serialize(m, ContractJson.Options), Encoding.UTF8, "application/json");
        using var resp = await Http.SendAsync(req);
    }
}
