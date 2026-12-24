package com.echominutes.android.ui.detail

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ArrowBack
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.IosShare
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRow
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.echominutes.android.MainActivity
import com.echominutes.android.core.TimeFormat
import com.echominutes.android.data.model.SummaryTemplate
import com.echominutes.android.services.ExportService
import com.echominutes.android.ui.components.MarkdownText
import com.echominutes.android.ui.theme.AuroraAmbient
import com.echominutes.android.ui.theme.liquidGlass
import com.echominutes.android.viewmodel.MeetingDetailViewModel

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MeetingDetailScreen(
    activity: MainActivity,
    vm: MeetingDetailViewModel,
    onBack: () -> Unit
) {
    val m by vm.meeting.collectAsState()
    val transcribing by vm.transcribing.collectAsState()
    val snackbar = remember { SnackbarHostState() }
    val selected = remember { mutableIntStateOf(0) }
    val exportMenu = remember { mutableStateOf(false) }
    val pickAttach = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri: Uri? ->
        uri?.let { vm.importAttachment(it) }
    }

    LaunchedEffect(vm.message.value) {
        vm.message.value?.let { snackbar.showSnackbar(it); vm.message.value = null }
    }

    Scaffold(
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(
                title = { Text(m?.displayMeetingTitle ?: "会议详情", fontWeight = FontWeight.Bold, maxLines = 1) },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.Rounded.ArrowBack, contentDescription = "返回") } },
                actions = {
                    m?.let {
                        IconButton(onClick = { vm.setFavorite(!it.isFavorite) }) {
                            Icon(if (it.isFavorite) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                                contentDescription = "收藏")
                        }
                    }
                    IconButton(onClick = { exportMenu.value = true }) {
                        Icon(Icons.Rounded.IosShare, contentDescription = "导出")
                    }
                }
            )
        }
    ) { padding ->
        if (m == null) {
            Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                Text("加载中…")
            }
            return@Scaffold
        }
        val meeting = m!!
        Box(Modifier.fillMaxSize().padding(padding)) {
        AuroraAmbient(Modifier.matchParentSize())
        Column(Modifier.fillMaxSize()) {
            // 元信息 + 模板选择
            Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
                Text("${TimeFormat.full(meeting.createdAt)} · ${TimeFormat.durationLabel(meeting.duration)} · ${meeting.speakerCount} 位发言人",
                    fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.height(8.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    SummaryTemplate.all.take(5).forEach { t ->
                        androidx.compose.material3.FilterChip(
                            selected = meeting.templateId == t.id,
                            onClick = { vm.setTemplate(t.id) },
                            label = { Text(t.name, fontSize = 11.sp) }
                        )
                    }
                }
            }
            val tabs = listOf("纪要", "原文", "笔记", "问答")
            TabRow(selectedTabIndex = selected.intValue) {
                tabs.forEachIndexed { i, title ->
                    Tab(selected = selected.intValue == i, onClick = { selected.intValue = i }, text = { Text(title) })
                }
            }
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp)) {
                when (selected.intValue) {
                    0 -> {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            OutlinedTextField(
                                value = meeting.minutesTitle,
                                onValueChange = { vm.updateMinutesTitle(it) },
                                label = { Text("纪要标题") },
                                modifier = Modifier.weight(1f), singleLine = true
                            )
                            Spacer(Modifier.width(8.dp))
                            IconButton(onClick = { vm.suggestTitles() }) {
                                Icon(Icons.Rounded.AutoAwesome, contentDescription = "AI 概括标题")
                            }
                        }
                        Spacer(Modifier.height(8.dp))
                        Row {
                            Button(onClick = { vm.resummarize() }, modifier = Modifier.weight(1f)) {
                                Icon(Icons.Rounded.Refresh, contentDescription = null, modifier = Modifier.width(18.dp))
                                Spacer(Modifier.width(4.dp))
                                Text(if (vm.summarizing.value) "生成中…" else "重新生成纪要")
                            }
                        }
                        if (!meeting.audioFileName.isNullOrBlank() && meeting.utterances.isEmpty()) {
                            Spacer(Modifier.height(8.dp))
                            OutlinedButton(
                                onClick = { vm.transcribeAudio() },
                                enabled = !transcribing,
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Text(if (transcribing) "正在转写音频…" else "从录音转写原文并生成纪要")
                            }
                        }
                        Spacer(Modifier.height(12.dp))
                        MarkdownText(meeting.summary.ifBlank { "（尚未生成纪要，点击上方按钮生成）" })
                    }
                    1 -> {
                        OutlinedTextField(
                            value = meeting.transcriptTitle,
                            onValueChange = { vm.updateTranscriptTitle(it) },
                            label = { Text("原文标题") },
                            modifier = Modifier.fillMaxWidth(), singleLine = true
                        )
                        Spacer(Modifier.height(8.dp))
                        if (!meeting.audioFileName.isNullOrBlank()) {
                            OutlinedButton(
                                onClick = { vm.transcribeAudio() },
                                enabled = !transcribing,
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Text(
                                    when {
                                        transcribing -> "正在转写音频…"
                                        meeting.utterances.isEmpty() -> "从录音自动转写原文"
                                        else -> "重新转写音频"
                                    }
                                )
                            }
                            Spacer(Modifier.height(8.dp))
                        }
                        OutlinedTextField(
                            value = "",
                            onValueChange = { if (it.endsWith("\n")) { vm.addManualUtterance(it.trim()); } },
                            label = { Text("手动补录原文（回车添加一句）") },
                            modifier = Modifier.fillMaxWidth()
                        )
                        Spacer(Modifier.height(8.dp))
                        if (meeting.utterances.isEmpty()) Text("（暂无原文，可手动补录或导入录音自动转写）")
                        meeting.utterances.forEach { u ->
                            Card(Modifier.fillMaxWidth().padding(vertical = 4.dp).liquidGlass(cornerRadius = 14.dp),
                                colors = CardDefaults.cardColors(containerColor = androidx.compose.ui.graphics.Color.Transparent)) {
                                Column(Modifier.padding(12.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text("${TimeFormat.range(u.start, u.end)} · ${meeting.displayName(u.speakerId)} · ${u.languageBadge}",
                                            color = MaterialTheme.colorScheme.primary, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                                        Spacer(Modifier.weight(1f))
                                        androidx.compose.material3.TextButton(onClick = { vm.translateUtterance(u.id) }) {
                                            Text("翻译", fontSize = 11.sp)
                                        }
                                    }
                                    Spacer(Modifier.height(4.dp))
                                    Text(u.text, fontSize = 14.sp)
                                    u.translation?.let {
                                        Spacer(Modifier.height(4.dp))
                                        Text("译文：$it", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                }
                            }
                        }
                    }
                    2 -> {
                        Text("现场笔记", style = MaterialTheme.typography.titleMedium)
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(
                            value = meeting.notes,
                            onValueChange = { vm.updateNotes(it) },
                            modifier = Modifier.fillMaxWidth().height(180.dp),
                            placeholder = { Text("记录重点与待办…") }
                        )
                        Spacer(Modifier.height(16.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("附件（${meeting.attachments.size}）", style = MaterialTheme.typography.titleMedium,
                                modifier = Modifier.weight(1f))
                            OutlinedButton(onClick = { pickAttach.launch("*/*") }) { Text("导入附件") }
                        }
                        meeting.attachments.forEach { a ->
                            Card(Modifier.fillMaxWidth().padding(vertical = 4.dp).liquidGlass(cornerRadius = 14.dp),
                                colors = CardDefaults.cardColors(containerColor = androidx.compose.ui.graphics.Color.Transparent)) {
                                Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Column(Modifier.weight(1f)) {
                                        Text(a.fileName, style = MaterialTheme.typography.titleMedium)
                                        Text("${a.kind.displayName} · ${a.byteSizeLabel} · 提取 ${a.extractedText.length} 字",
                                            fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                    androidx.compose.material3.TextButton(onClick = { vm.removeAttachment(a.storedFileName) }) {
                                        Text("删除")
                                    }
                                }
                            }
                        }
                    }
                    3 -> {
                        Text("会后 AI 问答（仅依据本会议材料回答）", style = MaterialTheme.typography.titleMedium)
                        Spacer(Modifier.height(8.dp))
                        val q = remember { mutableStateOf("") }
                        OutlinedTextField(value = q.value, onValueChange = { q.value = it },
                            label = { Text("向会议提问…") }, modifier = Modifier.fillMaxWidth())
                        Spacer(Modifier.height(6.dp))
                        Row {
                            Button(onClick = { val text = q.value; q.value = ""; vm.ask(text) }) { Text("提问") }
                            Spacer(Modifier.width(8.dp))
                            listOf("核心结论是什么？", "有哪些待办？").forEach {
                                OutlinedButton(onClick = { vm.ask(it) }) { Text(it, fontSize = 11.sp) }
                            }
                        }
                        Spacer(Modifier.height(12.dp))
                        vm.qaMessages.value.forEach { (role, text) ->
                            Card(Modifier.fillMaxWidth().padding(vertical = 4.dp).liquidGlass(cornerRadius = 14.dp),
                                colors = CardDefaults.cardColors(
                                    containerColor = if (role == "user") MaterialTheme.colorScheme.primaryContainer
                                    else androidx.compose.ui.graphics.Color.Transparent)) {
                                Column(Modifier.padding(12.dp)) {
                                    Text(if (role == "user") "我" else "助手", fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.primary)
                                    Spacer(Modifier.height(4.dp))
                                    MarkdownText(text)
                                }
                            }
                        }
                        if (vm.working.value && vm.qaAnswer.value.isNotBlank()) {
                            MarkdownText(vm.qaAnswer.value)
                        }
                    }
                }
                Spacer(Modifier.height(24.dp))
            }
        }
        }

        if (exportMenu.value) {
            androidx.compose.material3.AlertDialog(
                onDismissRequest = { exportMenu.value = false },
                title = { Text("导出") },
                text = {
                    Column {
                        listOf(
                            "纪要 PDF" to ExportService.PDFKind.minutes,
                            "原文 PDF" to ExportService.PDFKind.transcript,
                            "合并 PDF" to ExportService.PDFKind.combined
                        ).forEach { (label, kind) ->
                            androidx.compose.material3.TextButton(onClick = {
                                vm.export(kind)?.let { activity.shareFile(it, "application/pdf") }
                                exportMenu.value = false
                            }) { Text(label) }
                        }
                        androidx.compose.material3.TextButton(onClick = {
                            vm.exportMarkdown()?.let { activity.shareFile(it, "text/markdown") }
                            exportMenu.value = false
                        }) { Text("Markdown") }
                        androidx.compose.material3.TextButton(onClick = {
                            vm.exportRtf()?.let { activity.shareFile(it, "application/rtf") }
                            exportMenu.value = false
                        }) { Text("RTF（Word 可打开）") }
                    }
                },
                confirmButton = { androidx.compose.material3.TextButton(onClick = { exportMenu.value = false }) { Text("关闭") } }
            )
        }
    }
}
