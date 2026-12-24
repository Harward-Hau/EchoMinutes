using EchoMinutes.Desktop.Models;

namespace EchoMinutes.Desktop.Services;

/// <summary>与 iOS / Android PromptBuilder 对齐的提示词与上下文构造。</summary>
public static class PromptBuilder
{
    public static List<Dictionary<string, object>> Summary(Meeting m, RealtimeOptions options)
    {
        var t = m.SummaryTemplate;
        var sections = string.Join("\n", t.ChineseSections.Select(s => "## " + s));
        var system = $"你是一名专业的中英双语会议纪要助手。请输出更新后的完整会议纪要（不是增量片段），使用「{t.Name}」模板，固定使用以下二级标题（顺序不变）：\n{sections}\n\n" +
            $"写作要求：\n- 使用简体中文，保留关键人名、数字、日期与英文术语。\n- {t.ChineseGuidance}\n" +
            "- 行动项统一使用复选框：- [ ] 事项（负责人：…；截止：…；依据：…）；未知写「未提及」。\n" +
            "- 必须结合现场笔记与附件，标注「笔记」或「附件：文件名」；不得编造。\n- 只输出 Markdown 正文，不要代码块围栏与额外说明。";
        var lines = new List<string>
        {
            "【会议信息】", $"标题：{m.DisplayMeetingTitle}", $"时间：{MeetingStore.MeetingDocuments.Full(m.CreatedAt)}",
            $"已录制时长：{MeetingStore.MeetingDocuments.Dur(m.Duration)}", $"发言人：{m.SpeakerList}", "",
            "【已有纪要】", string.IsNullOrWhiteSpace(m.Summary) ? "（尚无，请根据以下材料生成完整纪要）" : m.Summary, "",
            "【发言记录】",
            string.Join("\n", m.Utterances.TakeLast(80).Select(u => $"{MeetingStore.MeetingDocuments.Range(u.Start, u.End)} {m.DisplayName(u.SpeakerId)}：{u.Text}"))
                is { Length: > 0 } ut ? ut : "（暂无发言记录）", "",
            "【现场笔记】", string.IsNullOrWhiteSpace(m.Notes) ? "（暂无）" : Trim(m.Notes, 6000), "",
            "【附件信息】",
            m.Attachments.Count == 0 ? "（暂无）" : string.Join("\n\n", m.Attachments.Select(a => $"### 附件：{a.FileName}\n摘录：{Trim(a.ExtractedText, 2500)}"))
        };
        return Msg(system, string.Join("\n", lines));
    }

    public static List<Dictionary<string, object>> QA(Meeting m, string question)
    {
        var system = "你是会议助手，只能依据下面提供的会议材料回答用户问题。回答简洁、准确、可执行；引用原文标注时间戳，引用附件标注文件名。若材料中没有答案，明确回答「材料中未提及」，不要编造。\n\n" +
            $"【会议名称】{m.DisplayMeetingTitle}\n【纪要】\n{(string.IsNullOrWhiteSpace(m.Summary) ? "（尚未生成纪要）" : Trim(m.Summary, 6000))}\n\n" +
            "【原文（节选）】\n" + string.Join("\n", m.Utterances.TakeLast(60).Select(u =>
                $"{MeetingStore.MeetingDocuments.Range(u.Start, u.End)} {m.DisplayName(u.SpeakerId)}：{Trim(u.Text, 500)}")) + "\n\n" +
            "【现场笔记】\n" + (string.IsNullOrWhiteSpace(m.Notes) ? "（暂无）" : Trim(m.Notes, 4000)) + "\n\n" +
            "【附件】\n" + (m.Attachments.Count == 0 ? "（暂无）" : string.Join("\n", m.Attachments.Select(a => $"《{a.FileName}》：{Trim(a.ExtractedText, 1500)}")));
        return Msg(system, question);
    }

    public static List<Dictionary<string, object>> Titles(Meeting m)
    {
        var system = "你是会议标题编辑。请根据纪要与原文，分别概括两个简短、具体、便于检索的标题，各不超过 18 个汉字；不要引号、句号或 Markdown；只输出两行，格式严格如下：\n纪要标题：...\n原文标题：...";
        var user = $"【会议名称】{m.DisplayMeetingTitle}\n【纪要】{Trim(m.Summary, 3000)}\n【原文节选】\n" +
            string.Join("\n", m.Utterances.Take(12).Select(u => $"{MeetingStore.MeetingDocuments.Ts(u.Start)} {Trim(u.Text, 300)}")) +
            $"\n【现场笔记】{Trim(m.Notes, 800)}";
        return Msg(system, user);
    }

    public static (string Minutes, string Transcript) ParseTitles(string raw)
    {
        string minutes = "", transcript = "";
        foreach (var line in raw.Split('\n'))
        {
            var t = line.Trim();
            if (t.StartsWith("纪要标题：")) minutes = t[5..].Trim();
            if (t.StartsWith("原文标题：")) transcript = t[5..].Trim();
        }
        return (minutes, transcript);
    }

    private static List<Dictionary<string, object>> Msg(string system, string user) => new()
    {
        new() { ["role"] = "system", ["content"] = system },
        new() { ["role"] = "user", ["content"] = user }
    };

    private static string Trim(string s, int limit) => s.Length <= limit ? s : s[..limit] + "…";
}
