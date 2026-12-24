package com.echominutes.android.ui.home

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CloudQueue
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.Notes
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.UploadFile
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.echominutes.android.MainActivity
import com.echominutes.android.core.TimeFormat
import com.echominutes.android.data.model.Meeting
import com.echominutes.android.ui.theme.AuroraAmbient
import com.echominutes.android.ui.theme.AuroraHeader
import com.echominutes.android.ui.theme.BreathingOrb
import com.echominutes.android.ui.theme.liquidGlass
import com.echominutes.android.viewmodel.MainViewModel
import kotlinx.coroutines.launch
import java.io.File

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(
    activity: MainActivity,
    mainVm: MainViewModel,
    onStartRecording: () -> Unit,
    onOpenDetail: (String) -> Unit,
    onOpenCloud: () -> Unit,
    onOpenSettings: () -> Unit
) {
    val snackbar = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val app = context.applicationContext as com.echominutes.android.EchoMinutesApp

    val pickAudio = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) importAudioUri(app, activity, mainVm, uri, scope, snackbar, onOpenDetail)
    }

    // 处理外部分享进来的音频
    LaunchedEffect(Unit) {
        activity.pendingAudioUri?.let { uri ->
            activity.pendingAudioUri = null
            importAudioUri(app, activity, mainVm, uri, scope, snackbar, onOpenDetail)
        }
    }

    LaunchedEffect(mainVm.message.value) {
        mainVm.message.value?.let { snackbar.showSnackbar(it); mainVm.clearMessage() }
    }

    Scaffold(
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(
                title = { Text("回声纪要", fontWeight = FontWeight.Bold) },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.background),
                actions = {
                    IconButton(onClick = onOpenCloud) {
                        Icon(Icons.Rounded.CloudQueue, contentDescription = "云空间")
                    }
                    IconButton(onClick = onOpenSettings) {
                        Icon(Icons.Rounded.Settings, contentDescription = "设置")
                    }
                }
            )
        }
    ) { padding ->
        val recent = mainVm.meetings.value.take(4)
        Box(Modifier.fillMaxSize().padding(padding)) {
            AuroraAmbient(Modifier.matchParentSize())
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(bottom = 28.dp)
            ) {
            item {
                AuroraHeader(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 8.dp)
                        .clip(RoundedCornerShape(24.dp))
                ) {
                    Column(
                        modifier = Modifier.padding(24.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        BreathingOrb(level = 0f, isActive = false, size = 56.dp)
                        Spacer(Modifier.height(12.dp))
                        Text("一键记录每一场对话", color = Color.White, fontSize = 21.sp, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(4.dp))
                        Text("实时转写 · 发言人区分 · 实时总结 · 中英互译", color = Color.White.copy(alpha = 0.82f), fontSize = 12.sp)
                        Spacer(Modifier.height(20.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Button(
                                onClick = onStartRecording,
                                colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = Color(0xFF0F766E)),
                                shape = RoundedCornerShape(24.dp)
                            ) {
                                Icon(Icons.Rounded.Mic, contentDescription = null, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(6.dp))
                                Text("开始录音", fontWeight = FontWeight.SemiBold)
                            }
                            OutlinedButton(
                                onClick = { pickAudio.launch("audio/*") },
                                colors = ButtonDefaults.outlinedButtonColors(contentColor = Color.White),
                                shape = RoundedCornerShape(24.dp)
                            ) {
                                Icon(Icons.Rounded.UploadFile, contentDescription = null, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(6.dp))
                                Text("导入录音")
                            }
                        }
                        Spacer(Modifier.height(8.dp))
                        Text("支持 m4a / mp3 / wav / aac 等，上传本地录音自动生成纪要",
                            color = Color.White.copy(alpha = 0.7f), fontSize = 11.sp)
                    }
                }
            }
            item {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("最近会议", style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                    Text("共 ${mainVm.meetings.value.size} 份", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 12.sp)
                }
            }
            if (recent.isEmpty()) {
                item {
                    Box(Modifier.fillMaxWidth().padding(40.dp), contentAlignment = Alignment.Center) {
                        Text("还没有会议，点击上方开始录音或导入本地录音", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            } else {
                items(recent) { m -> MeetingRow(m, onOpenDetail) }
            }
            }
        }
    }
}

@Composable
private fun MeetingRow(m: Meeting, onClick: (String) -> Unit) {
    Box(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 5.dp)
            .liquidGlass(cornerRadius = 16.dp)
            .clickable { onClick(m.id) }
    ) {
        Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(
                modifier = Modifier.size(40.dp).clip(CircleShape)
                    .background(MaterialTheme.colorScheme.primaryContainer),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Rounded.Notes, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
            }
            Spacer(Modifier.width(12.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(m.displayMeetingTitle, style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.height(3.dp))
                Text(m.listSnippet, style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.height(3.dp))
                Text("${TimeFormat.full(m.createdAt)} · ${TimeFormat.durationLabel(m.duration)}",
                    fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

private fun importAudioUri(
    app: com.echominutes.android.EchoMinutesApp,
    activity: MainActivity,
    mainVm: MainViewModel,
    uri: Uri,
    scope: kotlinx.coroutines.CoroutineScope,
    snackbar: SnackbarHostState,
    onOpenDetail: (String) -> Unit
) {
    scope.launch {
        snackbar.showSnackbar("正在导入录音并转写…")
        try {
            val name = uri.lastPathSegment?.substringAfterLast('/') ?: "导入录音"
            val ext = name.substringAfterLast('.', "m4a").takeIf { it.length <= 5 } ?: "m4a"
            val temp = File(app.cacheDir, "import_${System.currentTimeMillis()}.$ext")
            app.contentResolver.openInputStream(uri)?.use { input ->
                temp.outputStream().use { input.copyTo(it) }
            } ?: return@launch
            val provider = mainVm.activeProvider()
            val result = app.container.audioImportService.importAudio(temp, name, provider)
            temp.delete()
            app.container.meetingStore.loadAll()
            mainVm.showMessage(
                "已导入《${result.meeting.displayMeetingTitle}》" +
                    (result.transcriptionNote?.let { "：$it" } ?: "")
            )
            // 导入完成后直接打开会议详情，立刻看到原文与纪要
            onOpenDetail(result.meeting.id)
        } catch (e: Exception) {
            snackbar.showSnackbar("导入失败：${e.message}")
        }
    }
}
