package com.echominutes.android.ui.settings

import android.content.Intent
import android.net.Uri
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
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Delete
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
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.echominutes.android.data.model.AuthStyle
import com.echominutes.android.data.model.DefaultProvider
import com.echominutes.android.data.model.ProviderConfig
import com.echominutes.android.data.model.RecognitionMode
import com.echominutes.android.data.model.RealtimeOptions
import com.echominutes.android.data.model.SummaryLanguage
import com.echominutes.android.data.model.TranslationTarget
import com.echominutes.android.viewmodel.MainViewModel

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(mainVm: MainViewModel, onBack: () -> Unit) {
    val snackbar = remember { SnackbarHostState() }
    val editing = remember { androidx.compose.runtime.mutableStateOf<ProviderConfig?>(null) }
    val showEditor = remember { androidx.compose.runtime.mutableStateOf(false) }

    LaunchedEffect(mainVm.message.value) {
        mainVm.message.value?.let { snackbar.showSnackbar(it); mainVm.clearMessage() }
    }

    Scaffold(
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(title = { Text("设置", fontWeight = FontWeight.Bold) },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.Rounded.ArrowBack, contentDescription = "返回") } })
        }
    ) { padding ->
        Column(Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState()).padding(16.dp)) {
            SectionTitle("模型服务")
            Text("API Key 仅保存在本机加密存储，不随账号同步，也不会写入导出文件。",
                fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.height(8.dp))
            mainVm.providers.value.forEach { p ->
                Card(Modifier.fillMaxWidth().padding(vertical = 4.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)) {
                    Column(Modifier.padding(12.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(p.name, style = MaterialTheme.typography.titleMedium)
                                Text("${p.model} · ${p.authStyle.displayName}",
                                    fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Text(if (p.apiKey.isNotBlank()) "已配置 API Key" else "未填写 API Key",
                                    fontSize = 11.sp, color = if (p.apiKey.isNotBlank()) MaterialTheme.colorScheme.primary
                                    else MaterialTheme.colorScheme.error)
                            }
                            androidx.compose.material3.RadioButton(
                                selected = mainVm.settings.value.activeProviderID == p.id,
                                onClick = { mainVm.selectProvider(p.id) }
                            )
                            IconButton(onClick = {
                                editing.value = p; showEditor.value = true
                            }) { Text("编辑", fontSize = 12.sp, color = MaterialTheme.colorScheme.primary) }
                            if (!p.isBuiltIn) {
                                IconButton(onClick = { mainVm.deleteProvider(p.id) }) {
                                    Icon(Icons.Rounded.Delete, contentDescription = "删除")
                                }
                            }
                        }
                    }
                }
            }
            OutlinedButton(onClick = { editing.value = DefaultProvider.makeCustom(); showEditor.value = true }) {
                Icon(Icons.Rounded.Add, contentDescription = null)
                Spacer(Modifier.width(4.dp)); Text("新增模型服务")
            }
            Spacer(Modifier.height(16.dp))
            Text("导入本地录音转写（ASR）：在编辑模型服务时填写「ASR 接口」，兼容 OpenAI /audio/transcriptions（verbose_json）。",
                fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)

            Spacer(Modifier.height(20.dp))
            SectionTitle("实时选项")
            val opts = mainVm.settings.value.options
            SwitchRow("自动实时翻译", opts.autoTranslate) {
                mainVm.updateOptions { it.copy(autoTranslate = !it.autoTranslate) }
            }
            SwitchRow("端侧实时识别", opts.preferOnDeviceRecognition) {
                mainVm.updateOptions { it.copy(preferOnDeviceRecognition = !it.preferOnDeviceRecognition) }
            }
            SwitchRow("无痕模式（结束后删除音频）", opts.incognitoMode) {
                mainVm.updateOptions { it.copy(incognitoMode = !it.incognitoMode) }
            }
            Spacer(Modifier.height(8.dp))
            Text("识别语言", style = MaterialTheme.typography.titleMedium)
            Row {
                RecognitionMode.entries.forEach { mode ->
                    androidx.compose.material3.FilterChip(selected = opts.recognitionMode == mode,
                        onClick = { mainVm.updateOptions { it.copy(recognitionMode = mode) } },
                        label = { Text(mode.displayName) })
                    Spacer(Modifier.width(6.dp))
                }
            }
            Spacer(Modifier.height(8.dp))
            Text("纪要语言", style = MaterialTheme.typography.titleMedium)
            Row {
                SummaryLanguage.entries.forEach { lang ->
                    androidx.compose.material3.FilterChip(selected = opts.summaryLanguage == lang,
                        onClick = { mainVm.updateOptions { it.copy(summaryLanguage = lang) } },
                        label = { Text(lang.displayName) })
                    Spacer(Modifier.width(6.dp))
                }
            }
            Spacer(Modifier.height(8.dp))
            Text("实时总结间隔：${opts.summaryInterval.toInt()} 秒", style = MaterialTheme.typography.titleMedium)
            androidx.compose.material3.Slider(
                value = opts.summaryInterval.toFloat(), onValueChange = { v ->
                    mainVm.updateOptions { it.copy(summaryInterval = v.toDouble().coerceIn(10.0, 120.0)) }
                }, valueRange = 10f..120f, modifier = Modifier.fillMaxWidth()
            )

            Spacer(Modifier.height(20.dp))
            SectionTitle("账号与三端同步")
            val sync = mainVm.settings.value
            val baseUrl = remember { androidx.compose.runtime.mutableStateOf(sync.syncBaseURL) }
            val enabled = remember { androidx.compose.runtime.mutableStateOf(sync.syncEnabled) }
            OutlinedTextField(value = baseUrl.value, onValueChange = { baseUrl.value = it },
                label = { Text("同步服务地址（可选，遵循 docs/SYNC_API.md）") },
                modifier = Modifier.fillMaxWidth(), singleLine = true)
            Spacer(Modifier.height(6.dp))
            SwitchRow("启用账号同步", enabled.value) {
                enabled.value = !enabled.value
                mainVm.updateSync(baseUrl.value, enabled.value)
            }
            OutlinedButton(onClick = { mainVm.syncNow() }) { Text("立即同步") }
            Text("当前客户端已内置可插拔同步框架；后端就绪后填入地址并登录，即可与 iOS、桌面端共享纪要。",
                fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)

            Spacer(Modifier.height(24.dp))
            SectionTitle("关于")
            val context = LocalContext.current
            fun openLink(url: String) {
                runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
            }
            Card(Modifier.fillMaxWidth(),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)) {
                Column(Modifier.padding(14.dp)) {
                    AboutRow("应用", "声纪 EchoMinutes")
                    AboutRow("版本", "1.0.0")
                    AboutRow("作者", "Harward")
                    AboutRow("协议", "MIT License")
                    Spacer(Modifier.height(6.dp))
                    TextButton(onClick = { openLink("https://github.com/Harward-Hau/EchoMinutes") }) {
                        Text("开源仓库 · github.com/Harward-Hau/EchoMinutes", fontSize = 12.sp)
                    }
                    TextButton(onClick = { openLink("https://github.com/Harward-Hau") }) {
                        Text("关注作者 Harward · github.com/Harward-Hau", fontSize = 12.sp)
                    }
                    Text("由 Harward 开源维护，MIT 协议。欢迎在 GitHub 提交 Issue、Star 或 Pull Request；纪要模板、AI 追问、结构导图、云空间与信息图导出均已内置。",
                        fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }

    if (showEditor.value && editing.value != null) {
        ProviderEditor(provider = editing.value!!, onSave = {
            mainVm.upsertProvider(it)
            showEditor.value = false
        }, onDismiss = { showEditor.value = false })
    }
}

@Composable
private fun SectionTitle(text: String) {
    Text(text, style = MaterialTheme.typography.titleLarge, color = MaterialTheme.colorScheme.primary)
    Spacer(Modifier.height(6.dp))
}

@Composable
private fun AboutRow(label: String, value: String) {
    Row(Modifier.fillMaxWidth().padding(vertical = 2.dp)) {
        Text(label, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.width(72.dp))
        Text(value, fontSize = 12.sp, fontWeight = FontWeight.Medium)
    }
}

@Composable
private fun SwitchRow(label: String, checked: Boolean, onChange: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, modifier = Modifier.weight(1f), fontSize = 14.sp)
        Switch(checked = checked, onCheckedChange = { onChange() })
    }
}

