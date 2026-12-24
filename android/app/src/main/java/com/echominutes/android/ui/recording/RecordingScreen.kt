package com.echominutes.android.ui.recording

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.echominutes.android.MainActivity
import com.echominutes.android.core.TimeFormat
import com.echominutes.android.ui.components.MarkdownText
import com.echominutes.android.ui.theme.AnimatedWaveform
import com.echominutes.android.ui.theme.AuroraHeader
import com.echominutes.android.ui.theme.liquidGlass
import com.echominutes.android.ui.theme.BreathingOrb
import com.echominutes.android.viewmodel.RecordPhase
import com.echominutes.android.viewmodel.RecordingViewModel

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RecordingScreen(
    activity: MainActivity,
    vm: RecordingViewModel,
    onClose: () -> Unit
) {
    val phase by vm.phase.collectAsState()
    val level by vm.level.collectAsState()
    val elapsed by vm.elapsed.collectAsState()
    val live by vm.liveText.collectAsState()
    val m by vm.meeting.collectAsState()
    val summary by vm.summary.collectAsState()

    Column(modifier = Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        AuroraHeader(
            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(bottomStart = 28.dp, bottomEnd = 28.dp))
        ) {
            Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 20.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = onClose) {
                        Icon(Icons.Rounded.Close, contentDescription = "返回", tint = Color.White)
                    }
                    Text(
                        when (phase) {
                            RecordPhase.recording -> "● 正在录音"
                            RecordPhase.stopping -> "正在保存…"
                            RecordPhase.finished -> "录音已完成"
                            RecordPhase.idle -> "准备录音"
                        },
                        color = Color.White, style = MaterialTheme.typography.titleMedium,
                        modifier = Modifier.weight(1f)
                    )
                    Text(TimeFormat.clock(elapsed), color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.Bold)
                }
                Spacer(Modifier.height(16.dp))
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                    BreathingOrb(level = level, isActive = phase == RecordPhase.recording, size = 72.dp)
                }
                Spacer(Modifier.height(12.dp))
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                    AnimatedWaveform(level = level, active = phase == RecordPhase.recording, bars = 11)
                }
                if (live.isNotBlank()) {
                    Spacer(Modifier.height(12.dp))
                    Text(live, color = Color.White, fontSize = 13.sp, maxLines = 2)
                }
                Spacer(Modifier.height(18.dp))
                Row(horizontalArrangement = Arrangement.Center, modifier = Modifier.fillMaxWidth()) {
                    when (phase) {
                        RecordPhase.recording -> Button(
                            onClick = { vm.stop() },
                            colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = Color(0xFFDC2626)),
                            shape = RoundedCornerShape(24.dp)
                        ) {
                            Icon(Icons.Rounded.Stop, contentDescription = null)
                            Spacer(Modifier.width(6.dp))
                            Text("停止并生成纪要", fontWeight = FontWeight.SemiBold)
                        }
                        RecordPhase.stopping -> OutlinedButton(
                            onClick = {}, enabled = false
                        ) { Text("正在保存录音并生成纪要…", fontSize = 12.sp) }
                        RecordPhase.idle -> Button(
                            onClick = { vm.start() },
                            colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = Color(0xFF0F766E)),
                            shape = RoundedCornerShape(24.dp)
                        ) { Text("开始录音") }
                        RecordPhase.finished -> OutlinedButton(
                            onClick = onClose, modifier = Modifier.height(44.dp)
                        ) { Text("完成 · 返回列表查看纪要", fontSize = 12.sp) }
                    }
                }
            }
        }

        val tabs = listOf("实时原文", "纪要", "现场笔记")
        val selected = androidx.compose.runtime.remember { androidx.compose.runtime.mutableIntStateOf(0) }
        TabRow(selectedTabIndex = selected.intValue) {
            tabs.forEachIndexed { i, title ->
                Tab(selected = selected.intValue == i, onClick = { selected.intValue = i }, text = { Text(title) })
            }
        }

        Column(modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp)) {
            vm.notice.value?.let { notice ->
                Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.errorContainer),
                    modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp)) {
                    Column(Modifier.padding(12.dp)) {
                        Text(notice, fontSize = 12.sp, color = MaterialTheme.colorScheme.onErrorContainer)
                        androidx.compose.material3.TextButton(onClick = { vm.notice.value = null }) {
                            Text("知道了", fontSize = 11.sp)
                        }
                    }
                }
            }
            when (selected.intValue) {
                0 -> {
                    if (m?.utterances.isNullOrEmpty()) {
                        Column {
                            if (live.isNotBlank()) {
                                Text("正在识别：$live", color = MaterialTheme.colorScheme.primary, fontSize = 14.sp)
                            } else {
                                Text("等待识别到发言…", color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Spacer(Modifier.height(6.dp))
                                Text("如说话后长时间没有文字：请确认已允许麦克风与系统语音服务；部分机型系统语音服务与录音同时占用麦克风会冲突，可到「设置」关闭「端侧实时识别」，录音结束后用「导入本地录音」走云端转写。",
                                    fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    } else {
                        m!!.utterances.forEach { u ->
                            Card(modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp).liquidGlass(cornerRadius = 14.dp),
                                colors = CardDefaults.cardColors(containerColor = Color.Transparent)) {
                                Column(Modifier.padding(12.dp)) {
                                    Text("${TimeFormat.timestamp(u.start)} · ${m!!.displayName(u.speakerId)} · ${u.languageBadge}",
                                        color = MaterialTheme.colorScheme.primary, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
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
                }
                1 -> {
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                        Text("实时总结", style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                        OutlinedButton(onClick = { vm.summarizeNow() }) {
                            Icon(Icons.Rounded.AutoAwesome, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(Modifier.width(4.dp))
                            Text(if (vm.summarizing.value) "总结中…" else "立即总结")
                        }
                    }
                    Spacer(Modifier.height(8.dp))
                    MarkdownText(summary.ifBlank { "（尚未生成纪要，录音中会自动定时总结）" })
                }
                2 -> {
                    Text("现场笔记", style = MaterialTheme.typography.titleMedium)
                    Spacer(Modifier.height(6.dp))
                    androidx.compose.material3.OutlinedTextField(
                        value = m?.notes.orEmpty(),
                        onValueChange = { text -> m?.let { vm.meeting.value = it.copy(notes = text) } },
                        modifier = Modifier.fillMaxWidth().height(220.dp),
                        placeholder = { Text("记录重点、疑问与待办，会一并纳入纪要…") },
                        shape = RoundedCornerShape(12.dp)
                    )
                    Text("录音结束后笔记会自动保存，也可在详情页补充附件。",
                        fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}
