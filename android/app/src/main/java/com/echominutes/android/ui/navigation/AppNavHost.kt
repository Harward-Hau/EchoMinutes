package com.echominutes.android.ui.navigation

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.echominutes.android.MainActivity
import com.echominutes.android.ui.cloud.CloudSpaceScreen
import com.echominutes.android.ui.detail.MeetingDetailScreen
import com.echominutes.android.ui.home.HomeScreen
import com.echominutes.android.ui.recording.RecordingScreen
import com.echominutes.android.ui.settings.SettingsScreen
import com.echominutes.android.viewmodel.MainViewModel
import com.echominutes.android.viewmodel.RecordingViewModel

@Composable
fun AppNavHost(activity: MainActivity) {
    val nav = rememberNavController()
    val mainVm: MainViewModel = viewModel()
    val recordVm: RecordingViewModel = viewModel()

    NavHost(navController = nav, startDestination = "home") {
        composable("home") {
            HomeScreen(
                activity = activity,
                mainVm = mainVm,
                onStartRecording = {
                    if (activity.hasRecordPermission()) {
                        nav.navigate("recording")
                    } else {
                        activity.requestRecordPermissions()
                    }
                },
                onOpenDetail = { nav.navigate("detail/$it") },
                onOpenCloud = { nav.navigate("cloud") },
                onOpenSettings = { nav.navigate("settings") }
            )
        }
        composable("recording") {
            RecordingScreen(
                activity = activity,
                vm = recordVm,
                onClose = { nav.popBackStack() }
            )
        }
        composable("cloud") {
            CloudSpaceScreen(
                activity = activity,
                mainVm = mainVm,
                onOpenDetail = { nav.navigate("detail/$it") },
                onBack = { nav.popBackStack() }
            )
        }
        composable(
            route = "detail/{id}",
            arguments = listOf(navArgument("id") { type = NavType.StringType })
        ) { entry ->
            val id = entry.arguments?.getString("id").orEmpty()
            val factory = remember(id) {
                com.echominutes.android.viewmodel.detailViewModelFactory(activity.application, id)
            }
            MeetingDetailScreen(
                activity = activity,
                vm = viewModel(factory = factory),
                onBack = { nav.popBackStack() }
            )
        }
        composable("settings") {
            SettingsScreen(mainVm = mainVm, onBack = { nav.popBackStack() })
        }
    }
}
