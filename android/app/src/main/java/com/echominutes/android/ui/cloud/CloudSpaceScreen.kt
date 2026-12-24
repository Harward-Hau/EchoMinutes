package com.echominutes.android.ui.cloud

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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Sync
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.echominutes.android.MainActivity
import com.echominutes.android.core.TimeFormat
import com.echominutes.android.data.model.Meeting
import com.echominutes.android.ui.theme.AuroraAmbient
import com.echominutes.android.ui.theme.AuroraHeader
import com.echominutes.android.ui.theme.liquidGlass
import com.echominutes.android.viewmodel.MainViewModel
import java.time.Instant

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CloudSpaceScreen(
    activity: MainActivity,
    mainVm: MainViewModel,
    onOpenDetail: (String) -> Unit,
    onBack: () -> Unit
) {
    val snackbar = remember { SnackbarHostState() }
    val query = remember { androidx.compose.runtime.mutableStateOf("") }
    val onlyFav = remember { androidx.compose.runtime.mutableStateOf(false) }

    LaunchedEffect(mainVm.message.value) {
        mainVm.message.value?.let { snackbar.showSnackbar(it); mainVm.clearMessage() }
    }

    val all = mainVm.meetings.value
    val filtered = all.filter { m ->
        (!onlyFav.value || m.isFavorite) &&
            (query.value.isBlank() || listOf(
                m.title, m.minutesTitle, m.transcriptTitle, m.summary, m.notes,
                m.utterances.joinToString(" ") { it.text }
            ).any { it.contains(query.value, ignoreCase = true) })
    }.sortedByDescending { it.updatedAt ?: it.createdAt }

    val totalMinutes = all.sumOf { it.duration / 60.0 }.toInt()

    Scaffold(
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(
                title = { Text("云空间", fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = onBack) { Icon(Icons.Rounded.ArrowBack, contentDescription = "返回") }
                },
                actions = {
                    IconButton(onClick = { mainVm.syncNow() }) {
                        Icon(Icons.Rounded.Sync, contentDescription = "同步")
                    }
                }
            )
        }
    ) { padding ->
        Box(Modifier.fillMaxSize().padding(padding)) {
        AuroraAmbient(Modifier.matchParentSize())
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(bottom = 28.dp)
        ) {
            item {
                AuroraHeader(modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)
                    .clip(RoundedCornerShape(20.dp))) {
                    Column(Modifier.padding(18.dp)) {
                        Text("我的纪要库", color = androidx.compose.ui.graphics.Color.White,
                            fontSize = 19.sp, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(10.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
                            Stat("${all.size}", "份会议")
                            Stat("$totalMinutes", "分钟")
                            Stat("${all.count { it.isFavorite }}", "收藏")
                        }
                        Spacer(Modifier.height(8.dp))
                        val sync = mainVm.settings.value
                        Text(
                            if (sync.syncEnabled) "账号同步已开启" else "本机离线模式 · 可在设置中配置账号同步",
                            color = androidx.compose.ui.graphics.Color.White.copy(alpha = 0.8f), fontSize = 11.sp
                        )
                    }
                }
            }
            item {
                OutlinedTextField(
                    value = query.value,
                    onValueChange = { query.value = it },
                    placeholder = { Text("搜索标题、原文、纪要与笔记") },
                    leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null) },
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
                    singleLine = true, shape = RoundedCornerShape(12.dp)
                )
            }
            item {
                Row(Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                    FilterChip(selected = onlyFav.value, onClick = { onlyFav.value = !onlyFav.value },
                        label = { Text("仅看收藏") })
                    Spacer(Modifier.width(10.dp))
                    Text("按更新时间排序", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 11.sp,
                        modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.End)
                }
            }
            items(filtered) { m -> CloudRow(m, onOpenDetail, mainVm) }
        }
        }
    }
}

@Composable
private fun Stat(value: String, label: String) {
    Column {
        Text(value, color = androidx.compose.ui.graphics.Color.White, fontSize = 22.sp, fontWeight = FontWeight.Bold)
        Text(label, color = androidx.compose.ui.graphics.Color.White.copy(alpha = 0.8f), fontSize = 11.sp)
    }
}

@Composable
private fun CloudRow(m: Meeting, onClick: (String) -> Unit, mainVm: MainViewModel) {
    Box(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 5.dp)
            .liquidGlass(cornerRadius = 16.dp)
            .clickable { onClick(m.id) }
    ) {
        Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(m.displayMinutesTitle, style = MaterialTheme.typography.titleMedium,
                    maxLines = 1, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.height(3.dp))
                Text(m.listSnippet, style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.height(3.dp))
                Text("${TimeFormat.full(m.createdAt)} · ${TimeFormat.durationLabel(m.duration)} · ${m.utterances.size} 句",
                    fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            IconButton(onClick = { mainVm.setFavorite(m.id, !m.isFavorite) }) {
                Icon(
                    if (m.isFavorite) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                    contentDescription = "收藏",
                    tint = if (m.isFavorite) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}
