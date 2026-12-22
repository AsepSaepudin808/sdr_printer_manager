package id.dretail.sdr_printer_manager

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/**
 * Menjaga proses aplikasi tetap berjalan di latar belakang selama server cetak aktif.
 * Server sendiri berjalan di engine Flutter yang dipertahankan [MainActivity].
 */
class SdrForegroundService : Service() {

    companion object {
        private const val TAG = "SdrForegroundService"
        const val CHANNEL_ID = "sdr_print_service_channel"
        const val ALERT_CHANNEL_ID = "sdr_print_alert_channel"
        const val NOTIFICATION_ID = 1001
        const val ALERT_NOTIFICATION_ID = 1002
        const val ACTION_START = "id.dretail.sdr_printer_manager.START_SERVICE"
        const val ACTION_STOP = "id.dretail.sdr_printer_manager.STOP_SERVICE"
        private const val EXTRA_TEXT = "text"

        @Volatile
        var isRunning = false
            private set

        /** Dipanggil saat pengguna menekan Stop di notifikasi. */
        var onStopRequested: (() -> Unit)? = null

        /** Juga dipakai untuk memperbarui teks notifikasi. */
        fun start(context: Context, text: String): Boolean {
            // Android 14+ menolak tipe connectedDevice tanpa izin Bluetooth.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE &&
                ContextCompat.checkSelfPermission(
                    context, Manifest.permission.BLUETOOTH_CONNECT
                ) != PackageManager.PERMISSION_GRANTED
            ) return false

            if (isRunning) {
                context.getSystemService(NotificationManager::class.java)
                    .notify(NOTIFICATION_ID, buildNotification(context, text))
                return true
            }
            val intent = Intent(context, SdrForegroundService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_TEXT, text)
            }
            return try {
                ContextCompat.startForegroundService(context, intent)
                true
            } catch (e: Exception) {
                Log.e(TAG, "Foreground service ditolak sistem", e)
                false
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, SdrForegroundService::class.java))
        }

        private fun openAppIntent(context: Context): PendingIntent = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java)
                .setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        private fun buildNotification(context: Context, text: String): Notification {
            val stopIntent = PendingIntent.getService(
                context,
                0,
                Intent(context, SdrForegroundService::class.java).apply { action = ACTION_STOP },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            return NotificationCompat.Builder(context, CHANNEL_ID)
                .setContentTitle("dPrinter Mart")
                .setContentText(text)
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(openAppIntent(context))
                .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Stop", stopIntent)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .setCategory(NotificationCompat.CATEGORY_SERVICE)
                .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
                .build()
        }
    }

    override fun onCreate() {
        super.onCreate()
        createChannels()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                onStopRequested?.invoke()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_START -> {
                val notification =
                    buildNotification(this, intent.getStringExtra(EXTRA_TEXT) ?: "Layanan cetak aktif")
                return try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        startForeground(
                            NOTIFICATION_ID,
                            notification,
                            ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
                        )
                    } else {
                        startForeground(NOTIFICATION_ID, notification)
                    }
                    isRunning = true
                    getSystemService(NotificationManager::class.java).cancel(ALERT_NOTIFICATION_ID)
                    START_STICKY
                } catch (e: Exception) {
                    Log.e(TAG, "startForeground gagal", e)
                    stopSelf()
                    START_NOT_STICKY
                }
            }
            else -> {
                // Sistem menghidupkan service lagi setelah proses dimatikan. Server cetak
                // ikut mati, jadi jangan menampilkan status aktif.
                showStoppedAlert()
                stopSelf()
                return START_NOT_STICKY
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        isRunning = false
        super.onDestroy()
    }

    private fun showStoppedAlert() {
        val notification = NotificationCompat.Builder(this, ALERT_CHANNEL_ID)
            .setContentTitle("Layanan cetak terhenti")
            .setContentText("Ketuk untuk mengaktifkan kembali dPrinter Mart")
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setAutoCancel(true)
            .setContentIntent(openAppIntent(this))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        getSystemService(NotificationManager::class.java)
            .notify(ALERT_NOTIFICATION_ID, notification)
    }

    private fun createChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID, "dPrinter Mart Print Service", NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Menjaga koneksi printer tetap aktif"
                setShowBadge(false)
                setSound(null, null)
            }
        )
        manager.createNotificationChannel(
            NotificationChannel(
                ALERT_CHANNEL_ID, "Peringatan layanan cetak", NotificationManager.IMPORTANCE_HIGH
            ).apply { description = "Muncul bila layanan cetak terhenti" }
        )
    }
}
