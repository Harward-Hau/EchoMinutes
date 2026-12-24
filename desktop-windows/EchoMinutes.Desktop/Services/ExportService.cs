using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Text;
using EchoMinutes.Desktop.Models;
using EchoMinutes.Desktop.Services;

namespace EchoMinutes.Desktop.Services;

/// <summary>导出 Markdown / RTF / PDF（双版式：纪要信息图头部 + 衬线正文；原文白底衬线连续段落）。
/// PDF 采用 GDI+ 高分渲染并嵌入 JPEG 页，天然支持中文，无需外部字体或第三方库。</summary>
public static class ExportService
{
    public enum PdfKind { Minutes, Transcript, Combined }

    public static string EnsureDir()
    {
        var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Documents", "EchoMinutes");
        Directory.CreateDirectory(dir);
        return dir;
    }

    private static string Safe(string s)
    {
        var invalid = Path.GetInvalidFileNameChars();
        var cleaned = new string(s.Select(c => invalid.Contains(c) || c is '\r' or '\n' ? '_' : c).ToArray());
        return cleaned.Trim().Length > 0 ? cleaned.Trim()[..Math.Min(80, cleaned.Trim().Length)] : "未命名";
    }

    public static string ExportMarkdown(Meeting m)
    {
        var path = Path.Combine(EnsureDir(), Safe($"纪要原文_{m.DisplayMeetingTitle}.md"));
        File.WriteAllText(path, MeetingStore.MeetingDocuments.MinutesMarkdown(m) + "\n\n" + MeetingStore.MeetingDocuments.TranscriptMarkdown(m), Encoding.UTF8);
        return path;
    }

    public static string ExportRtf(Meeting m)
    {
        var sb = new StringBuilder(@"{\rtf1\ansi\ansicpg1252\deff0 {\fonttbl{\f0\fnil Microsoft YaHei;}}\fs22 ");
        sb.Append(Rtf(m.DisplayMinutesTitle, bold: true, size: 30)).Append(@"\par\par");
        foreach (var line in (m.Summary.isBlank() ? "（尚未生成纪要）" : m.Summary).Split('\n'))
        {
            var t = line.Trim();
            if (t.StartsWith("#")) sb.Append(Rtf(t.TrimStart('#', ' '), bold: true, size: 26)).Append(@"\par");
            else if (t.StartsWith("- [ ]") || t.StartsWith("- [x]")) sb.Append(Rtf("☐  " + t[5..].Trim())).Append(@"\par");
            else if (t.StartsWith("- ") || t.StartsWith("• ")) sb.Append(Rtf("•  " + t[2..].Trim())).Append(@"\par");
            else if (t.Length > 0) sb.Append(Rtf(t)).Append(@"\par");
        }
        sb.Append(@"\par\par").Append(Rtf("现场笔记", bold: true, size: 24)).Append(@"\par");
        sb.Append(Rtf(m.Notes.isBlank() ? "（无）" : m.Notes.Trim())).Append(@"\par");
        sb.Append("}");
        var path = Path.Combine(EnsureDir(), Safe($"纪要_{m.DisplayMeetingTitle}.rtf"));
        File.WriteAllText(path, sb.ToString(), Encoding.ASCII);
        return path;
    }

    /// <summary>RTF 标准 Unicode 转义（\uN?），纯 ASCII 输出，Word 可直接正确显示中文。</summary>
    private static string Rtf(string text, bool bold = false, int size = 22)
    {
        var sb = new StringBuilder();
        sb.Append(bold ? @"\b " : "").Append(@"\fs").Append(size).Append(' ');
        foreach (var ch in text)
        {
            if (ch == '\r') continue;
            if (ch == '\n') { sb.Append(@"\par "); continue; }
            if (ch == '\\' || ch == '{' || ch == '}') sb.Append('\\').Append(ch);
            else if (ch < 128) sb.Append(ch);
            else sb.Append(@"\u").Append((int)ch).Append('?');
        }
        if (bold) sb.Append(@"\b0 ");
        return sb.ToString();
    }

