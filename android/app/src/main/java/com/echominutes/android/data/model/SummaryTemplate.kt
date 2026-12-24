package com.echominutes.android.data.model

/** 纪要模板：决定总结输出的章节结构与侧重点。与 iOS SummaryTemplate 完全一致。 */
data class SummaryTemplate(
    val id: String,
    val name: String,
    val tagline: String,
    val chineseSections: List<String>,
    val englishSections: List<String>,
    val chineseGuidance: String,
    val englishGuidance: String
) {
    companion object {
        const val generalId = "general"

        val all: List<SummaryTemplate> = listOf(
            SummaryTemplate(
                id = generalId,
                name = "通用会议",
                tagline = "适合大多数会议与讨论",
                chineseSections = listOf("核心结论", "关键议题", "待办事项", "风险与疑问", "笔记与附件关联"),
                englishSections = listOf("Key Conclusions", "Key Topics", "Action Items", "Risks & Open Questions", "Notes & Attachment Links"),
                chineseGuidance = "「核心结论」用 2–4 条要点给出当前最重要的结论；「关键议题」按议题归纳讨论要点、不同观点与依据；「待办事项」使用复选框列表；「风险与疑问」列出未决问题、分歧与风险；「笔记与附件关联」说明笔记和附件补充、修正或支撑了哪些结论。",
                englishGuidance = "Use 2–4 bullets for the most important conclusions under Key Conclusions; group discussion points, differing views and evidence by topic under Key Topics; use checkbox bullets for Action Items; list unresolved questions, disagreements and risks under Risks & Open Questions; explain how notes and attachments add to, correct or support conclusions under Notes & Attachment Links."
            ),
            SummaryTemplate(
                id = "weekly",
                name = "项目周会",
                tagline = "进展、阻塞与下周计划",
                chineseSections = listOf("本周进展", "关键数据与里程碑", "问题与阻塞", "下周计划", "待办事项", "笔记与附件关联"),
                englishSections = listOf("This Week's Progress", "Key Metrics & Milestones", "Issues & Blockers", "Next Week's Plan", "Action Items", "Notes & Attachment Links"),
                chineseGuidance = "「本周进展」按项目或负责人归纳已完成事项；「关键数据与里程碑」只记录明确出现的数字、日期和里程碑；「问题与阻塞」写清影响与需要谁支持；「下周计划」列出计划事项；「待办事项」使用复选框列表并注明负责人、截止时间与依据。",
                englishGuidance = "Summarize completed work by project or owner under This Week's Progress; record only explicitly mentioned numbers, dates and milestones under Key Metrics & Milestones; state impact and required support under Issues & Blockers; list planned work under Next Week's Plan; use checkbox bullets with owner, due date and source under Action Items."
            ),
            SummaryTemplate(
                id = "retrospective",
                name = "项目复盘",
                tagline = "目标、结果、根因与改进",
                chineseSections = listOf("目标回顾", "结果与数据", "做得好的", "待改进的", "根因分析", "改进行动", "笔记与附件关联"),
                englishSections = listOf("Goals Review", "Results & Data", "What Went Well", "What to Improve", "Root Cause Analysis", "Improvement Actions", "Notes & Attachment Links"),
                chineseGuidance = "「目标回顾」复述原定目标；「结果与数据」对照目标列出实际结果；「做得好的」与「待改进的」分别归纳；「根因分析」区分现象与原因，不臆测；「改进行动」使用复选框列表并注明负责人、截止时间与依据。",
                englishGuidance = "Restate original goals under Goals Review; compare actual results against goals under Results & Data; summarize What Went Well and What to Improve separately; distinguish symptoms from causes under Root Cause Analysis without speculation; use checkbox bullets with owner, due date and source under Improvement Actions."
            ),
            SummaryTemplate(
                id = "interview",
                name = "访谈调研",
                tagline = "背景、观点、痛点与洞察",
                chineseSections = listOf("受访者背景", "核心观点与洞察", "需求与痛点", "关键原话", "待验证假设", "后续行动", "笔记与附件关联"),
                englishSections = listOf("Interviewee Background", "Key Views & Insights", "Needs & Pain Points", "Notable Quotes", "Hypotheses to Validate", "Next Steps", "Notes & Attachment Links"),
                chineseGuidance = "「受访者背景」只写材料中出现的身份与背景信息；「核心观点与洞察」提炼受访者的判断与理由；「需求与痛点」区分显性需求与潜在痛点；「关键原话」保留 2–5 句有信息量的原话并标注时间戳；「待验证假设」列出需要后续验证的判断；「后续行动」使用复选框列表。",
                englishGuidance = "Under Interviewee Background include only stated identity and background; distill judgments and reasoning under Key Views & Insights; separate explicit needs from latent pain points under Needs & Pain Points; keep 2–5 informative verbatim quotes with timestamps under Notable Quotes; list judgments needing validation under Hypotheses to Validate; use checkbox bullets under Next Steps."
            ),
            SummaryTemplate(
                id = "lecture",
                name = "课堂讲座",
                tagline = "知识框架、概念与重点",
                chineseSections = listOf("主题与知识框架", "核心概念与定义", "重点与示例", "疑问与延伸", "复习与待办", "笔记与附件关联"),
                englishSections = listOf("Topic & Knowledge Framework", "Core Concepts & Definitions", "Key Points & Examples", "Questions & Extensions", "Review & To-Dos", "Notes & Attachment Links"),
                chineseGuidance = "「主题与知识框架」先给出本段内容的整体结构；「核心概念与定义」用简洁准确的语言解释概念；「重点与示例」记录老师强调的重点、案例与推导；「疑问与延伸」记录未解决的问题与值得延伸阅读的方向；「复习与待办」使用复选框列表。",
                englishGuidance = "Outline the overall structure under Topic & Knowledge Framework; explain concepts concisely and accurately under Core Concepts & Definitions; capture emphasized points, cases and derivations under Key Points & Examples; record unresolved questions and further reading under Questions & Extensions; use checkbox bullets under Review & To-Dos."
            ),
            SummaryTemplate(
                id = "review",
                name = "方案评审",
                tagline = "方案要点、评审意见与结论",
                chineseSections = listOf("评审对象与目标", "方案要点", "评审意见", "风险与依赖", "评审结论", "待办事项", "笔记与附件关联"),
                englishSections = listOf("Subject & Goals", "Proposal Highlights", "Review Feedback", "Risks & Dependencies", "Review Decision", "Action Items", "Notes & Attachment Links"),
                chineseGuidance = "「评审对象与目标」说明评审的是什么、要达成什么；「方案要点」提炼被评审方案的核心设计；「评审意见」区分认可、建议修改与明确反对，并注明提出者；「风险与依赖」列出技术、资源、进度等风险；「评审结论」写清通过、有条件通过、驳回或待定；「待办事项」使用复选框列表。",
                englishGuidance = "State what is reviewed and its goals under Subject & Goals; distill the proposal's core design under Proposal Highlights; under Review Feedback separate endorsements, suggested changes and objections, attributing speakers; list technical, resource and schedule risks under Risks & Dependencies; state approved, conditionally approved, rejected or pending under Review Decision; use checkbox bullets under Action Items."
            ),
            SummaryTemplate(
                id = "training",
                name = "培训宣讲",
                tagline = "知识点、流程与实操",
                chineseSections = listOf("培训主题", "关键知识点", "流程与实操要点", "常见问题", "行动与练习", "笔记与附件关联"),
                englishSections = listOf("Training Topic", "Key Takeaways", "Process & Practice", "Frequently Asked Questions", "Actions & Exercises", "Notes & Attachment Links"),
                chineseGuidance = "「培训主题」概括培训目标与适用对象；「关键知识点」按逻辑顺序列出必须掌握的内容；「流程与实操要点」还原步骤、注意事项与易错点；「常见问题」记录现场问答；「行动与练习」使用复选框列表。",
                englishGuidance = "Summarize the training goal and audience under Training Topic; list must-know content in logical order under Key Takeaways; reconstruct steps, cautions and common mistakes under Process & Practice; record live Q&A under Frequently Asked Questions; use checkbox bullets under Actions & Exercises."
            ),
            SummaryTemplate(
                id = "client",
                name = "客户拜访",
                tagline = "需求、方案、异议与下一步",
                chineseSections = listOf("客户背景与目标", "需求与痛点", "方案与价值点", "异议与风险", "商务与决策链", "下一步行动", "笔记与附件关联"),
                englishSections = listOf("Client Background & Goals", "Needs & Pain Points", "Solution & Value Proposition", "Objections & Risks", "Commercials & Decision Chain", "Next Steps", "Notes & Attachment Links"),
                chineseGuidance = "「客户背景与目标」只写材料中出现的信息；「需求与痛点」区分业务需求与个人诉求；「方案与价值点」对应需求说明我方给出的方案与价值；「异议与风险」记录客户顾虑、竞品与障碍；「商务与决策链」记录预算、时间、决策角色等明确信息；「下一步行动」使用复选框列表并注明负责人和时间。",
                englishGuidance = "Include only stated information under Client Background & Goals; separate business needs from personal priorities under Needs & Pain Points; map stated needs to our solution and value under Solution & Value Proposition; capture concerns, competitors and obstacles under Objections & Risks; record only explicit budget, timing and decision roles under Commercials & Decision Chain; use checkbox bullets with owner and timing under Next Steps."
            )
        )

        val general: SummaryTemplate = all[0]

        fun template(id: String): SummaryTemplate = all.firstOrNull { it.id == id } ?: general
    }
}