@Composable
private fun ProviderEditor(
    provider: ProviderConfig,
    onSave: (ProviderConfig) -> Unit,
    onDismiss: () -> Unit
) {
    val name = remember { androidx.compose.runtime.mutableStateOf(provider.name) }
    val base = remember { androidx.compose.runtime.mutableStateOf(provider.baseURL) }
    val model = remember { androidx.compose.runtime.mutableStateOf(provider.model) }
    val key = remember { androidx.compose.runtime.mutableStateOf(provider.apiKey) }
    val auth = remember { androidx.compose.runtime.mutableStateOf(provider.authStyle) }
    val asr = remember { androidx.compose.runtime.mutableStateOf(provider.asrEndpoint) }
    val asrModel = remember { androidx.compose.runtime.mutableStateOf(provider.asrModel) }
    val streaming = remember { androidx.compose.runtime.mutableStateOf(provider.supportsStreaming) }

    androidx.compose.material3.AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("编辑模型服务") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                OutlinedTextField(value = name.value, onValueChange = { name.value = it }, label = { Text("名称") }, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(value = base.value, onValueChange = { base.value = it }, label = { Text("Base URL 或完整 /chat/completions") }, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(value = model.value, onValueChange = { model.value = it }, label = { Text("模型名称") }, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(value = key.value, onValueChange = { key.value = it }, label = { Text("API Key（仅本机加密保存）") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                Row {
                    AuthStyle.entries.forEach { a ->
                        androidx.compose.material3.FilterChip(selected = auth.value == a,
                            onClick = { auth.value = a }, label = { Text(a.name, fontSize = 11.sp) })
                        Spacer(Modifier.width(6.dp))
                    }
                }
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(value = asr.value, onValueChange = { asr.value = it },
                    label = { Text("ASR 接口（可选，导入本地录音转写）") }, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(value = asrModel.value, onValueChange = { asrModel.value = it },
                    label = { Text("ASR 模型名") }, modifier = Modifier.fillMaxWidth())
                SwitchRow("支持流式输出", streaming.value) { streaming.value = !streaming.value }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                onSave(provider.copy(
                    name = name.value.trim(), baseURL = base.value.trim(), model = model.value.trim(),
                    apiKey = key.value.trim(), authStyle = auth.value, asrEndpoint = asr.value.trim(),
                    asrModel = asrModel.value.trim(), supportsStreaming = streaming.value
                ))
            }) { Text("保存") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("取消") } }
    )
}
