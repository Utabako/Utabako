package io.github.utabako

import android.content.Context
import android.util.AtomicFile
import android.util.Log
import libbox.Libbox
import libbox.SetupOptions
import org.json.JSONException
import org.json.JSONObject
import java.io.File

internal object LibboxRuntime {
    private const val GEOIP_CN_URL =
        "https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/sing/geo/geoip/cn.srs"
    private const val GEOIP_CN_PATH = "bundled-rule-sets/geoip-cn.srs"

    @Volatile
    private var initialized = false

    fun ensureInitialized(context: Context) {
        if (initialized) return
        synchronized(this) {
            if (initialized) return
            val appContext = context.applicationContext
            val workingDirectory = File(appContext.filesDir, "sing-box")
            val bundledRule = AtomicFile(File(workingDirectory, GEOIP_CN_PATH))
            val output = bundledRule.startWrite()
            try {
                appContext.assets.open(GEOIP_CN_PATH).use { it.copyTo(output) }
                bundledRule.finishWrite(output)
            } catch (error: Throwable) {
                bundledRule.failWrite(output)
                throw error
            }
            val options = SetupOptions().apply {
                basePath = appContext.filesDir.absolutePath
                workingPath = workingDirectory.absolutePath
                tempPath = appContext.cacheDir.absolutePath
                logMaxLines = DIAGNOSTIC_LOG_LIMIT.toLong()
            }
            Libbox.setup(options)
            initialized = true
            Log.i("Utabako", "libbox setup done, version: ${Libbox.version()}")
        }
    }

    fun withBundledGeoipCn(config: String): String {
        val root = try {
            JSONObject(config)
        } catch (_: JSONException) {
            return config
        }
        val ruleSets = root.optJSONObject("route")?.optJSONArray("rule_set") ?: return config
        var changed = false
        for (index in 0 until ruleSets.length()) {
            val rule = ruleSets.optJSONObject(index) ?: continue
            if (rule.opt("type") != "remote" || rule.opt("url") != GEOIP_CN_URL) continue
            if (!rule.isNull("format") && rule.opt("format") != "" && rule.opt("format") != "binary") continue
            if (!rule.isNull("initial_path") && rule.opt("initial_path") != "") continue
            rule.put("initial_path", GEOIP_CN_PATH)
            changed = true
        }
        return if (changed) root.toString() else config
    }
}