    public static string ExportPdf(Meeting m, PdfKind kind)
    {
        const int W = 1240, H = 1754; // A4 @ 150 DPI
        const int margin = 96;
        using var serif = new Font("SimSun", 11.5f);
        using var serifBold = new Font("SimSun", 12.5f, FontStyle.Bold);
        using var sans = new Font("Microsoft YaHei", 10f);
        using var sansBold = new Font("Microsoft YaHei", 13f, FontStyle.Bold);
        using var titleFont = new Font("Microsoft YaHei", 24f, FontStyle.Bold);
        using var brushDark = new SolidBrush(Color.FromArgb(30, 41, 59));
        using var brushMuted = new SolidBrush(Color.FromArgb(100, 116, 139));
        using var brushTeal = new SolidBrush(Color.FromArgb(15, 118, 110));
        using var brushSlate = new SolidBrush(Color.FromArgb(51, 65, 85));
        using var dividerPen = new Pen(Color.FromArgb(226, 232, 240), 1.5f);

        var pages = new List<byte[]>();
        Bitmap? bmp = null;
        Graphics? g = null;
        int y = margin;

        Bitmap NewPage()
        {
            bmp = new Bitmap(W, H, PixelFormat.Format24bppRgb);
            g = Graphics.FromImage(bmp);
            g.Clear(Color.White);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
            y = margin;
            return bmp;
        }
        void FinishPage()
        {
            if (bmp == null) return;
            using var ms = new MemoryStream();
            bmp.Save(ms, ImageFormat.Jpeg);
            pages.Add(ms.ToArray());
            g?.Dispose(); bmp?.Dispose(); g = null; bmp = null;
        }
        void Ensure(int space) { if (y + space > H - margin) { FinishPage(); NewPage(); } }
        void DrawWrapped(string text, Font font, Brush brush, int leading, int indent = 0)
        {
            var maxWidth = W - margin * 2 - indent;
            foreach (var para in text.Split('\n'))
            {
                var line = "";
                foreach (var ch in para)
                {
                    var test = line + ch;
                    if (g!.MeasureString(test, font).Width > maxWidth && line.Length > 0)
                    {
                        Ensure(leading);
                        g.DrawString(line, font, brush, margin + indent, y);
                        y += leading;
                        line = ch.ToString();
                    }
                    else line = test;
                }
                Ensure(leading);
                g!.DrawString(line, font, brush, margin + indent, y);
                y += leading;
            }
        }
        void Divider() { Ensure(24); g!.DrawLine(dividerPen, margin, y, W - margin, y); y += 20; }
        void Heading(string text, int level)
        {
            Ensure(48); y += 10;
            var font = level <= 2 ? sansBold : serifBold;
            DrawWrapped(text, font, level <= 2 ? brushTeal : brushDark, level <= 2 ? 36 : 28);
            y += 6;
        }

        NewPage();

        if (kind == PdfKind.Minutes || kind == PdfKind.Combined)
        {
            Ensure(120); y += 16;
            DrawWrapped(m.DisplayMinutesTitle, titleFont, brushTeal, 44);
            DrawWrapped($"会议：{m.DisplayMeetingTitle}  ·  模板：{m.SummaryTemplate.Name}", sans, brushMuted, 22);
            DrawWrapped($"时长：{MeetingStore.MeetingDocuments.Dur(m.Duration)}  ·  发言人：{m.SpeakerList}", sans, brushMuted, 22);
            DrawWrapped($"时间：{MeetingStore.MeetingDocuments.Full(m.CreatedAt)}", sans, brushMuted, 22);
            Divider();
            var summary = m.Summary.isBlank() ? "（尚未生成纪要）" : m.Summary;
            foreach (var raw in summary.Split('\n'))
            {
                var line = raw.Trim();
                if (line.Length == 0) continue;
                if (line.StartsWith("#")) Heading(line.TrimStart('#', ' '), line.Count(c => c == '#'));
                else if (line == "---") Divider();
                else if (line.StartsWith("- [ ]") || line.StartsWith("- [x]")) DrawWrapped("☐  " + line[5..].Trim(), serif, brushDark, 22, 24);
                else if (line.StartsWith("- ") || line.StartsWith("• ")) DrawWrapped("•  " + line[2..].Trim(), serif, brushDark, 22, 20);
                else if (line.StartsWith("> ")) DrawWrapped("> " + line[2..].Trim(), serif, brushMuted, 20, 20);
                else DrawWrapped(line, serif, brushDark, 22);
            }
            Divider();
            Heading("现场笔记", 2);
            DrawWrapped(m.Notes.isBlank() ? "（无）" : m.Notes.Trim(), serif, brushDark, 22);
            if (m.Attachments.Count > 0)
            {
                Heading("附件信息", 2);
                for (int i = 0; i < m.Attachments.Count; i++)
                {
                    var a = m.Attachments[i];
                    DrawWrapped($"{i + 1}. {a.fileNameSafe()}（{a.Kind}，{a.ByteSize} 字节）", serif, brushDark, 22);
                    if (!string.IsNullOrWhiteSpace(a.ExtractedText))
                        DrawWrapped("摘录：" + (a.ExtractedText.Length > 300 ? a.ExtractedText[..300] : a.ExtractedText), serif, brushMuted, 20, 24);
                }
            }
        }

        if (kind == PdfKind.Combined) { FinishPage(); NewPage(); }

        if (kind == PdfKind.Transcript || kind == PdfKind.Combined)
        {
            Ensure(100); y += 12;
            DrawWrapped(m.DisplayTranscriptTitle, titleFont, brushSlate, 42);
            DrawWrapped($"会议：{m.DisplayMeetingTitle}  ·  时长：{MeetingStore.MeetingDocuments.Dur(m.Duration)}", sans, brushMuted, 22);
            DrawWrapped($"发言人：{m.SpeakerList}", sans, brushMuted, 22);
            Divider();
            if (m.Utterances.Count == 0) DrawWrapped("（本次会议没有识别到发言内容。）", serif, brushDark, 22);
            else foreach (var u in m.Utterances)
            {
                DrawWrapped($"[{MeetingStore.MeetingDocuments.Ts(u.Start)}] {m.DisplayName(u.SpeakerId)}: {u.Text}", serif, brushDark, 22);
                if (!string.IsNullOrWhiteSpace(u.Translation))
                    DrawWrapped("    " + u.Translation, serif, brushMuted, 20, 20);
                y += 6;
            }
        }

        FinishPage();
        var prefix = kind switch { PdfKind.Minutes => "纪要", PdfKind.Transcript => "原文", _ => "纪要原文" };
        var path = Path.Combine(EnsureDir(), Safe($"{prefix}_{m.DisplayMeetingTitle}.pdf"));
        WritePdf(path, pages);
        return path;
    }

