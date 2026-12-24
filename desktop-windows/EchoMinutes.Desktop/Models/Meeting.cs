using System.Text.Json;
using System.Text.Json.Serialization;

namespace EchoMinutes.Desktop.Models;

/// <summary>与 iOS Meeting / Android Meeting 完全一致的 meeting.json v1 契约。</summary>
public static class ContractJson
{
    public static readonly JsonSerializerOptions Options = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        PropertyNameCaseInsensitive = true,
        WriteIndented = true,
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull
    };
}

public enum TitleMode { auto, custom }
public enum AttachmentKind { pdf, text, image, other }

public sealed class MeetingAttachment
{
    public string Id { get; set; } = Guid.NewGuid().ToString();
    public string FileName { get; set; } = "";
    public string StoredFileName { get; set; } = "";
    public AttachmentKind Kind { get; set; } = AttachmentKind.other;
    public string ExtractedText { get; set; } = "";
    public int ByteSize { get; set; }
    public DateTime AddedAt { get; set; } = DateTime.UtcNow;
    public string? ThumbnailData { get; set; }
}

public sealed class TranscriptUtterance
{
    public string Id { get; set; } = Guid.NewGuid().ToString();
    public double Start { get; set; }
    public double End { get; set; }
    public string SpeakerId { get; set; } = "S1";
    public string Text { get; set; } = "";
    public string Language { get; set; } = "und";
    public string? Translation { get; set; }
    public string LanguageBadge => Language switch
    {
        "zh" => "中", "en" => "EN", "mixed" => "中/EN", _ => "—"
    };
}

public sealed class Meeting
{
    public string Id { get; set; } = Guid.NewGuid().ToString();
    public string Title { get; set; } = "未命名会议";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? UpdatedAt { get; set; }
    public double Duration { get; set; }
    public string? AudioFileName { get; set; }
    public List<TranscriptUtterance> Utterances { get; set; } = new();
    public string Notes { get; set; } = "";
    public List<MeetingAttachment> Attachments { get; set; } = new();
    public string Summary { get; set; } = "";
    public DateTime? SummaryUpdatedAt { get; set; }
    public Dictionary<string, string> SpeakerNames { get; set; } = new();
    public string? ProviderName { get; set; }
    public string? ModelName { get; set; }
    public string TemplateId { get; set; } = "general";
    public bool IsFavorite { get; set; }
    public string MinutesTitle { get; set; } = "会议纪要";
    public TitleMode MinutesTitleMode { get; set; } = TitleMode.auto;
    public string TranscriptTitle { get; set; } = "录音原文";
    public TitleMode TranscriptTitleMode { get; set; } = TitleMode.auto;
    public DateTime? TitlesUpdatedAt { get; set; }

    [JsonIgnore] public string DisplayMeetingTitle => string.IsNullOrWhiteSpace(Title) ? "未命名会议" : Title.Trim();
    [JsonIgnore] public string DisplayMinutesTitle => string.IsNullOrWhiteSpace(MinutesTitle) ? "会议纪要" : MinutesTitle.Trim();
    [JsonIgnore] public string DisplayTranscriptTitle => string.IsNullOrWhiteSpace(TranscriptTitle) ? "录音原文" : TranscriptTitle.Trim();
    [JsonIgnore] public SummaryTemplate SummaryTemplate => SummaryTemplate.ByID(TemplateId);

    [JsonIgnore]
    public List<string> SpeakerIDs
    {
        get
        {
            var seen = new HashSet<string>();
            var result = new List<string>();
            foreach (var u in Utterances)
                if (seen.Add(u.SpeakerId)) result.Add(u.SpeakerId);
            return result;
        }
    }

    public string DisplayName(string speakerId)
    {
        if (SpeakerNames.TryGetValue(speakerId, out var custom) && !string.IsNullOrWhiteSpace(custom)) return custom.Trim();
        if (speakerId.StartsWith("S") && int.TryParse(speakerId[1..], out var n)) return $"发言人 {n}";
        return string.IsNullOrEmpty(speakerId) ? "发言人" : speakerId;
    }

