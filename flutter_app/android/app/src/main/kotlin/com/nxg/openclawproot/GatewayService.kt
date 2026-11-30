package com.junwan666.openclawzh

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import io.flutter.plugin.common.EventChannel
import java.io.BufferedReader
import java.io.File
import java.io.InputStreamReader
import java.net.InetSocketAddress
import java.net.Socket
import java.time.Instant
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

class GatewayService : Service() {
    companion object {
        private const val TAG = "OpenClawGateway"
        const val CHANNEL_ID = "openclaw_gateway"
        const val NOTIFICATION_ID = 1
        var isRunning = false
            private set
        var logSink: EventChannel.EventSink? = null
        const val DEFAULT_GATEWAY_PORT = 18789

        /** 共存包（applicationId 带后缀）的默认端口，与 Dart 侧
         *  AppConstants.sideGatewayPort 保持一致。 */
        const val SIDE_GATEWAY_PORT = 19089

        /** 正式包的 applicationId；任何带后缀的包都算共存包。 */
        private const val OFFICIAL_APP_ID = "com.junwan666.openclawzh"

        /** 与 Dart 侧 PreferencesService 共用的存储名与 key。 */
        private const val PREFS_NAME = "FlutterSharedPreferences"
        private const val PREF_KEY_GATEWAY_PORT = "flutter.local_gateway_port"

        private const val EXTRA_PORT = "port"

        /** Port the gateway is expected to listen on; kept in sync with the
         *  service instance so port probes keep working after a restart. */
        @Volatile private var activePort: Int = DEFAULT_GATEWAY_PORT

        /** 是否已经按包名 + 持久化配置解析过一次默认端口。 */
        @Volatile private var portResolved = false

        private var instance: GatewayService? = null
        private val mainHandler = Handler(Looper.getMainLooper())

        /**
         * 解析本包应当使用的网关端口。
         *
         * 历史问题：这里原来把 [activePort] 硬编码成 18789，而 v3 正式包也
         * 跑在 18789 上。共存包（.v4 / .test）启动时 [isProcessAlive] 探测
         * 18789 会连上**别人的**网关，误判成"自己已在运行"，于是直接拒绝
         * 启动、界面永远停在"启动中"。所以必须按包名算出本包自己的端口，
         * 并且优先采用用户在设置里保存的值。
         */
        private fun resolvePort(context: Context): Int {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val saved = prefs.getInt(PREF_KEY_GATEWAY_PORT, 0)
            if (saved in 1024..65535) return saved
            val isSideBuild = context.packageName != OFFICIAL_APP_ID
            return if (isSideBuild) SIDE_GATEWAY_PORT else DEFAULT_GATEWAY_PORT
        }

        /** 幂等地把 [activePort] 修正成本包应有的端口。 */
        @Synchronized
        private fun ensureActivePort(context: Context) {
            if (portResolved) return
            activePort = resolvePort(context)
            portResolved = true
        }

        /** 供 MainActivity / Dart 侧查询本包实际使用的端口。 */
        fun currentPort(context: Context): Int {
            ensureActivePort(context)
            return instance?.port ?: activePort
        }

        private fun isGatewayPortResponding(
            port: Int = instance?.port ?: activePort,
            timeoutMs: Int = 150,
        ): Boolean {
            return try {
                Socket().use { socket ->
                    socket.connect(InetSocketAddress("127.0.0.1", port), timeoutMs)
                    true
                }
            } catch (_: Exception) {
                false
            }
        }

        /** Check if the gateway process is actually alive (not just the flag).
         *  Includes a loopback port probe so Flutter can still detect an
         *  already-running gateway even if the service instance was recreated.
         *
         *  [context] 用于解析本包该用的端口；不传则沿用 [activePort]。共存包
         *  必须传入，否则会去探测 18789 上别的包的网关而产生误判。 */
        fun isProcessAlive(context: Context? = null): Boolean {
            if (context != null) ensureActivePort(context)

            val inst = instance
            if (inst?.stopping == true) return false

            if (inst?.gatewayProcess?.isAlive == true) return true

            // During startup the foreground service may not have a child
            // process reference yet, but the worker thread is still alive.
            if (inst?.gatewayThread?.isAlive == true) return true

            // Extra safety: if the service state got desynced but the local
            // gateway is still listening, report it as running.
            if (isGatewayPortResponding()) return true

            if (inst != null && isRunning) {
                val elapsed = System.currentTimeMillis() - inst.startTime
                return elapsed < 120_000
            }

            return false
        }

        fun start(context: Context, port: Int = 0) {
            // Dart 侧未显式指定端口时，按包名 + 用户设置自行解析，
            // 避免共存包默认落到正式包的 18789 上。
            val target = if (port in 1024..65535) port else resolvePort(context)
            activePort = target
            portResolved = true
            val intent = Intent(context, GatewayService::class.java)
            intent.putExtra(EXTRA_PORT, target)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            val intent = Intent(context, GatewayService::class.java)
            context.stopService(intent)
        }

        fun stopAndWait(context: Context, timeoutMs: Long = 15_000L): Boolean {
            // 先按本包应有的端口解析一次，避免探测到别的包（如正式包 18789）
            // 的网关，把"别人还在跑"当成"自己没停干净"。
            ensureActivePort(context)

            val existing = instance
            if (existing == null && isGatewayPortResponding()) {
                stop(context)
                killResidualGatewayProcesses()

                val deadline = System.currentTimeMillis() + timeoutMs
                while (System.currentTimeMillis() < deadline) {
                    if (!isGatewayPortResponding()) {
                        return true
                    }
                    try {
                        Thread.sleep(200)
                    } catch (_: InterruptedException) {
                        break
                    }
                }

                return !isGatewayPortResponding()
            }

            existing?.requestStop("user")
            stop(context)

            val deadline = System.currentTimeMillis() + timeoutMs
            while (System.currentTimeMillis() < deadline) {
                val service = instance ?: existing
                if (service == null || service.isShutdownComplete()) {
                    return true
                }
                try {
                    Thread.sleep(200)
                } catch (_: InterruptedException) {
                    break
                }
            }

            (instance ?: existing)?.requestStop("force-cleanup")
            return (instance ?: existing)?.isShutdownComplete() ?: true
        }

        private fun killResidualGatewayProcesses() {
            repeat(3) {
                val gatewayPids = File("/proc").listFiles()
                    ?.mapNotNull { entry ->
                        val pid = entry.name.toIntOrNull() ?: return@mapNotNull null
                        if (pid == android.os.Process.myPid() || !isOwnedGatewayProcess(entry)) {
                            return@mapNotNull null
                        }
                        pid
                    }
                    .orEmpty()

                if (gatewayPids.isEmpty()) {
                    return
                }

                // 子进程通常拥有更大的 PID；先杀 Node，再杀 PRoot 追踪器，避免留下僵死网关。
                gatewayPids.sortedDescending().forEach { pid ->
                    try {
                        android.os.Process.killProcess(pid)
                    } catch (_: Exception) {}
                }

                try {
                    Thread.sleep(100)
                } catch (_: InterruptedException) {
                    return
                }
            }
        }

        private fun isOwnedGatewayProcess(entry: File): Boolean {
            val ownUid = android.os.Process.myUid()
            val processUid = try {
                File(entry, "status").useLines { lines ->
                    lines.firstOrNull { it.startsWith("Uid:") }
                        ?.split(Regex("\\s+"))
                        ?.getOrNull(1)
                        ?.toIntOrNull()
                }
            } catch (_: Exception) {
                null
            }
            if (processUid != ownUid) {
                return false
            }

            val processName = try {
                File(entry, "comm").readText().trim()
            } catch (_: Exception) {
                ""
            }
            val commandLine = try {
                File(entry, "cmdline").readBytes()
                    .toString(Charsets.UTF_8)
                    .replace('\u0000', ' ')
                    .trim()
            } catch (_: Exception) {
                ""
            }

            return processName == "openclaw-gateway" ||
                commandLine.contains("openclaw gateway") ||
                commandLine.contains("openclaw.mjs gateway")
        }
    }

