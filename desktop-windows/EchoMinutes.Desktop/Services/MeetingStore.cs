using System.Text;
using EchoMinutes.Desktop.Models;

namespace EchoMinutes.Desktop.Services;

/// <summary>本机资料库：每份会议独立目录保存 meeting.json / minutes.md / transcript.md / Attachments/，与移动端 1:1 对齐。</summary>
public sealed class MeetingStore
{
    private static string RootDir => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "EchoMinutes", "Meetings");

    public string DirectoryFor(string id)
    {
        var d = Path.Combine(RootDir, id);
        Directory.CreateDirectory(d);
        return d;
    }

    public List<Meeting> LoadAll()
    {
        if (!Directory.Exists(RootDir)) return new();
        var list = new List<Meeting>();
        foreach (var dir in Directory.EnumerateDirectories(RootDir))
        {
            var json = Path.Combine(dir, "meeting.json");
            if (!File.Exists(json)) continue;
            try
            {
                var m = JsonSerializer.Deserialize<Meeting>(File.ReadAllText(json), ContractJson.Options);
                if (m != null) list.Add(m);
            }
            catch { /* 跳过损坏记录 */ }
        }
        return list.OrderByDescending(m => m.CreatedAt).ToList();
    }

    public Meeting Upsert(Meeting meeting)
    {
        meeting.UpdatedAt = DateTime.UtcNow;
        var folder = DirectoryFor(meeting.Id);
        File.WriteAllText(Path.Combine(folder, "meeting.json"),
            JsonSerializer.Serialize(meeting, ContractJson.Options), Encoding.UTF8);
        File.WriteAllText(Path.Combine(folder, "minutes.md"), MeetingDocuments.MinutesMarkdown(meeting), Encoding.UTF8);
        File.WriteAllText(Path.Combine(folder, "transcript.md"), MeetingDocuments.TranscriptMarkdown(meeting), Encoding.UTF8);
        return meeting;
    }

    public void Delete(string id)
    {
        var dir = Path.Combine(RootDir, id);
        if (Directory.Exists(dir)) Directory.Delete(dir, true);
    }

    public string ExportDir => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Documents", "EchoMinutes");

    public static class MeetingDocuments
    {
        public static string Full(DateTime dt) => dt.ToLocalTime().ToString("yyyy-MM-dd HH:mm:ss");
        public static string Ts(double sec)
        {
            var t = Math.Max(0, (int)Math.Round(sec));
            return $"{t / 60:D2}:{t % 60:D2}";
        }
        public static string Range(double s, double e) => $"{Ts(s)}–{Ts(e)}";
        public static string Dur(double sec)
        {
            var t = Math.Max(0, (int)Math.Round(sec));
            var h = t / 3600; var m = t % 3600 / 60; var s = t % 60;
            return h > 0 ? $"{h} 小时 {m} 分 {s} 秒" : m > 0 ? $"{m} 分 {s} 秒" : $"{s} 秒";
        }
        public static string MinutesMarkdown(Meeting m)
        {
            var lines = new List<string>
            {
                $"# {m.DisplayMinutesTitle}", "",
                $"- 会议：{m.DisplayMeetingTitle}",
                $"- 模板：{m.SummaryTemplate.Name}",
                $"- 时长：{Dur(m.Duration)}",
                $"- 发言人：{m.SpeakerList}", "",
                $"> 说明：本文件为会议纪要，与《{m.DisplayTranscriptTitle}》分开保存。", "", "---", "",
                string.IsNullOrWhiteSpace(m.Summary) ? "（尚未生成纪要）" : m.Summary.Trim(), "",
                "---", "", "## 现场笔记", "",
                string.IsNullOrWhiteSpace(m.Notes) ? "（无）" : m.Notes.Trim(), "",
                "## 附件信息", ""
            };
            if (m.Attachments.Count == 0) lines.Add("（无附件）");
            else foreach (var a in m.Attachments)
                lines.Add($"### {a.FileName}（{a.Kind}，{a.ByteSize} 字节）\n摘录：{(a.ExtractedText.Length > 600 ? a.ExtractedText[..600] : a.ExtractedText)}\n");
            return string.Join("\n", lines);
        }
        public static string TranscriptMarkdown(Meeting m)
        {
            var lines = new List<string>
            {
                $"# {m.DisplayTranscriptTitle}", "",
                $"- 会议：{m.DisplayMeetingTitle}",
                $"- 时间：{Full(m.CreatedAt)}",
                $"- 时长：{Dur(m.Duration)}",
                $"- 发言人：{m.SpeakerList}", "", "---", ""
            };
            if (m.Utterances.Count == 0) { lines.Add("（本次会议没有识别到发言内容。）"); return string.Join("\n", lines); }
            foreach (var u in m.Utterances)
            {
                lines.Add($"### {Range(u.Start, u.End)} · {m.DisplayName(u.SpeakerId)} · {u.LanguageBadge}");
                lines.Add(u.Text);
                lines.Add("");
                if (!string.IsNullOrWhiteSpace(u.Translation)) lines.Add($"> 译文：{u.Translation}");
                lines.Add("");
            }
            return string.Join("\n", lines);
        }
    }
}