    [JsonIgnore]
    public string SpeakerList
    {
        get
        {
            var names = SpeakerIDs.Select(DisplayName).ToList();
            return names.Count == 0 ? "（未识别）" : names.Count <= 8 ? string.Join("、", names) : string.Join("、", names.Take(8)) + $" 等 {names.Count} 人";
        }
    }

    [JsonIgnore]
    public string ListSnippet
    {
        get
        {
            if (!string.IsNullOrWhiteSpace(Summary))
            {
                var plain = Summary.Replace("#", "").Replace("**", "").Replace("- [ ]", "")
                    .Replace("-", "").Replace("\n", " ").Replace("  ", " ").Trim();
                return plain.Length > 90 ? plain[..90] : plain;
            }
            if (Utterances.Count > 0) return Utterances[^1].Text.Length > 90 ? Utterances[^1].Text[..90] : Utterances[^1].Text;
            if (!string.IsNullOrWhiteSpace(Notes)) return Notes.Trim().Length > 90 ? Notes.Trim()[..90] : Notes.Trim();
            return "暂无内容";
        }
    }
}

public sealed class SummaryTemplate
{
    public string ID { get; init; } = "general";
    public string Name { get; init; } = "通用会议";
    public string ChineseGuidance { get; init; } = "";
    public List<string> ChineseSections { get; init; } = new();

    public static readonly SummaryTemplate General = new()
    {
        ID = "general", Name = "通用会议",
        ChineseSections = new() { "核心结论", "关键议题", "待办事项", "风险与疑问", "笔记与附件关联" },
        ChineseGuidance = "「核心结论」用 2–4 条要点；「关键议题」按议题归纳；「待办事项」用复选框；「风险与疑问」列出未决问题；「笔记与附件关联」说明笔记与附件如何支撑结论。"
    };

    public static readonly List<SummaryTemplate> All = new()
    {
        General,
        new() { ID = "weekly", Name = "项目周会",
            ChineseSections = new() { "本周进展", "关键数据与里程碑", "问题与阻塞", "下周计划", "待办事项", "笔记与附件关联" },
            ChineseGuidance = "按项目或负责人归纳进展，只记录明确出现的数字与日期，待办用复选框并注明负责人与截止。" },
        new() { ID = "retrospective", Name = "项目复盘",
            ChineseSections = new() { "目标回顾", "结果与数据", "做得好的", "待改进的", "根因分析", "改进行动", "笔记与附件关联" },
            ChineseGuidance = "对照目标列出结果，区分现象与原因不臆测，改进行动用复选框。" },
        new() { ID = "interview", Name = "访谈调研",
            ChineseSections = new() { "受访者背景", "核心观点与洞察", "需求与痛点", "关键原话", "待验证假设", "后续行动", "笔记与附件关联" },
            ChineseGuidance = "只写材料出现的背景，保留 2–5 句关键原话并标注时间戳，区分显性需求与潜在痛点。" },
        new() { ID = "lecture", Name = "课堂讲座",
            ChineseSections = new() { "主题与知识框架", "核心概念与定义", "重点与示例", "疑问与延伸", "复习与待办", "笔记与附件关联" },
            ChineseGuidance = "先给整体结构，准确解释概念，记录重点案例与推导，待办用复选框。" },
        new() { ID = "review", Name = "方案评审",
            ChineseSections = new() { "评审对象与目标", "方案要点", "评审意见", "风险与依赖", "评审结论", "待办事项", "笔记与附件关联" },
            ChineseGuidance = "区分认可、建议修改与明确反对并注明提出者，写清评审结论，待办用复选框。" },
        new() { ID = "training", Name = "培训宣讲",
            ChineseSections = new() { "培训主题", "关键知识点", "流程与实操要点", "常见问题", "行动与练习", "笔记与附件关联" },
            ChineseGuidance = "按逻辑顺序列出知识点，还原步骤与易错点，记录现场问答。" },
        new() { ID = "client", Name = "客户拜访",
            ChineseSections = new() { "客户背景与目标", "需求与痛点", "方案与价值点", "异议与风险", "商务与决策链", "下一步行动", "笔记与附件关联" },
            ChineseGuidance = "只写材料出现的信息，对应需求说明方案价值，下一步行动注明负责人与时间。" }
    };

    public static SummaryTemplate ByID(string id) => All.FirstOrDefault(t => t.ID == id) ?? General;
}