    /// <summary>将 JPEG 页序列封装为标准 PDF（连接 /DCTDecode 图像流，含中文内容无需字体嵌入）。</summary>
    private static void WritePdf(string path, List<byte[]> jpegPages)
    {
        using var fs = File.Create(path);
        using var bw = new BinaryWriter(fs);
        var offsets = new List<int>();
        void Write(string s) => bw.Write(Encoding.ASCII.GetBytes(s));

        // 预计算所有页对象 ID：每页占 3 个对象（page / content / image），从 3 开始
        var pageObjIds = Enumerable.Range(0, jpegPages.Count).Select(i => 3 + i * 3).ToList();
        var kids = string.Join(" ", pageObjIds.Select(id => $"{id} 0 R"));

        Write("%PDF-1.4\n");
        // 1: Catalog
        offsets.Add((int)fs.Position); Write("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");
        // 2: Pages（一次写定）
        offsets.Add((int)fs.Position);
        Write($"2 0 obj\n<< /Type /Pages /Count {jpegPages.Count} /Kids [{kids}] >>\nendobj\n");

        int nextObj = 3;
        for (int i = 0; i < jpegPages.Count; i++)
        {
            int pageId = nextObj++, contentId = nextObj++, imageId = nextObj++;
            const int W = 1240, H = 1754;

            offsets.Add((int)fs.Position);
            Write($"{pageId} 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] " +
                  $"/Resources << /XObject << /Im0 {imageId} 0 R >> >> /Contents {contentId} 0 R >>\nendobj\n");

            var content = "q 595 0 0 842 0 0 cm /Im0 Do Q\n";
            offsets.Add((int)fs.Position);
            Write($"{contentId} 0 obj\n<< /Length {Encoding.ASCII.GetByteCount(content)} >>\nstream\n{content}endstream\nendobj\n");

            offsets.Add((int)fs.Position);
            Write($"{imageId} 0 obj\n<< /Type /XObject /Subtype /Image /Width {W} /Height {H} " +
                  $"/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length {jpegPages[i].Length} >>\nstream\n");
            bw.Write(jpegPages[i]);
            Write("\nendstream\nendobj\n");
        }

        int xrefPos = (int)fs.Position;
        Write($"xref\n0 {nextObj}\n0000000000 65535 f \n");
        foreach (var off in offsets) Write($"{off:D10} 00000 n \n");
        Write($"trailer\n<< /Size {nextObj} /Root 1 0 R >>\nstartxref\n{xrefPos}\n%%EOF\n");
    }
}

internal static class StringExt
{
    public static bool isBlank(this string s) => string.IsNullOrWhiteSpace(s);
    public static string fileNameSafe(this MeetingAttachment a) => a.FileName;
}
