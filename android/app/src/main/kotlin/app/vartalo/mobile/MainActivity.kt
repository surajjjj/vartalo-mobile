package app.vartalo.mobile

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The kinds of notifications that a person can switch off one by one. The server names them in each message.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java).createNotificationChannels(listOf(
                NotificationChannel("chats", getString(R.string.channel_chats), NotificationManager.IMPORTANCE_HIGH),
                NotificationChannel("work", getString(R.string.channel_work), NotificationManager.IMPORTANCE_HIGH),
            ))
        }
    }
}
