package com.aura

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.aura.ui.screens.CreateReminderScreen
import com.aura.ui.screens.ReminderListScreen
import com.aura.ui.theme.AuraTheme
import com.aura.ui.viewmodel.ReminderViewModel

/**
 * Main activity for Aura app.
 * Handles navigation and notification action broadcasts.
 */
class MainActivity : ComponentActivity() {
    
    private val notificationActionReceiver = NotificationActionReceiver()
    
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        // Register broadcast receivers for notification actions
        val snoozeFilter = IntentFilter("com.aura.ACTION_SNOOZE")
        val dismissFilter = IntentFilter("com.aura.ACTION_DISMISS")
        val completeFilter = IntentFilter("com.aura.ACTION_COMPLETE")
        
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(notificationActionReceiver, snoozeFilter, Context.RECEIVER_EXPORTED)
            registerReceiver(notificationActionReceiver, dismissFilter, Context.RECEIVER_EXPORTED)
            registerReceiver(notificationActionReceiver, completeFilter, Context.RECEIVER_EXPORTED)
        } else {
            registerReceiver(notificationActionReceiver, snoozeFilter)
            registerReceiver(notificationActionReceiver, dismissFilter)
            registerReceiver(notificationActionReceiver, completeFilter)
        }
        
        setContent {
            AuraTheme {
                Surface(
                    modifier = Modifier.fillMaxSize(),
                    color = MaterialTheme.colorScheme.background
                ) {
                    val viewModel = remember { ReminderViewModel(this@MainActivity) }
                    
                    var currentScreen by remember { mutableStateOf<Screen>(Screen.List) }
                    
                    when (currentScreen) {
                        Screen.List -> {
                            ReminderListScreen(
                                viewModel = viewModel,
                                onReminderSelected = { reminder ->
                                    // Navigate to detail screen if needed
                                    Log.d("MainActivity", "Selected: ${reminder.title}")
                                },
                                onCreateNew = {
                                    currentScreen = Screen.Create
                                }
                            )
                        }
                        
                        Screen.Create -> {
                            CreateReminderScreen(
                                viewModel = viewModel,
                                onNavigateBack = {
                                    currentScreen = Screen.List
                                }
                            )
                        }
                    }
                }
            }
        }
    }
    
    override fun onDestroy() {
        super.onDestroy()
        unregisterReceiver(notificationActionReceiver)
    }
}

/**
 * Navigation screens.
 */
sealed class Screen {
    object List : Screen()
    object Create : Screen()
}

/**
 * Handles notification action broadcasts (snooze, dismiss, complete).
 */
class NotificationActionReceiver : BroadcastReceiver() {
    
    companion object {
        private const val TAG = "NotificationActionReceiver"
    }
    
    override fun onReceive(context: Context, intent: Intent) {
        val notificationId = intent.getStringExtra("notificationId") ?: return
        val reminderId = intent.getStringExtra("reminderId") ?: return
        
        when (intent.action) {
            "com.aura.ACTION_SNOOZE" -> {
                val duration = intent.getLongExtra("duration", 30L)
                Log.d(TAG, "Snooze action: $reminderId for $duration minutes")
                // In a real app, this would call the ViewModel to snooze
                // For now, we just log it
            }
            
            "com.aura.ACTION_DISMISS" -> {
                Log.d(TAG, "Dismiss action: $reminderId")
                // In a real app, this would update the database
            }
            
            "com.aura.ACTION_COMPLETE" -> {
                Log.d(TAG, "Complete action: $reminderId")
                // In a real app, this would call CompleteReminderUseCase
            }
        }
    }
}