    private var gatewayProcess: Process? = null
    /** Port this service instance was asked to serve. */
    private var port: Int = DEFAULT_GATEWAY_PORT
    private var wakeLock: PowerManager.WakeLock? = null
    private var restartCount = 0
    private val maxRestarts = 5
    private var startTime: Long = 0
    private var processStartTime: Long = 0
    private var uptimeThread: Thread? = null
    private var watchdogThread: Thread? = null
    private var gatewayThread: Thread? = null
    private val lock = Object()
    @Volatile private var stopping = false
    private val ansiRegex = Regex("\\u001B\\[[0-9;]*[A-Za-z]")
    private val leadingTimestampRegex = Regex("^(\\d{4}-\\d{2}-\\d{2}T\\S+)\\s+(.*)$")
    private val logTimeFormatter =
        DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss").withZone(ZoneId.systemDefault())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION_ID, buildNotification("Starting..."))
        if (isRunning) {
            updateNotificationRunning()
            return START_STICKY
        }
        port = intent?.getIntExtra(EXTRA_PORT, 0) ?: 0
        if (port !in 1024..65535) {
            // 服务被系统重启时 intent 可能为 null 或没带端口，此时必须重新
            // 解析，否则会退回硬编码的 18789 而撞上别的包。
            port = resolvePort(applicationContext)
        }
        activePort = port
        portResolved = true
        stopping = false
        acquireWakeLock()
        startGateway()
        return START_STICKY
    }

    override fun onDestroy() {
        requestStop("service-destroyed", waitForShutdown = false)
        releaseWakeLock()
        isRunning = false
        instance = null
        super.onDestroy()
    }

    /** Check if the configured gateway port is already in use (another instance running). */
    private fun isPortInUse(targetPort: Int = port): Boolean {
        return isGatewayPortResponding(targetPort, timeoutMs = 1000)
    }

    private fun startGateway() {
        synchronized(lock) {
            if (stopping) return
            if (gatewayProcess?.isAlive == true) return

            isRunning = true
            instance = this
            startTime = System.currentTimeMillis()
        }

        gatewayThread = Thread {
            try {
                // Check if an existing gateway is already listening on the port.
                // Moved inside thread to avoid blocking the main thread (#60).
                if (isPortInUse()) {
                    emitLog("[INFO] Gateway already running on port $port, adopting existing instance")
                    updateNotificationRunning()
                    startUptimeTicker()
                    startWatchdog()
                    return@Thread
                }

                emitLog("[INFO] Setting up environment...")
                val filesDir = applicationContext.filesDir.absolutePath
                val nativeLibDir = applicationContext.applicationInfo.nativeLibraryDir
                val pm = ProcessManager(filesDir, nativeLibDir)

                // Recreate all directories (config, tmp, home, lib, proc/sys fakes)
                // in case Android cleared them after an app update (#40).
                // This must run before proot —it needs bind-mount targets.
                val bootstrapManager = BootstrapManager(applicationContext, filesDir, nativeLibDir)
                try {
                    bootstrapManager.setupDirectories()
                    emitLog("[INFO] Directories ready")
                } catch (e: Exception) {
                    emitLog(
                        "[WARN] setupDirectories failed: ${e.message} (" +
                            HostFilesystem.describePathState("$filesDir/config") +
                            ")"
                    )
                }
                try {
                    bootstrapManager.writeResolvConf()
                } catch (e: Exception) {
                    emitLog(
                        "[WARN] writeResolvConf failed: ${e.message} (" +
                            HostFilesystem.describePathState("$filesDir/config") +
                            ")"
                    )
                }

                // Last-resort: verify resolv.conf exists, create inline if not
                val resolvContent = "nameserver 8.8.8.8\nnameserver 8.8.4.4\n"
                try {
                    val resolvFile = HostFilesystem.ensureFileTargetReady(
                        "$filesDir/config/resolv.conf",
                        "gateway fallback resolv.conf"
                    )
                    if (!resolvFile.exists() || resolvFile.length() == 0L) {
                        resolvFile.writeText(resolvContent)
                        emitLog("[INFO] resolv.conf created (inline fallback)")
                    }
                } catch (e: Exception) {
                    emitLog(
                        "[WARN] inline resolv.conf fallback failed: ${e.message} (" +
                            HostFilesystem.describePathState("$filesDir/config") +
                            ")"
                    )
                }
                // Also write into rootfs /etc/ so DNS works even if bind-mount fails
                try {
                    val rootfsResolv = HostFilesystem.ensureFileTargetReady(
                        "$filesDir/rootfs/ubuntu/etc/resolv.conf",
                        "gateway rootfs resolv.conf"
                    )
                    if (!rootfsResolv.exists() || rootfsResolv.length() == 0L) {
                        rootfsResolv.writeText(resolvContent)
                    }
                } catch (_: Exception) {}

                // Abort if stop was requested during setup
                if (stopping) return@Thread

                // Final check right before launch —another instance may have
                // started between the first check and now
                if (isPortInUse()) {
                    emitLog("Gateway already running on port $port, skipping launch")
                    updateNotificationRunning()
                    startUptimeTicker()
                    startWatchdog()
                    return@Thread
                }

                emitLog("[INFO] Spawning proot process...")
                synchronized(lock) {
                    if (stopping) return@Thread
                    processStartTime = System.currentTimeMillis()
                    gatewayProcess = pm.startProotProcess("openclaw gateway --verbose --port $port")
                }
                updateNotificationRunning()
                emitLog("[INFO] Gateway process spawned")
                startUptimeTicker()
                startWatchdog()

                // Read stdout
                val proc = gatewayProcess!!
                val stdoutReader = BufferedReader(InputStreamReader(proc.inputStream))
                Thread {
                    try {
                        var line: String?
                        while (stdoutReader.readLine().also { line = it } != null) {
                            val l = line ?: continue
                            emitLog(l)
                        }
                    } catch (_: Exception) {}
                }.start()

                // Read stderr —log all lines on first attempt for debugging visibility
                val stderrReader = BufferedReader(InputStreamReader(proc.errorStream))
                val currentRestartCount = restartCount
                Thread {
                    try {
                        var line: String?
                        while (stderrReader.readLine().also { line = it } != null) {
                            val l = line ?: continue
                            if (isBenignStdioSanitizeWarning(l)) {
                                continue
                            }
                            if (currentRestartCount == 0 ||
                                (!l.contains("proot warning") && !l.contains("can't sanitize"))) {
                                emitLog("[ERR] $l")
                            }
                        }
                    } catch (_: Exception) {}
                }.start()

                val exitCode = proc.waitFor()
                val uptimeMs = System.currentTimeMillis() - processStartTime
                val uptimeSec = uptimeMs / 1000
                emitLog("[INFO] Gateway exited with code $exitCode (uptime: ${uptimeSec}s)")

                // If stop was requested, don't auto-restart
                if (stopping) return@Thread

                // If the gateway ran for >60s, it was a transient crash —reset counter
                if (uptimeMs > 60_000) {
                    restartCount = 0
                }

                if (isRunning && restartCount < maxRestarts) {
                    restartCount++
                    // Cap delay at 16s to avoid excessively long waits
                    val delayMs = minOf(2000L * (1 shl (restartCount - 1)), 16000L)
                    emitLog("[INFO] Auto-restarting in ${delayMs / 1000}s (attempt $restartCount/$maxRestarts)...")
                    updateNotification("Restarting in ${delayMs / 1000}s (attempt $restartCount)...")
                    Thread.sleep(delayMs)
                    if (!stopping) {
                        startTime = System.currentTimeMillis()
                        startGateway()
                    }
                } else if (restartCount >= maxRestarts) {
                    emitLog("[WARN] Max restarts reached. Gateway stopped.")
                    updateNotification("Gateway stopped (crashed)")
                    isRunning = false
                }
            } catch (e: Exception) {
                if (!stopping) {
                    emitLog("[ERROR] Gateway error: ${e.message}")
                    isRunning = false
                    updateNotification("Gateway error")
                }
            }
        }.also { it.start() }
    }

    private fun requestStop(reason: String, waitForShutdown: Boolean = true) {
        synchronized(lock) {
            if (stopping) {
                return
            }
            stopping = true
            isRunning = false
            restartCount = maxRestarts // Prevent auto-restart
            uptimeThread?.interrupt()
            uptimeThread = null
            watchdogThread?.interrupt()
            watchdogThread = null
            gatewayThread?.interrupt()
        }

        updateNotification("Stopping...")
        emitLog("[INFO] Stopping gateway...")

        val runningProcess = synchronized(lock) { gatewayProcess }
        try {
            runningProcess?.destroy()
        } catch (_: Exception) {}
        try {
            runningProcess?.destroyForcibly()
        } catch (_: Exception) {}

        forceCleanupResidualGatewayProcesses()
        if (waitForShutdown) {
            waitForShutdown()
        }

        synchronized(lock) {
            gatewayProcess = null
            gatewayThread = null
            startTime = 0
            processStartTime = 0
        }

        emitLog("[INFO] Gateway stopped by $reason")
        updateNotification("Gateway stopped")
    }

    private fun isShutdownComplete(): Boolean {
        val processAlive = synchronized(lock) { gatewayProcess?.isAlive == true }
        if (processAlive) {
            return false
        }
        if (gatewayThread?.isAlive == true) {
            return false
        }
        return !isPortInUse()
    }

    private fun waitForShutdown(timeoutMs: Long = 10_000L) {
        val deadline = System.currentTimeMillis() + timeoutMs
        while (System.currentTimeMillis() < deadline) {
            if (isShutdownComplete()) {
                return
            }
            try {
                Thread.sleep(200)
            } catch (_: InterruptedException) {
                return
            }
        }
    }

    private fun forceCleanupResidualGatewayProcesses() {
        killResidualGatewayProcesses()
    }

    /** Watchdog: periodically checks if the proot process is alive.
     *  If the process dies and the waitFor() thread hasn't noticed yet,
     *  this ensures isRunning is updated promptly. */
    private fun startWatchdog() {
        watchdogThread?.interrupt()
        watchdogThread = Thread {
            var observedResponsivePort = false
            var consecutivePortMisses = 0
            var portWarningActive = false
            try {
                // Wait 45s before first check —give the process time to start
                Thread.sleep(45_000)
                while (!Thread.interrupted() && isRunning && !stopping) {
                    val proc = gatewayProcess
                    if (proc != null && !proc.isAlive) {
                        // Process died —the waitFor() thread should handle restart,
                        // but update the flag in case it's stuck
                        emitLog("[WARN] Watchdog: gateway process not alive")
                        break
                    }
                    // Only warn after the port has responded at least once.
                    // OpenClaw 4.5 startup can legitimately take longer than
                    // the initial watchdog delay on Android/proot.
                    if (proc != null) {
                        val portResponding = isPortInUse()
                        if (portResponding) {
                            if (portWarningActive) {
                                emitLog("[INFO] Watchdog: port $port responding again")
                            }
                            observedResponsivePort = true
                            consecutivePortMisses = 0
                            portWarningActive = false
                        } else if (observedResponsivePort) {
                            consecutivePortMisses++
                            if (consecutivePortMisses >= 2 && !portWarningActive) {
                                emitLog("[WARN] Watchdog: port $port not responding")
                                portWarningActive = true
                            }
                        }
                    }
                    Thread.sleep(15_000) // Check every 15s
                }
            } catch (_: InterruptedException) {}
        }.apply { isDaemon = true; start() }
    }

    private fun startUptimeTicker() {
        uptimeThread?.interrupt()
        uptimeThread = Thread {
            try {
                while (!Thread.interrupted() && isRunning) {
                    Thread.sleep(60_000) // Update every minute
                    if (isRunning) {
                        updateNotificationRunning()
                    }
                }
            } catch (_: InterruptedException) {}
        }.apply { isDaemon = true; start() }
    }

    private fun formatUptime(): String {
        val elapsed = System.currentTimeMillis() - startTime
        val seconds = elapsed / 1000
        val minutes = seconds / 60
        val hours = minutes / 60
        return when {
            hours > 0 -> "${hours}h ${minutes % 60}m"
            minutes > 0 -> "${minutes}m"
            else -> "${seconds}s"
        }
    }

    private fun updateNotificationRunning() {
        updateNotification("Running on port $port \u2022 ${formatUptime()}")
    }

    /** Emit a log message to the Flutter EventChannel.
     *  MUST post to main thread —EventSink.success() is not thread-safe. */
    private fun emitLog(message: String) {
        try {
            val formatted = normalizeLogLine(message)
            if (formatted.isBlank()) return
            Log.i(TAG, formatted)
            GatewayLogPersistence.appendLine(applicationContext, formatted)
            mainHandler.post {
                try {
                    logSink?.success(formatted)
                } catch (_: Exception) {}
            }
        } catch (_: Exception) {}
    }

    private fun isBenignStdioSanitizeWarning(message: String): Boolean {
        return message.contains("proot warning") &&
            (message.contains("can't sanitize binding \"/proc/self/fd/0\"") ||
                message.contains("can't sanitize binding \"/proc/self/fd/1\"") ||
                message.contains("can't sanitize binding \"/proc/self/fd/2\""))
    }

    private fun normalizeLogLine(message: String): String {
        val cleaned = ansiRegex.replace(message, "").trim()
        if (cleaned.isEmpty()) return ""

        val match = leadingTimestampRegex.find(cleaned)
        if (match != null) {
            val parsed = formatTimestamp(match.groupValues[1])
            if (parsed != null) {
                return "$parsed ${match.groupValues[2]}".trim()
            }
        }

        return "${logTimeFormatter.format(Instant.now())} $cleaned"
    }

    private fun formatTimestamp(raw: String): String? {
        val instant = runCatching { Instant.parse(raw) }.getOrNull()
            ?: runCatching { OffsetDateTime.parse(raw).toInstant() }.getOrNull()
            ?: runCatching {
                LocalDateTime.parse(raw).atZone(ZoneId.systemDefault()).toInstant()
            }.getOrNull()

        return instant?.let { logTimeFormatter.format(it) }
    }

    private fun acquireWakeLock() {
        releaseWakeLock()
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "OpenClaw::GatewayWakeLock"
        )
        wakeLock?.acquire(24 * 60 * 60 * 1000L) // 24 hours max
    }

    private fun releaseWakeLock() {
        wakeLock?.let {
            if (it.isHeld) it.release()
        }
        wakeLock = null
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "OpenClaw Gateway",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Keeps the OpenClaw gateway running in the background"
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(text: String): Notification {
        val intent = Intent(this, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            this, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        builder.setContentTitle("OpenClaw Gateway")
            .setContentText(text)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentIntent(pendingIntent)
            .setOngoing(true)

        // Show elapsed time chronometer when running
        if (isRunning && startTime > 0) {
            builder.setWhen(startTime)
            builder.setShowWhen(true)
            builder.setUsesChronometer(true)
        }

        return builder.build()
    }

    private fun updateNotification(text: String) {
        try {
            val manager = getSystemService(NotificationManager::class.java)
            manager.notify(NOTIFICATION_ID, buildNotification(text))
        } catch (_: Exception) {}
    }
}
