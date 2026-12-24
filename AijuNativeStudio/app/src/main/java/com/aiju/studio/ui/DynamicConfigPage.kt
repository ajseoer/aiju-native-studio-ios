package com.aiju.studio.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.media.MediaPlayer
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.SnapshotStateMap
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.aiju.studio.network.CloudSync
import com.aiju.studio.network.I2vApi
import com.aiju.studio.network.I2vApiException
import com.aiju.studio.network.VoiceApi
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt
import org.json.JSONArray
import org.json.JSONObject

/**
 * 原生动态页面渲染器：只解析网页端下发的配置（JSON 组件树），用 Compose 原生组件绘制。
 * 不加载 WebView / 网页 HTML。
 *
 * 支持组件：text/heading/title、card、row、column/section、divider、spacer、button、list、notice、
 * admin_models、input、textarea、select、toggle、progress、image、paged_list（api_list/data_list）、form。
 * 支持 `{{state_key}}` 状态绑定；按钮/表单支持 api 接口调用、set_state、navigate、url、copy 等动作。
 */
private class SduiRuntime(
    val context: Context,
    val api: I2vApi,
    val state: SnapshotStateMap<String, String>,
    val scope: CoroutineScope,
    val onBack: () -> Unit,
    val onNavigate: (String) -> Unit,
    val onShowLogin: () -> Unit
) {
    val reload = mutableStateOf(0)
}

private val SDUI_VAR_RE = Regex("\\{\\{\\s*([A-Za-z0-9_.\\-]+)\\s*\\}\\}")

private fun sduiAnyString(v: Any?): String = when (v) {
    null, JSONObject.NULL -> ""
    is String -> v
    is Boolean -> if (v) "true" else "false"
    is Number -> v.toString()
    is JSONObject, is JSONArray -> v.toString()
    else -> v.toString()
}

private fun sduiValueAtPath(root: Any?, path: String): Any? {
    val clean = path.trim()
    if (clean.isEmpty()) return root
    var cur: Any? = root
    for (seg in clean.split('.')) {
        cur = when (val c = cur) {
            is JSONObject -> c.opt(seg)
            is JSONArray -> seg.toIntOrNull()?.let { if (it >= 0 && it < c.length()) c.opt(it) else null }
            is String -> {
                val parsed = runCatching { JSONObject(c) }.getOrNull()
                parsed?.opt(seg)
            }
            else -> null
        }
        if (cur == null || cur == JSONObject.NULL) return null
    }
    return cur
}

private fun sduiStateLookup(key: String, state: Map<String, String>): String {
    state[key]?.let { return it }
    val dot = key.indexOf('.')
    if (dot <= 0) return ""
    val prefix = key.substring(0, dot)
    val rest = key.substring(dot + 1)
    val raw = state[prefix] ?: return ""
    val obj = runCatching { JSONObject(raw) }.getOrNull() ?: return ""
    return sduiAnyString(sduiValueAtPath(obj, rest))
}

private fun sduiInterpolate(raw: String, state: Map<String, String>): String {
    if (raw.isEmpty() || !raw.contains("{{")) return raw
    return SDUI_VAR_RE.replace(raw) { m -> sduiStateLookup(m.groupValues[1], state) }
}

private fun sduiBindKey(o: JSONObject): String =
    o.optString("bind").trim().ifBlank { o.optString("id").trim() }.ifBlank { o.optString("key").trim() }

private fun sduiResolveAny(v: Any?, state: Map<String, String>): Any? = when (v) {
    is String -> sduiInterpolate(v, state)
    is JSONObject -> {
        val out = JSONObject()
        val keys = v.keys()
        while (keys.hasNext()) {
            val k = keys.next()
            out.put(k, sduiResolveAny(v.opt(k), state))
        }
        out
    }
    is JSONArray -> {
        val out = JSONArray()
        for (i in 0 until v.length()) out.put(sduiResolveAny(v.opt(i), state))
        out
    }
    else -> v
}

private fun sduiResolveObject(o: JSONObject, state: Map<String, String>): JSONObject =
    (sduiResolveAny(o, state) as? JSONObject) ?: JSONObject()

private fun sduiBuildStateBody(o: JSONObject, state: Map<String, String>): JSONObject {
    val out = JSONObject()
    val fields = o.optJSONArray("fields")
    if (fields != null) {
        for (i in 0 until fields.length()) {
            val name = fields.optString(i).trim()
            if (name.isNotBlank()) out.put(name, state[name] ?: "")
        }
        return out
    }
    state.forEach { (k, v) -> if (!k.startsWith("_")) out.put(k, v) }
    return out
}

private fun sduiStringList(v: Any?): List<String> = when (v) {
    is JSONArray -> (0 until v.length()).map { v.optString(it).trim() }.filter { it.isNotEmpty() }
    is String -> v.split(',', '\n').map { it.trim() }.filter { it.isNotEmpty() }
    else -> emptyList()
}

private fun sduiFindKey(value: Any?, keys: List<String>, depth: Int = 0): Any? {
    if (depth > 6 || value == null || value == JSONObject.NULL) return null
    if (value is JSONObject) {
        for (k in keys) {
            val v = value.opt(k)
            if (v != null && v != JSONObject.NULL) return v
        }
        val it = value.keys()
        while (it.hasNext()) {
            val found = sduiFindKey(value.opt(it.next()), keys, depth + 1)
            if (found != null) return found
        }
    } else if (value is JSONArray) {
        for (i in 0 until value.length()) {
            val found = sduiFindKey(value.opt(i), keys, depth + 1)
            if (found != null) return found
        }
    }
    return null
}

private fun sduiStateFlatten(value: Any?, prefix: String, out: MutableMap<String, String>) {
    when (value) {
        is JSONObject -> {
            val keys = value.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                val path = if (prefix.isEmpty()) k else "$prefix.$k"
                val v = value.opt(k)
                when (v) {
                    is JSONObject -> {
                        out[path] = v.toString()
                        sduiStateFlatten(v, path, out)
                    }
                    is JSONArray -> {
                        out[path] = v.toString()
                        sduiStateFlatten(v, path, out)
                    }
                    is String -> out[path] = v
                    is Boolean -> out[path] = if (v) "true" else "false"
                    is Number -> out[path] = v.toString()
                    else -> {}
                }
            }
        }
        is JSONArray -> {
            out[prefix] = value.toString()
            for (i in 0 until value.length()) {
                val path = "$prefix.$i"
                val v = value.opt(i)
                when (v) {
                    is JSONObject -> {
                        out[path] = v.toString()
                        sduiStateFlatten(v, path, out)
                    }
                    is JSONArray -> {
                        out[path] = v.toString()
                        sduiStateFlatten(v, path, out)
                    }
                    is String -> out[path] = v
                    is Boolean -> out[path] = if (v) "true" else "false"
                    is Number -> out[path] = v.toString()
                    else -> {}
                }
            }
        }
        else -> {}
    }
}

private fun sduiApplyApiResult(prefix: String, res: JSONObject, state: SnapshotStateMap<String, String>) {
    val key = prefix.trim()
    if (key.isEmpty()) return
    state[key] = res.toString()
    val tmp = HashMap<String, String>()
    sduiStateFlatten(res, key, tmp)
    state.putAll(tmp)
}

private class SduiBodyTransformer(
    val parseKeys: Set<String>,
    val arrayKeys: Set<String>,
    val intKeys: Set<String>,
    val floatKeys: Set<String>,
    val boolKeys: Set<String>,
    val centsKeys: Set<String>
) {
    fun transformObject(obj: JSONObject): JSONObject {
        val out = JSONObject()
        val keys = obj.keys()
        while (keys.hasNext()) {
            val k = keys.next()
            out.put(k, transformValue(k, obj.opt(k)))
        }
        return out
    }

    fun transformValue(key: String, raw: Any?): Any? {
        if (raw is JSONObject) return transformObject(raw)
        if (raw is JSONArray) {
            val arr = JSONArray()
            for (i in 0 until raw.length()) {
                val it = raw.opt(i)
                arr.put(if (it is JSONObject) transformObject(it) else it)
            }
            return arr
        }
        if (raw is String) {
            if (key in parseKeys) {
                runCatching { JSONObject(raw) }.getOrNull()?.let { return it }
                runCatching { JSONArray(raw) }.getOrNull()?.let { return it }
            }
            if (key in arrayKeys) {
                val t = raw.trim()
                runCatching { JSONArray(t) }.getOrNull()?.let { return it }
                val arr = JSONArray()
                t.split(',', '\n').map { it.trim() }.filter { it.isNotEmpty() }.forEach { arr.put(it) }
                return arr
            }
            if (key in intKeys) return raw.trim().toDoubleOrNull()?.toInt() ?: 0
            if (key in floatKeys) return raw.trim().toDoubleOrNull() ?: 0.0
            if (key in boolKeys) return raw.trim().lowercase().let { it == "true" || it == "1" || it == "yes" }
            if (key in centsKeys) return ((raw.trim().toDoubleOrNull() ?: 0.0) * 100).let { kotlin.math.round(it).toInt() }
            return raw
        }
        if (raw is Boolean && key in boolKeys) return raw
        if (raw is Number) {
            if (key in intKeys) return raw.toInt()
            if (key in floatKeys) return raw.toDouble()
        }
        return raw
    }
}

private fun sduiTransformBody(
    body: JSONObject,
    parseKeys: Set<String>,
    arrayKeys: Set<String>,
    intKeys: Set<String>,
    floatKeys: Set<String>,
    boolKeys: Set<String>,
    centsKeys: Set<String>
): JSONObject = SduiBodyTransformer(parseKeys, arrayKeys, intKeys, floatKeys, boolKeys, centsKeys).transformObject(body)

private fun sduiResolveBody(o: JSONObject, rt: SduiRuntime, bodyKey: String = "body", allowStateFallback: Boolean = true): JSONObject? {
    val tmpl = o.optJSONObject(bodyKey)
    val body = when {
        tmpl != null -> sduiResolveObject(tmpl, rt.state)
        allowStateFallback -> sduiBuildStateBody(o, rt.state)
        else -> null
    } ?: return null
    return sduiTransformBody(
        body,
        sduiStringList(o.opt("parse_json_fields")).toSet(),
        sduiStringList(o.opt("array_fields")).toSet(),
        sduiStringList(o.opt("int_fields")).toSet(),
        sduiStringList(o.opt("float_fields")).toSet(),
        sduiStringList(o.opt("bool_fields")).toSet(),
        sduiStringList(o.opt("yuan_to_cents_fields")).toSet()
    )
}

private fun sduiExtractArray(res: JSONObject, dataPath: String): JSONArray? {
    if (dataPath.isNotBlank()) {
        val found = sduiValueAtPath(res, dataPath)
        if (found is JSONArray) return found
    }
    for (key in listOf("items", "list", "rows", "data", "groups")) {
        val v = res.opt(key)
        if (v is JSONArray) return v
        if (v is JSONObject) {
            for (key2 in listOf("items", "list", "rows", "avatars", "models", "plans", "users", "withdrawals", "commissions")) {
                val a = v.opt(key2)
                if (a is JSONArray) return a
            }
        }
    }
    return null
}

@Composable
internal fun DynamicConfigPage(
    pageKey: String,
    onBack: () -> Unit,
    onNavigate: (String) -> Unit,
    onShowLogin: () -> Unit,
    loggedIn: Boolean? = null,
    isAdminState: Boolean? = null
) {
    val cfg by AppUiConfigStore.config.collectAsState()
    val page = remember(cfg, pageKey) { AppUiConfigStore.page(pageKey, cfg) }
    val context = LocalContext.current
    val title = page?.optString("title")?.trim().orEmpty().ifBlank { pageKey }
    val subtitle = page?.optString("subtitle")?.trim().orEmpty()
    val backTo = page?.optString("back_to")?.trim().orEmpty()
    val requiresAdmin = page?.optBoolean("requires_admin", false) ?: false
    val requiresLogin = (page?.optBoolean("requires_login", false) ?: false) || requiresAdmin
    val state = remember(pageKey) { mutableStateMapOf<String, String>() }
    val scope = rememberCoroutineScope()
    val api = remember { I2vApi(context.applicationContext) }
    val rt = remember(pageKey) { SduiRuntime(context, api, state, scope, onBack, onNavigate, onShowLogin) }
    val logged = loggedIn ?: api.hasToken()
    val admin = isAdminState ?: api.isAdmin()
    val configVersion = cfg.optInt("version", 0)
    LaunchedEffect(pageKey, configVersion, rt.reload.value, logged, admin) {
        val p = page ?: return@LaunchedEffect
        if ((requiresAdmin && !admin) || (requiresLogin && !logged)) return@LaunchedEffect
        val init = p.optJSONArray("init") ?: return@LaunchedEffect
        for (i in 0 until init.length()) {
            val o = init.optJSONObject(i) ?: continue
            runConfigAction(o, rt)
        }
    }
    Column(
        Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
    ) {
        Surface(color = MaterialTheme.colorScheme.background) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                TextButton(onClick = { if (backTo.isNotBlank()) onNavigate(backTo) else onBack() }) { Text("← 返回") }
                Text(
                    sduiInterpolate(title, state),
                    fontWeight = FontWeight.ExtraBold,
                    fontSize = 17.sp,
                    modifier = Modifier.weight(1f)
                )
                Text(
                    "配置实时同步",
                    fontSize = 10.sp,
                    color = Color(0xFF1F8B61),
                    fontWeight = FontWeight.Bold
                )
            }
        }
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            if (page == null) {
                Text("该页面尚未配置，请在网页端配置中心配置页面「$pageKey」。", fontSize = 13.sp)
                return@Column
            }
            if ((requiresAdmin && !admin) || (requiresLogin && !logged)) {
                val needLoginOnly = !admin && !logged
                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = Color.White,
                    border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        val heading = when {
                            requiresAdmin && !admin && !logged -> "请先登录管理员账号"
                            requiresAdmin && !admin -> "需要管理员权限"
                            else -> "请先登录后使用"
                        }
                        val desc = when {
                            requiresAdmin && !admin && !logged -> "登录后即可查看和管理该页面。"
                            requiresAdmin && !admin -> "当前账号不是管理员，无法查看该页面。"
                            else -> "游客模式：登录后即可同步账号数据并保存项目。"
                        }
                        Text(heading, fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Color(0xFF2B2520))
                        Text(desc, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        if (!logged && (needLoginOnly || requiresLogin)) {
                            Button(
                                onClick = onShowLogin,
                                shape = RoundedCornerShape(10.dp),
                                modifier = Modifier.fillMaxWidth()
                            ) { Text("登录", fontSize = 13.sp, fontWeight = FontWeight.Bold) }
                        }
                    }
                }
                Spacer(Modifier.height(18.dp))
                return@Column
            }
            if (subtitle.isNotBlank()) {
                Text(
                    sduiInterpolate(subtitle, state),
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            RenderConfigComponents(page.optJSONArray("components"), rt)
            Spacer(Modifier.height(18.dp))
        }
    }
}

@Composable
private fun RenderConfigComponents(arr: JSONArray?, rt: SduiRuntime) {
    if (arr == null) return
    for (i in 0 until arr.length()) {
        val o = arr.optJSONObject(i) ?: continue
        when (o.optString("type").trim().lowercase()) {
            "text", "heading", "title" -> RenderConfigText(o, rt)
            "card" -> RenderConfigCard(o, rt)
            "row" -> {
                Row(
                    Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    RenderConfigComponents(o.optJSONArray("components"), rt)
                }
            }
            "column", "section" -> {
                Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (o.optString("title").isNotBlank()) RenderConfigText(o, rt)
                    RenderConfigComponents(o.optJSONArray("components"), rt)
                }
            }
            "divider" -> HorizontalDivider(Modifier.fillMaxWidth().padding(vertical = 2.dp))
            "spacer" -> Spacer(Modifier.height((o.optInt("height", 10)).coerceIn(1, 120).dp))
            "button" -> RenderConfigButton(o, rt)
            "list" -> RenderConfigList(o, rt)
            "notice" -> RenderConfigNotice(o, rt)
            "admin_models", "admin_model_groups", "models" -> RenderAdminModels(rt)
            "input", "textfield" -> RenderConfigInput(o, rt, multiline = false)
            "textarea", "multiline" -> RenderConfigInput(o, rt, multiline = true)
            "select", "dropdown" -> RenderConfigSelect(o, rt)
            "toggle", "switch" -> RenderConfigToggle(o, rt)
            "progress", "progressbar" -> RenderConfigProgress(o, rt)
            "image", "img" -> RenderConfigImage(o, rt)
            "paged_list", "paginated_list", "api_list", "data_list" -> RenderConfigPagedList(o, rt)
            "form" -> RenderConfigForm(o, rt)
            "upload", "file_upload", "media_picker", "image_upload", "video_upload", "audio_upload" -> RenderConfigUpload(o, rt)
            "video", "video_player", "media_video" -> RenderConfigVideo(o, rt)
            "audio", "audio_player", "media_audio" -> RenderConfigAudio(o, rt)
            "async_job", "job_runner", "poll_job" -> RenderConfigAsyncJob(o, rt)
            else -> RenderConfigText(o, rt)
        }
    }
}

@Composable
private fun RenderConfigText(o: JSONObject, rt: SduiRuntime) {
    val text = sduiInterpolate(o.optString("text").ifBlank { o.optString("title") }, rt.state).trim()
    if (text.isBlank()) return
    val type = o.optString("type").lowercase()
    val size = when {
        type == "title" -> 19.sp
        type == "heading" -> 16.sp
        o.optString("size") == "large" -> 16.sp
        o.optString("size") == "small" -> 11.sp
        else -> 13.sp
    }
    val bold = o.optBoolean("bold", type == "heading" || type == "title")
    val color = parseColor(o.optString("color")) ?: if (bold) Color(0xFF2B2520) else MaterialTheme.colorScheme.onSurfaceVariant
    Text(
        text,
        fontSize = size,
        lineHeight = (size.value + 6).sp,
        fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal,
        color = color
    )
}

@Composable
private fun RenderConfigNotice(o: JSONObject, rt: SduiRuntime) {
    val text = sduiInterpolate(o.optString("text").ifBlank { o.optString("title") }, rt.state).trim()
    if (text.isBlank()) return
    Surface(
        shape = RoundedCornerShape(10.dp),
        color = Color(0xFFFFF8EC),
        border = BorderStroke(1.dp, Color(0xFFF1DFC2)),
        modifier = Modifier.fillMaxWidth()
    ) {
        Text(
            text,
            modifier = Modifier.padding(10.dp),
            fontSize = 12.sp,
            lineHeight = 17.sp,
            color = Color(0xFF6B4A20)
        )
    }
}

@Composable
private fun RenderConfigCard(o: JSONObject, rt: SduiRuntime) {
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = Color.White,
        border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            val title = sduiInterpolate(o.optString("title"), rt.state).trim()
            if (title.isNotBlank()) {
                Text(title, fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Color(0xFF2B2520))
            }
            val text = sduiInterpolate(o.optString("text"), rt.state).trim()
            if (text.isNotBlank()) {
                Text(text, fontSize = 12.5.sp, lineHeight = 18.sp, color = Color(0xFF5F574B))
            }
            RenderConfigComponents(o.optJSONArray("components"), rt)
        }
    }
}

@Composable
private fun RenderConfigButton(o: JSONObject, rt: SduiRuntime) {
    val label = sduiInterpolate(
        o.optString("label").ifBlank { o.optString("text") }.ifBlank { "确定" }, rt.state
    ).trim().ifBlank { "确定" }
    val primary = o.optString("style").lowercase() != "outline"
    val click: () -> Unit = {
        rt.scope.launch { runConfigAction(o, rt) }
        Unit
    }
    if (primary) {
        Button(
            onClick = click,
            shape = RoundedCornerShape(11.dp),
            colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.primary),
            modifier = Modifier.fillMaxWidth()
        ) { Text(label, fontSize = 13.sp, fontWeight = FontWeight.Bold) }
    } else {
        OutlinedButton(
            onClick = click,
            shape = RoundedCornerShape(11.dp),
            modifier = Modifier.fillMaxWidth()
        ) { Text(label, fontSize = 13.sp) }
    }
}

@Composable
private fun RenderConfigList(o: JSONObject, rt: SduiRuntime) {
    val arr = o.optJSONArray("items") ?: return
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        for (i in 0 until arr.length()) {
            val item = arr.opt(i)
            val obj = if (item is JSONObject) item else JSONObject().put("title", item?.toString().orEmpty())
            val title = sduiInterpolate(obj.optString("title").ifBlank { obj.optString("text") }, rt.state)
            val sub = sduiInterpolate(obj.optString("subtitle"), rt.state)
            val clickable = obj.has("action") || obj.has("url") || obj.has("onClick")
            Surface(
                shape = RoundedCornerShape(10.dp),
                color = Color.White,
                border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
                modifier = Modifier
                    .fillMaxWidth()
                    .then(
                        if (clickable) Modifier.clickable {
                            val act = JSONObject(obj.toString())
                            if (!act.has("action") && act.has("url")) act.put("action", "url")
                            rt.scope.launch { runConfigAction(act, rt) }
                        } else Modifier
                    )
            ) {
                Column(Modifier.padding(11.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(title, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFF2B2520))
                    if (sub.isNotBlank()) {
                        Text(sub, fontSize = 11.5.sp, lineHeight = 16.sp, color = Color(0xFF7A6A5B))
                    }
                }
            }
        }
    }
}

@Composable
private fun RenderConfigInput(o: JSONObject, rt: SduiRuntime, multiline: Boolean) {
    val label = sduiInterpolate(o.optString("label").ifBlank { o.optString("title") }, rt.state).trim()
    val placeholder = sduiInterpolate(o.optString("placeholder"), rt.state)
    val bind = sduiBindKey(o)
    val defVal = sduiInterpolate(o.optString("value").ifBlank { o.optString("default") }, rt.state)
    var local by remember { mutableStateOf(defVal) }
    val cur = if (bind.isNotBlank()) rt.state[bind] ?: defVal else local
    LaunchedEffect(bind) {
        if (bind.isNotBlank() && !rt.state.containsKey(bind)) rt.state[bind] = defVal
    }
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (label.isNotBlank()) {
            Text(label, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFF5F574B))
        }
        OutlinedTextField(
            value = cur,
            onValueChange = { v ->
                if (bind.isNotBlank()) rt.state[bind] = v else local = v
            },
            enabled = o.optBoolean("enabled", true),
            modifier = Modifier.fillMaxWidth().heightIn(min = if (multiline) 96.dp else 52.dp),
            placeholder = { if (placeholder.isNotBlank()) Text(placeholder, fontSize = 12.sp) },
            singleLine = !multiline,
            maxLines = if (multiline) o.optInt("max_lines", 8).coerceIn(2, 20) else 1,
            textStyle = MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp),
            shape = RoundedCornerShape(10.dp)
        )
    }
}

@Composable
private fun RenderConfigSelect(o: JSONObject, rt: SduiRuntime) {
    val label = sduiInterpolate(o.optString("label").ifBlank { o.optString("title") }, rt.state).trim()
    val bind = sduiBindKey(o)
    val optionsApi = sduiInterpolate(
        o.optString("options_api").ifBlank { o.optString("options_url") }, rt.state
    ).trim()
    val optionValueKey = o.optString("option_value").trim().ifBlank { "name" }
    val optionLabelKey = o.optString("option_label").trim().ifBlank { "label" }
    val blankLabel = sduiInterpolate(o.optString("blank_label"), rt.state).trim()
    val opts = o.optJSONArray("options") ?: JSONArray()
    val staticOptions = ArrayList<PickerOption>()
    for (i in 0 until opts.length()) {
        val item = opts.opt(i)
        when (item) {
            is JSONObject -> {
                val rawValue = item.optString("value").ifBlank { item.optString("label") }.trim()
                val rawLabel = item.optString("label").ifBlank { item.optString("title") }.ifBlank { rawValue }.trim()
                val value = sduiInterpolate(rawValue, rt.state).trim()
                val lb = sduiInterpolate(rawLabel, rt.state).trim()
                if (value.isNotBlank() || lb.isNotBlank()) staticOptions.add(PickerOption(value.ifBlank { lb }, lb.ifBlank { value }))
            }
            null -> {}
            else -> {
                val s = sduiInterpolate(item.toString(), rt.state).trim()
                if (s.isNotBlank()) staticOptions.add(PickerOption(s, s))
            }
        }
    }
    if (blankLabel.isNotBlank() && staticOptions.none { it.value.isEmpty() }) {
        staticOptions.add(0, PickerOption("", blankLabel))
    }
    var remoteOptions by remember(optionsApi) { mutableStateOf<List<PickerOption>?>(null) }
    var loadingOptions by remember(optionsApi) { mutableStateOf(false) }
    LaunchedEffect(optionsApi, rt.reload.value) {
        if (optionsApi.isBlank()) return@LaunchedEffect
        loadingOptions = true
        try {
            val res = rt.api.sduiRequest(optionsApi, "GET", null)
            val arr = sduiExtractArray(res, o.optString("options_path").trim())
            val list = ArrayList<PickerOption>()
            if (arr != null) {
                for (i in 0 until arr.length()) {
                    val item = arr.optJSONObject(i) ?: continue
                    val value = item.optString(optionValueKey).trim()
                        .ifBlank { item.optString("value").trim() }
                        .ifBlank { item.optString("name").trim() }
                        .ifBlank { item.optString("code").trim() }
                    val lb = item.optString(optionLabelKey).trim()
                        .ifBlank { item.optString("label").trim() }
                        .ifBlank { item.optString("name").trim() }
                        .ifBlank { value }
                    if (value.isNotBlank() || lb.isNotBlank()) {
                        list.add(PickerOption(value.ifBlank { lb }, sduiInterpolate(lb.ifBlank { value }, rt.state)))
                    }
                }
            }
            if (blankLabel.isNotBlank() && list.none { it.value.isEmpty() }) {
                list.add(0, PickerOption("", blankLabel))
            }
            if (list.isNotEmpty()) remoteOptions = list
        } catch (_: Exception) {
        } finally {
            loadingOptions = false
        }
    }
    val options = remoteOptions ?: staticOptions
    val configured = sduiInterpolate(o.optString("value").ifBlank { o.optString("default") }, rt.state).trim()
    val optionsKey = options.joinToString("|") { it.value + "=" + it.label }
    LaunchedEffect(optionsKey, bind, loadingOptions) {
        if (loadingOptions || options.isEmpty()) return@LaunchedEffect
        if (bind.isNotBlank() && !rt.state.containsKey(bind)) {
            val pick = configured.ifBlank { options.firstOrNull()?.value.orEmpty() }
            rt.state[bind] = pick
        }
    }
    val defVal = configured.ifBlank { options.firstOrNull()?.value.orEmpty() }
    var local by remember { mutableStateOf(defVal) }
    val cur = if (bind.isNotBlank()) rt.state[bind] ?: defVal else local
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (label.isNotBlank()) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(label, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFF5F574B))
                if (loadingOptions) CircularProgressIndicator(Modifier.size(12.dp), strokeWidth = 1.5.dp)
            }
        }
        DropdownPicker(
            selectedValue = cur,
            options = options,
            enabled = o.optBoolean("enabled", true),
            onSelected = { v -> if (bind.isNotBlank()) rt.state[bind] = v else local = v },
            modifier = Modifier.fillMaxWidth()
        )
    }
}

@Composable
private fun RenderConfigToggle(o: JSONObject, rt: SduiRuntime) {
    val label = sduiInterpolate(o.optString("label").ifBlank { o.optString("title") }, rt.state).trim()
    val bind = sduiBindKey(o)
    val defVal = sduiInterpolate(o.optString("value").ifBlank { o.optString("default") }, rt.state)
        .ifBlank { "false" }.toBoolean()
    var local by remember { mutableStateOf(defVal) }
    val cur = if (bind.isNotBlank()) (rt.state[bind] ?: defVal.toString()).toBoolean() else local
    LaunchedEffect(bind) {
        if (bind.isNotBlank() && !rt.state.containsKey(bind)) rt.state[bind] = defVal.toString()
    }
    Surface(
        shape = RoundedCornerShape(10.dp),
        color = Color.White,
        border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(label.ifBlank { "开关" }, fontSize = 13.sp, color = Color(0xFF2B2520), modifier = Modifier.weight(1f))
            Switch(
                checked = cur,
                enabled = o.optBoolean("enabled", true),
                onCheckedChange = { v ->
                    if (bind.isNotBlank()) rt.state[bind] = v.toString() else local = v
                }
            )
        }
    }
}

@Composable
private fun RenderConfigProgress(o: JSONObject, rt: SduiRuntime) {
    val label = sduiInterpolate(o.optString("label").ifBlank { o.optString("title") }, rt.state).trim()
    val bind = sduiBindKey(o)
    val raw = (if (bind.isNotBlank()) rt.state[bind] else null)
        ?: sduiInterpolate(o.optString("value").ifBlank { o.optString("default") }, rt.state)
    val num = raw.trim().toFloatOrNull() ?: 0f
    val p = (if (num > 1f) num / 100f else num).coerceIn(0f, 1f)
    val pct = (p * 100).toInt().coerceIn(0, 100)
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (label.isNotBlank()) {
                Text(label, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFF5F574B), modifier = Modifier.weight(1f))
            } else {
                Spacer(Modifier.weight(1f))
            }
            Text("$pct%", fontSize = 11.5.sp, fontWeight = FontWeight.Bold, color = Color(0xFF7A5A42))
        }
        LinearProgressIndicator(
            progress = { p },
            modifier = Modifier.fillMaxWidth().height(7.dp).clip(RoundedCornerShape(999.dp)),
            color = MaterialTheme.colorScheme.primary,
            trackColor = Color(0xFFEADFD3)
        )
    }
}

@Composable
private fun RenderConfigImage(o: JSONObject, rt: SduiRuntime) {
    val url = sduiInterpolate(o.optString("url").ifBlank { o.optString("src") }, rt.state).trim()
    val height = o.optInt("height", 180).coerceIn(60, 600)
    val caption = sduiInterpolate(o.optString("caption"), rt.state).trim()
    var bmp by remember(url) { mutableStateOf<ImageBitmap?>(null) }
    var loading by remember(url) { mutableStateOf(url.isNotBlank()) }
    var failed by remember(url) { mutableStateOf(false) }
    LaunchedEffect(url) {
        loading = url.isNotBlank()
        failed = false
        bmp = if (url.isBlank()) null else try {
            rt.api.loadBitmap(url)?.asImageBitmap()
        } catch (_: Exception) {
            null
        }
        failed = url.isNotBlank() && bmp == null
        loading = false
    }
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Surface(
            shape = RoundedCornerShape(10.dp),
            color = Color(0xFFF3EEE5),
            border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
            modifier = Modifier.fillMaxWidth().height(height.dp)
        ) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                val b = bmp
                if (b != null) {
                    Image(
                        bitmap = b,
                        contentDescription = caption.ifBlank { "图片" },
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize()
                    )
                } else {
                    Text(
                        if (loading) "图片加载中…" else if (url.isBlank()) "未配置图片" else if (failed) "图片加载失败" else "",
                        fontSize = 12.sp,
                        color = Color(0xFF7A6A5B)
                    )
                }
            }
        }
        if (caption.isNotBlank()) {
            Text(caption, fontSize = 11.sp, color = Color(0xFF7A6A5B))
        }
    }
}

@Composable
private fun RenderConfigPagedList(o: JSONObject, rt: SduiRuntime) {
    val source = sduiInterpolate(
        o.optString("source").ifBlank { o.optString("api") }.ifBlank { o.optString("url") }, rt.state
    ).trim()
    val method = o.optString("method", "GET").ifBlank { "GET" }.uppercase()
    val dataPath = o.optString("data_path").trim()
    val pageSize = o.optInt("page_size", 10).coerceIn(1, 50)
    val listKey = o.optString("id").ifBlank { source }.ifBlank { "list" }.hashCode().toString()
    var loading by remember(source) { mutableStateOf(true) }
    var error by remember(source) { mutableStateOf("") }
    var items by remember(source) { mutableStateOf<List<JSONObject>>(emptyList()) }
    var reload by remember(source) { mutableStateOf(0) }
    var page by remember(source) { mutableStateOf(0) }
    LaunchedEffect(source, reload, rt.reload.value) {
        loading = true
        error = ""
        try {
            if (source.isBlank()) throw IllegalStateException("未配置列表数据源")
            val res = rt.api.sduiRequest(source, method, null)
            val arr = sduiExtractArray(res, dataPath)
            val list = ArrayList<JSONObject>()
            if (arr != null) for (i in 0 until arr.length()) {
                val it = arr.opt(i)
                list.add(if (it is JSONObject) it else JSONObject().put("title", it?.toString().orEmpty()))
            }
            items = list
            page = 0
        } catch (e: Exception) {
            error = (e as? I2vApiException)?.message ?: e.message ?: "列表读取失败"
            items = emptyList()
        } finally {
            loading = false
        }
    }
    val title = sduiInterpolate(o.optString("title"), rt.state).trim()
    val totalPages = if (items.isEmpty()) 1 else (items.size + pageSize - 1) / pageSize
    val safePage = page.coerceIn(0, totalPages - 1)
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(7.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                (if (title.isNotBlank()) "$title · " else "") + "共 ${items.size} 条",
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                color = Color(0xFF7A5A42),
                modifier = Modifier.weight(1f)
            )
            OutlinedButton(
                onClick = { reload += 1 },
                shape = RoundedCornerShape(10.dp),
                contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
            ) { Text("刷新", fontSize = 11.sp, fontWeight = FontWeight.Bold) }
        }
        if (loading) {
            Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
                Spacer(Modifier.width(8.dp))
                Text("正在读取列表…", fontSize = 12.sp, color = Color(0xFF7A6A5B))
            }
        } else if (error.isNotBlank()) {
            Surface(
                shape = RoundedCornerShape(10.dp),
                color = Color(0xFFFFF4F0),
                border = BorderStroke(1.dp, Color(0xFFE9B7A8)),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(Modifier.fillMaxWidth().padding(10.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    Text("列表读取失败：$error", fontSize = 12.sp, color = Color(0xFF9A2E1B))
                    OutlinedButton(
                        onClick = { reload += 1 },
                        shape = RoundedCornerShape(9.dp),
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                    ) { Text("重试", fontSize = 11.sp) }
                }
            }
        } else if (items.isEmpty()) {
            Text(
                sduiInterpolate(o.optString("empty_text").ifBlank { "暂无数据" }, rt.state),
                fontSize = 12.sp,
                color = Color(0xFF7A6A5B)
            )
        } else {
            val pageItems = items.drop(safePage * pageSize).take(pageSize)
            val itemActions = o.optJSONArray("item_actions")
            pageItems.forEachIndexed { idx, item ->
                val itemState = HashMap<String, String>(rt.state)
                sduiStateFlatten(item, "", itemState)
                if (itemState["title"].isNullOrBlank()) {
                    itemState["title"] = item.optString("title").ifBlank { item.optString("name") }.ifBlank { item.optString("label") }
                }
                if (itemState["subtitle"].isNullOrBlank()) {
                    itemState["subtitle"] = item.optString("subtitle").ifBlank { item.optString("desc") }.ifBlank { item.optString("description") }
                }
                val titleTpl = o.optString("title_template").ifBlank { "{{title}}" }
                val subTpl = o.optString("subtitle_template").ifBlank { "{{subtitle}}" }
                val itemTitle = sduiInterpolate(titleTpl, itemState).ifBlank { sduiInterpolate(item.optString("name").ifBlank { item.optString("label") }, itemState) }
                val itemSub = sduiInterpolate(subTpl, itemState)
                val itemAction = o.optJSONObject("item_action")
                val actionObj: JSONObject? = when {
                    itemAction != null -> sduiResolveObject(itemAction, itemState)
                    item.has("action") || item.has("url") -> {
                        val tmp = JSONObject(item.toString())
                        val ks = tmp.keys()
                        while (ks.hasNext()) {
                            val k = ks.next()
                            val v = tmp.opt(k)
                            if (v is String) tmp.put(k, sduiInterpolate(v, itemState))
                        }
                        if (!tmp.has("action") && tmp.has("url")) tmp.put("action", "url")
                        tmp
                    }
                    else -> null
                }
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = Color.White,
                    border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
                    modifier = Modifier
                        .fillMaxWidth()
                        .then(
                            if (actionObj != null) Modifier.clickable {
                                val act = actionObj
                                rt.scope.launch { runConfigAction(act, rt) }
                            } else Modifier
                        )
                ) {
                    Column(Modifier.fillMaxWidth().padding(11.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        Text(itemTitle.ifBlank { "第 ${safePage * pageSize + idx + 1} 项" }, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFF2B2520))
                        if (itemSub.isNotBlank()) {
                            Text(itemSub, fontSize = 11.5.sp, lineHeight = 16.sp, color = Color(0xFF7A6A5B))
                        }
                        if (itemActions != null && itemActions.length() > 0) {
                            Row(
                                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                for (ai in 0 until itemActions.length()) {
                                    val act = itemActions.optJSONObject(ai) ?: continue
                                    val rawLabel = act.optString("label").ifBlank { act.optString("text") }.ifBlank { "操作" }
                                    val lb = sduiInterpolate(rawLabel, itemState).trim().ifBlank { "操作" }
                                    val resolved = sduiResolveObject(act, itemState)
                                    OutlinedButton(
                                        onClick = { rt.scope.launch { runConfigAction(resolved, rt) } },
                                        shape = RoundedCornerShape(9.dp),
                                        contentPadding = PaddingValues(horizontal = 9.dp, vertical = 3.dp)
                                    ) { Text(lb, fontSize = 11.5.sp, fontWeight = FontWeight.Bold) }
                                }
                            }
                        }
                    }
                }
            }
            if (totalPages > 1) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedButton(
                        onClick = { if (safePage > 0) page = safePage - 1 },
                        enabled = safePage > 0,
                        shape = RoundedCornerShape(9.dp),
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                    ) { Text("上一页", fontSize = 11.5.sp) }
                    Text("第 ${safePage + 1} / $totalPages 页", fontSize = 11.5.sp, color = Color(0xFF7A6A5B), modifier = Modifier.weight(1f))
                    OutlinedButton(
                        onClick = { if (safePage + 1 < totalPages) page = safePage + 1 },
                        enabled = safePage + 1 < totalPages,
                        shape = RoundedCornerShape(9.dp),
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                    ) { Text("下一页", fontSize = 11.5.sp) }
                }
            }
        }
    }
}

@Composable
private fun RenderConfigForm(o: JSONObject, rt: SduiRuntime) {
    var submitting by remember { mutableStateOf(false) }
    var resultText by remember { mutableStateOf("") }
    val title = sduiInterpolate(o.optString("title"), rt.state).trim()
    val submitLabel = sduiInterpolate(
        o.optString("submit_label").ifBlank { o.optString("button") }.ifBlank { "提交" }, rt.state
    ).trim().ifBlank { "提交" }
    val apiPath = sduiInterpolate(
        o.optString("api").ifBlank { o.optString("submit_api") }.ifBlank { o.optString("submit_url") }, rt.state
    ).trim()
    val method = o.optString("method", "POST").ifBlank { "POST" }.uppercase()
    val successMsg = sduiInterpolate(
        o.optString("success_message").ifBlank { "提交成功" }, rt.state
    ).trim().ifBlank { "提交成功" }
    val resultBind = o.optString("result_bind").trim()
    val resultField = o.optString("result_message_field").trim()
    val showResult = o.optBoolean("show_result", true)
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = Color.White,
        border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (title.isNotBlank()) {
                Text(title, fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Color(0xFF2B2520))
            }
            RenderConfigComponents(o.optJSONArray("components"), rt)
            Button(
                onClick = {
                    if (!submitting) {
                        rt.scope.launch {
                            submitting = true
                            resultText = ""
                            try {
                                if (apiPath.isNotBlank()) {
                                    val payload = if (method == "GET" || method == "HEAD") null else sduiResolveBody(o, rt)
                                    val res = rt.api.sduiRequest(apiPath, method, payload)
                                    if (resultBind.isNotBlank()) sduiApplyApiResult(resultBind, res, rt.state)
                                    if (o.optBoolean("refresh", false) || o.optBoolean("reload", false)) rt.reload.value += 1
                                    val summary = if (resultField.isNotBlank()) {
                                        res.optString(resultField).ifBlank {
                                            res.optJSONObject("data")?.optString(resultField).orEmpty()
                                        }.trim()
                                    } else ""
                                    val msg = summary.ifBlank { successMsg }
                                    resultText = msg
                                    Toast.makeText(rt.context, msg, Toast.LENGTH_SHORT).show()
                                } else {
                                    runConfigAction(o, rt)
                                }
                            } catch (e: Exception) {
                                val msg = (e as? I2vApiException)?.message ?: e.message ?: "请求失败"
                                resultText = "失败：$msg"
                                Toast.makeText(rt.context, "失败：$msg", Toast.LENGTH_LONG).show()
                            } finally {
                                submitting = false
                            }
                        }
                    }
                },
                enabled = !submitting,
                shape = RoundedCornerShape(11.dp),
                modifier = Modifier.fillMaxWidth()
            ) {
                Text(if (submitting) "提交中…" else submitLabel, fontSize = 13.sp, fontWeight = FontWeight.Bold)
            }
            if (showResult && resultText.isNotBlank()) {
                Text(
                    resultText,
                    fontSize = 11.5.sp,
                    lineHeight = 16.sp,
                    color = if (resultText.startsWith("失败")) Color(0xFFB3261E) else Color(0xFF1F6B49)
                )
            }
        }
    }
}

@Composable
private fun RenderAdminModels(rt: SduiRuntime) {
    val api = rt.api
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf("") }
    var groups by remember { mutableStateOf<JSONObject?>(null) }
    var reloadTick by remember { mutableStateOf(0) }
    LaunchedEffect(reloadTick) {
        loading = true
        error = ""
        try {
            val r = api.adminModels()
            groups = r.optJSONObject("groups") ?: JSONObject()
        } catch (e: Exception) {
            error = (e as? I2vApiException)?.message ?: e.message ?: "模型配置读取失败"
            groups = null
        } finally {
            loading = false
        }
    }
    if (loading) {
        Surface(
            shape = RoundedCornerShape(12.dp),
            color = Color.White,
            border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
            modifier = Modifier.fillMaxWidth()
        ) {
            Row(
                Modifier.fillMaxWidth().padding(14.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
                Spacer(Modifier.width(8.dp))
                Text("正在读取服务器模型配置…", fontSize = 12.5.sp, color = Color(0xFF7A6A5B))
            }
        }
        return
    }
    if (error.isNotBlank() && groups == null) {
        Surface(
            shape = RoundedCornerShape(12.dp),
            color = Color.White,
            border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
            modifier = Modifier.fillMaxWidth()
        ) {
            Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                Text("模型配置读取失败", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Color(0xFF2B2520))
                Text(error, fontSize = 12.sp, color = Color(0xFFB3261E))
                OutlinedButton(onClick = { reloadTick += 1 }, shape = RoundedCornerShape(10.dp)) {
                    Text("重试", fontSize = 12.sp)
                }
            }
        }
        return
    }
    val g = groups ?: JSONObject()
    val preferred = listOf("llm", "llm_outline", "llm_body", "vision", "image", "tts", "asr", "happywan", "aimasker", "mediakit", "videorepair", "tecmz")
    val available = g.keys().asSequence().toList()
    val keys = (preferred.filter { available.contains(it) } + available.filter { it !in preferred }.sorted()).distinct()
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(
            "共 ${keys.size} 个模型分组 · 网页端配置实时同步",
            fontSize = 11.5.sp,
            fontWeight = FontWeight.Bold,
            color = Color(0xFF7A5A42),
            modifier = Modifier.weight(1f)
        )
        OutlinedButton(
            onClick = { reloadTick += 1 },
            shape = RoundedCornerShape(10.dp),
            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
        ) { Text("刷新", fontSize = 11.sp, fontWeight = FontWeight.Bold) }
    }
    keys.forEach { key ->
        val o = g.optJSONObject(key) ?: return@forEach
        val label = o.optString("label").trim().ifBlank { key }
        val provider = o.optString("provider").trim()
        val baseUrl = o.optString("base_url").trim()
        val model = o.optString("model").trim()
        val keySet = o.optBoolean("api_key_set", false)
        val timeout = o.optString("timeout").trim().let { if (it.endsWith(".0")) it.dropLast(2) else it }
        Surface(
            shape = RoundedCornerShape(12.dp),
            color = Color.White,
            border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
            modifier = Modifier.fillMaxWidth()
        ) {
            Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        label,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Bold,
                        color = Color(0xFF2B2520),
                        modifier = Modifier.weight(1f)
                    )
                    Surface(
                        color = if (keySet) Color(0xFFE8F5E9) else Color(0xFFFFF3E0),
                        shape = RoundedCornerShape(999.dp)
                    ) {
                        Text(
                            if (keySet) "Key 已配置" else "Key 未配置",
                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                            fontSize = 10.5.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (keySet) Color(0xFF2E7D32) else Color(0xFFE65100)
                        )
                    }
                }
                if (provider.isNotBlank()) Text("商家：${adminProviderLabel(provider)}", fontSize = 12.sp, color = Color(0xFF5F574B))
                Text("接口地址：${baseUrl.ifBlank { "未配置" }}", fontSize = 12.sp, color = Color(0xFF5F574B))
                Text("模型名：${model.ifBlank { "未配置" }}", fontSize = 12.sp, color = Color(0xFF5F574B))
                if (timeout.isNotBlank()) Text("超时：${timeout} 秒", fontSize = 12.sp, color = Color(0xFF5F574B))
            }
        }
    }
}

private fun sduiDisplayName(context: Context, uri: Uri): String? = runCatching {
    context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
        if (c.moveToFirst()) c.getString(0) else null
    }
}.getOrNull()

@Composable
private fun RenderConfigUpload(o: JSONObject, rt: SduiRuntime) {
    val context = LocalContext.current
    val accept = o.optString("accept").trim().ifBlank {
        val t = o.optString("type").lowercase()
        when {
            t.contains("image") -> "image"
            t.contains("video") -> "video"
            t.contains("audio") -> "audio"
            else -> "media"
        }
    }.lowercase()
    val multiple = o.optBoolean("multiple", false)
    val maxCount = if (multiple) o.optInt("max_count", 9).coerceIn(1, 9) else 1
    val bindKey = sduiBindKey(o)
    val urlBind = o.optString("url_bind").trim().ifBlank { if (bindKey.isNotBlank()) bindKey + "_url" else "" }
    val listBind = o.optString("list_bind").trim()
    val namesBind = o.optString("names_bind").trim().ifBlank { if (bindKey.isNotBlank()) bindKey + "_names" else "" }
    val textBind = o.optString("text_bind").trim()
    val namePrefix = o.optString("name_prefix").trim().ifBlank { if (accept == "image") "image" else "media" }
    val label = sduiInterpolate(o.optString("label").ifBlank { o.optString("title") }, rt.state).trim()
    val hint = sduiInterpolate(o.optString("hint").ifBlank { o.optString("subtitle") }, rt.state).trim()
    val actionText = sduiInterpolate(o.optString("action_label"), rt.state).trim()
    val clearLabel = sduiInterpolate(o.optString("clear_label").ifBlank { "清空" }, rt.state).trim()
    val placeholder = sduiInterpolate(o.optString("placeholder"), rt.state).trim()
    var uploading by remember { mutableStateOf(false) }
    var progress by remember { mutableStateOf(0) }
    var errorText by remember { mutableStateOf("") }
    var urls by remember { mutableStateOf<List<String>>(emptyList()) }
    var names by remember { mutableStateOf<List<String>>(emptyList()) }
    val voiceApi = remember { VoiceApi(context.applicationContext) }

    fun applyState() {
        if (bindKey.isNotBlank()) rt.state[bindKey] = names.lastOrNull().orEmpty()
        if (urlBind.isNotBlank()) rt.state[urlBind] = urls.firstOrNull().orEmpty()
        if (listBind.isNotBlank()) rt.state[listBind] = JSONArray(urls).toString()
        if (namesBind.isNotBlank()) rt.state[namesBind] = JSONArray(names).toString()
        if (textBind.isNotBlank()) rt.state[textBind] = urls.joinToString("\n")
        rt.reload.value += 1
    }

    suspend fun runUploadedActions() {
        val arr = o.optJSONArray("on_uploaded") ?: return
        for (i in 0 until arr.length()) {
            val act = arr.optJSONObject(i) ?: continue
            runConfigAction(act, rt)
        }
    }

    suspend fun handleUris(uris: List<Uri>) {
        if (uris.isEmpty()) return
        if (!rt.api.hasToken()) {
            Toast.makeText(context, "请先登录后上传", Toast.LENGTH_SHORT).show()
            rt.onShowLogin()
            return
        }
        uploading = true
        errorText = ""
        try {
            for ((idx, uri) in uris.withIndex()) {
                if (urls.size >= maxCount) break
                progress = 0
                val (bytes, pickedName, mime) = withContext(Dispatchers.IO) {
                    val data = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                        ?: throw Exception("无法读取文件")
                    val nm = sduiDisplayName(context, uri)?.trim().orEmpty()
                        .ifBlank { "${namePrefix}_${System.currentTimeMillis()}_$idx" }
                    val mt = context.contentResolver.getType(uri).orEmpty().trim().ifBlank {
                        when (accept) {
                            "image" -> "image/jpeg"
                            "video" -> "video/mp4"
                            "audio" -> "audio/mp4"
                            else -> "application/octet-stream"
                        }
                    }
                    Triple(data, nm, mt)
                }
                val upName: String
                val upUrl: String
                if (accept == "image") {
                    val up = rt.api.upload(bytes, pickedName, mime)
                    upName = up.name
                    upUrl = up.url
                } else {
                    val up = voiceApi.uploadMedia(bytes, pickedName, mime) { p ->
                        Handler(Looper.getMainLooper()).post { progress = p }
                    }
                    upName = up.name
                    upUrl = up.url
                }
                if (maxCount <= 1) {
                    urls = listOf(upUrl)
                    names = listOf(upName)
                } else if (!urls.contains(upUrl)) {
                    urls = urls + upUrl
                    names = names + upName
                }
                applyState()
                runUploadedActions()
            }
        } catch (e: Exception) {
            errorText = "上传失败：${e.message ?: "未知错误"}"
            Toast.makeText(context, errorText, Toast.LENGTH_LONG).show()
        } finally {
            uploading = false
            progress = 0
        }
    }

    val singlePicker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) rt.scope.launch { handleUris(listOf(uri)) }
    }
    val multiPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) rt.scope.launch { handleUris(uris) }
    }
    fun launchPicker() {
        if (uploading || urls.size >= maxCount) return
        if (multiple) {
            val types = when (accept) {
                "image" -> arrayOf("image/*")
                "video" -> arrayOf("video/*")
                "audio" -> arrayOf("audio/*")
                else -> arrayOf("image/*", "video/*", "audio/*")
            }
            multiPicker.launch(types)
        } else {
            val mime = when (accept) {
                "image" -> "image/*"
                "video" -> "video/*"
                "audio" -> "audio/*"
                else -> "*/*"
            }
            singlePicker.launch(mime)
        }
    }

    Surface(
        shape = RoundedCornerShape(12.dp),
        color = Color.White,
        border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
            if (label.isNotBlank()) Text(label, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFF5F574B))
            if (hint.isNotBlank()) Text(hint, fontSize = 11.sp, lineHeight = 16.sp, color = Color(0xFF7A6A5B))
            OutlinedButton(
                onClick = { launchPicker() },
                enabled = !uploading && urls.size < maxCount,
                shape = RoundedCornerShape(11.dp),
                modifier = Modifier.fillMaxWidth()
            ) {
                Text(
                    if (uploading) "上传中 $progress%…" else actionText.ifBlank {
                        if (urls.isEmpty()) "从设备选择文件" else "继续添加"
                    },
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Bold
                )
            }
            if (uploading) {
                LinearProgressIndicator(
                    progress = { (progress.coerceIn(0, 100) / 100f) },
                    modifier = Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(999.dp)),
                    color = MaterialTheme.colorScheme.primary,
                    trackColor = Color(0xFFEADFD3)
                )
            }
            if (urls.isNotEmpty()) {
                if (accept == "image") {
                    RenderConfigImage(JSONObject().put("url", rt.api.resolveUrl(urls.first())).put("height", 120), rt)
                }
                Text(
                    "已上传 ${urls.size} 个文件：${names.lastOrNull() ?: urls.lastOrNull().orEmpty()}",
                    fontSize = 11.sp,
                    color = Color(0xFF1F6B49),
                    maxLines = 2
                )
                TextButton(
                    onClick = {
                        urls = emptyList()
                        names = emptyList()
                        applyState()
                    },
                    contentPadding = PaddingValues(0.dp)
                ) { Text(clearLabel.ifBlank { "清空" }, fontSize = 11.sp, color = Color(0xFF9A2E1B)) }
            } else if (placeholder.isNotBlank()) {
                Text(placeholder, fontSize = 11.sp, color = Color(0xFF7A6A5B))
            }
            if (errorText.isNotBlank()) Text(errorText, fontSize = 11.sp, color = Color(0xFFB3261E))
        }
    }
}

@Composable
private fun RenderConfigVideo(o: JSONObject, rt: SduiRuntime) {
    val bind = o.optString("bind").trim()
    val rawTpl = o.optString("url").ifBlank { o.optString("src") }
    val raw = if (rawTpl.isNotBlank()) sduiInterpolate(rawTpl, rt.state) else if (bind.isNotBlank()) rt.state[bind].orEmpty() else ""
    val resolved = raw.trim().let { if (it.isBlank()) "" else rt.api.resolveUrl(it) }
    val caption = sduiInterpolate(o.optString("caption"), rt.state).trim()
    val height = o.optInt("height", 200).coerceIn(120, 520)
    if (resolved.isNotBlank()) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            NativeVideoPlayer(
                url = resolved,
                modifier = Modifier.fillMaxWidth().height(height.dp).clip(RoundedCornerShape(10.dp))
            )
            if (caption.isNotBlank()) Text(caption, fontSize = 11.sp, color = Color(0xFF7A6A5B))
            if (o.optBoolean("show_actions", true)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Button(
                        onClick = {
                            runCatching {
                                rt.context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(resolved)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            }
                        },
                        shape = RoundedCornerShape(9.dp),
                        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp)
                    ) { Text("打开 / 下载", fontSize = 11.5.sp, fontWeight = FontWeight.Bold) }
                    OutlinedButton(
                        onClick = {
                            val cm = rt.context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                            cm?.setPrimaryClip(ClipData.newPlainText("aiju", resolved))
                            Toast.makeText(rt.context, "地址已复制", Toast.LENGTH_SHORT).show()
                        },
                        shape = RoundedCornerShape(9.dp),
                        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp)
                    ) { Text("复制地址", fontSize = 11.5.sp, fontWeight = FontWeight.Bold) }
                }
            }
        }
    } else {
        val emptyText = sduiInterpolate(o.optString("empty_text"), rt.state).trim()
        if (emptyText.isNotBlank()) Text(emptyText, fontSize = 12.sp, color = Color(0xFF7A6A5B))
    }
}

@Composable
private fun RenderConfigAudio(o: JSONObject, rt: SduiRuntime) {
    val bind = o.optString("bind").trim()
    val rawTpl = o.optString("url").ifBlank { o.optString("src") }
    val raw = if (rawTpl.isNotBlank()) sduiInterpolate(rawTpl, rt.state) else if (bind.isNotBlank()) rt.state[bind].orEmpty() else ""
    val resolved = raw.trim().let { if (it.isBlank()) "" else rt.api.resolveUrl(it) }
    val label = sduiInterpolate(o.optString("label"), rt.state).trim()
    var playing by remember(resolved) { mutableStateOf(false) }
    var player by remember(resolved) { mutableStateOf<MediaPlayer?>(null) }
    DisposableEffect(resolved) {
        onDispose {
            runCatching { player?.release() }
            player = null
        }
    }
    if (resolved.isNotBlank()) {
        Surface(
            shape = RoundedCornerShape(12.dp),
            color = Color.White,
            border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
            modifier = Modifier.fillMaxWidth()
        ) {
            Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (label.isNotBlank()) Text(label, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFF5F574B))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Button(
                        onClick = {
                            try {
                                if (playing) {
                                    player?.pause()
                                    playing = false
                                } else {
                                    val cur = player
                                    if (cur == null) {
                                        val mp = MediaPlayer()
                                        mp.setDataSource(resolved)
                                        mp.setOnPreparedListener { p ->
                                            p.start()
                                            playing = true
                                        }
                                        mp.setOnCompletionListener { playing = false }
                                        mp.setOnErrorListener { _, _, _ ->
                                            playing = false
                                            Toast.makeText(rt.context, "音频播放失败", Toast.LENGTH_SHORT).show()
                                            true
                                        }
                                        mp.prepareAsync()
                                        player = mp
                                    } else {
                                        if (cur.currentPosition > 0 && !cur.isPlaying) cur.seekTo(0)
                                        cur.start()
                                        playing = true
                                    }
                                }
                            } catch (e: Exception) {
                                playing = false
                                Toast.makeText(rt.context, "音频播放失败：${e.message ?: ""}", Toast.LENGTH_SHORT).show()
                            }
                        },
                        shape = RoundedCornerShape(9.dp)
                    ) { Text(if (playing) "暂停播放" else "播放音频", fontSize = 12.5.sp, fontWeight = FontWeight.Bold) }
                    if (o.optBoolean("show_actions", true)) {
                        OutlinedButton(
                            onClick = {
                                runCatching {
                                    rt.context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(resolved)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                                }
                            },
                            shape = RoundedCornerShape(9.dp),
                            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 6.dp)
                        ) { Text("打开 / 下载", fontSize = 11.5.sp, fontWeight = FontWeight.Bold) }
                    }
                }
            }
        }
    }
}

@Composable
private fun RenderConfigAsyncJob(o: JSONObject, rt: SduiRuntime) {
    val context = LocalContext.current
    val title = sduiInterpolate(o.optString("title"), rt.state).trim()
    val subtitle = sduiInterpolate(o.optString("subtitle"), rt.state).trim()
    val startLabel = sduiInterpolate(o.optString("start_label").ifBlank { "开始生成" }, rt.state).trim().ifBlank { "开始生成" }
    val runningLabel = sduiInterpolate(o.optString("running_label").ifBlank { "处理中…" }, rt.state).trim().ifBlank { "处理中…" }
    val cancelLabel = sduiInterpolate(o.optString("cancel_label").ifBlank { "停止生成" }, rt.state).trim().ifBlank { "停止生成" }
    val showProgress = o.optBoolean("show_progress", true)
    var running by remember { mutableStateOf(false) }
    var cancelled by remember { mutableStateOf(false) }
    var progress by remember { mutableStateOf(0) }
    var statusText by remember { mutableStateOf("") }
    var errorText by remember { mutableStateOf("") }
    var jobId by remember { mutableStateOf("") }

    fun cancelJob() {
        cancelled = true
        running = false
        statusText = sduiInterpolate(o.optString("cancelled_text").ifBlank { "已停止任务" }, rt.state).trim().ifBlank { "已停止任务" }
        val cancelApi = sduiInterpolate(o.optString("cancel_api"), rt.state).trim()
        if (cancelApi.isNotBlank()) {
            val method = o.optString("cancel_method", "POST").ifBlank { "POST" }.uppercase()
            val body = if (method == "GET" || method == "HEAD") null else sduiResolveBody(o, rt, "cancel_body", false)
            rt.scope.launch { runCatching { rt.api.sduiRequest(cancelApi, method, body) } }
        }
        Toast.makeText(context, statusText, Toast.LENGTH_SHORT).show()
    }

    fun startJob() {
        if (running) return
        if (!rt.api.hasToken()) {
            Toast.makeText(context, "请先登录后使用", Toast.LENGTH_SHORT).show()
            rt.onShowLogin()
            return
        }
        val startApi = sduiInterpolate(o.optString("start_api"), rt.state).trim()
        if (startApi.isBlank()) {
            Toast.makeText(context, "未配置任务接口", Toast.LENGTH_SHORT).show()
            return
        }
        running = true
        cancelled = false
        progress = 0
        errorText = ""
        jobId = ""
        statusText = sduiInterpolate(o.optString("starting_text").ifBlank { "正在提交任务…" }, rt.state).trim()
        rt.scope.launch {
            try {
                val startMethod = o.optString("start_method", "POST").ifBlank { "POST" }.uppercase()
                val startBody = if (startMethod == "GET" || startMethod == "HEAD") null else sduiResolveBody(o, rt, "start_body", false)
                val res = rt.api.sduiRequest(startApi, startMethod, startBody)
                if (res.has("success") && !res.optBoolean("success", true)) {
                    val msg = res.optString("detail").ifBlank { res.optString("message").ifBlank { "任务提交失败" } }
                    throw I2vApiException(msg, 0)
                }
                val jobPath = o.optString("job_id_path").trim()
                var jid = if (jobPath.isNotBlank()) sduiAnyString(sduiValueAtPath(res, jobPath)).trim() else ""
                if (jid.isBlank()) jid = sduiAnyString(sduiFindKey(res, listOf("job_id", "task_id", "taskId", "jid"))).trim()
                if (jid.isBlank()) throw I2vApiException("服务器没有返回任务编号", 0)
                jobId = jid
                val jobBind = o.optString("job_bind").trim()
                if (jobBind.isNotBlank()) rt.state[jobBind] = jid
                val startMsg = sduiInterpolate(o.optString("start_success_message").ifBlank { "任务已提交，正在处理…" }, rt.state).trim()
                if (startMsg.isNotBlank()) statusText = startMsg
                val statusTpl = o.optString("status_api").trim()
                if (statusTpl.isBlank()) {
                    progress = 100
                    running = false
                    val okMsg = sduiInterpolate(o.optString("success_message").ifBlank { "任务完成" }, rt.state).trim().ifBlank { "任务完成" }
                    statusText = okMsg
                    Toast.makeText(context, okMsg, Toast.LENGTH_SHORT).show()
                    o.optJSONObject("on_success")?.let { runConfigAction(it, rt) }
                    return@launch
                }
                val maxPolls = o.optInt("max_polls", 180).coerceAtLeast(1)
                val interval = o.optInt("poll_interval_ms", 2000).coerceAtLeast(300).toLong()
                val maxErrors = o.optInt("max_errors", 5).coerceAtLeast(1)
                val configuredSuccess = sduiStringList(o.opt("success_values"))
                val successVals = configuredSuccess.ifEmpty { listOf("SUCCESS", "SUCCEEDED", "DONE", "COMPLETED", "FINISH", "FINISHED") }
                    .map { it.uppercase() }.toSet()
                val configuredFail = sduiStringList(o.opt("fail_values"))
                val failVals = configuredFail.ifEmpty { listOf("FAILED", "FAIL", "ERROR", "CANCELLED", "CANCELED", "STOPPED") }
                    .map { it.uppercase() }.toSet()
                var consecutiveErrors = 0
                for (poll in 0 until maxPolls) {
                    if (cancelled) { running = false; return@launch }
                    delay(interval)
                    if (cancelled) { running = false; return@launch }
                    val statusApi = sduiInterpolate(statusTpl, rt.state).trim()
                    val statusMethod = o.optString("status_method", "GET").ifBlank { "GET" }.uppercase()
                    val statusBody = if (statusMethod == "GET" || statusMethod == "HEAD") null else sduiResolveBody(o, rt, "status_body", false)
                    val stRes: JSONObject
                    try {
                        stRes = rt.api.sduiRequest(statusApi, statusMethod, statusBody)
                        consecutiveErrors = 0
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        consecutiveErrors += 1
                        if (consecutiveErrors >= maxErrors) throw e
                        continue
                    }
                    val statusPath = o.optString("status_path").trim()
                    var stRaw = if (statusPath.isNotBlank()) sduiAnyString(sduiValueAtPath(stRes, statusPath)) else ""
                    if (stRaw.isBlank()) stRaw = sduiAnyString(sduiFindKey(stRes, listOf("status", "state", "phase")))
                    val st = stRaw.trim().uppercase()
                    val pPath = o.optString("progress_path").trim()
                    val pVal = if (pPath.isNotBlank()) sduiValueAtPath(stRes, pPath)
                    else sduiFindKey(stRes, listOf("provider_progress", "progress", "percent", "percentage"))
                    val pn = sduiAnyString(pVal).trim().toDoubleOrNull()
                    if (pn != null) {
                        val pp = if (pn > 0.0 && pn <= 1.0) pn * 100.0 else pn
                        progress = maxOf(progress, pp.roundToInt().coerceIn(0, 100))
                    }
                    val progBind = o.optString("progress_bind").trim()
                    if (progBind.isNotBlank()) rt.state[progBind] = progress.toString()
                    val stateBind = o.optString("status_bind").trim()
                    if (stateBind.isNotBlank()) rt.state[stateBind] = st
                    if (st in successVals) {
                        val urlPath = o.optString("result_url_path").trim()
                        var rawUrl = if (urlPath.isNotBlank()) sduiAnyString(sduiValueAtPath(stRes, urlPath)) else ""
                        if (rawUrl.trim().isBlank()) {
                            rawUrl = sduiAnyString(sduiFindKey(stRes, listOf("video_url", "output_url", "result_url", "url", "video", "output", "audio_url")))
                        }
                        rawUrl = rawUrl.trim()
                        if (rawUrl.isBlank() && o.optBoolean("result_required", true)) {
                            throw I2vApiException("任务完成但没有返回结果地址", 0)
                        }
                        if (rawUrl.isNotBlank()) {
                            val full = rt.api.resolveUrl(rawUrl)
                            val rb = o.optString("result_bind").trim()
                            if (rb.isNotBlank()) rt.state[rb] = full
                        }
                        progress = 100
                        running = false
                        val okMsg = sduiInterpolate(o.optString("success_message").ifBlank { "任务完成" }, rt.state).trim().ifBlank { "任务完成" }
                        statusText = okMsg
                        Toast.makeText(context, okMsg, Toast.LENGTH_SHORT).show()
                        o.optJSONObject("on_success")?.let { runConfigAction(it, rt) }
                        return@launch
                    }
                    if (st.isNotBlank() && st in failVals) {
                        val msg = sduiAnyString(sduiFindKey(stRes, listOf("error", "detail", "message"))).trim().ifBlank { "任务处理失败" }
                        throw I2vApiException(msg, 0)
                    }
                    val runningMsg = sduiInterpolate(o.optString("running_text").ifBlank { "任务处理中…" }, rt.state).trim()
                    val serverMsg = sduiAnyString(sduiFindKey(stRes, listOf("message"))).trim()
                    statusText = serverMsg.ifBlank { runningMsg }
                }
                throw I2vApiException(
                    sduiInterpolate(o.optString("timeout_message").ifBlank { "任务超时，请稍后重试" }, rt.state),
                    0
                )
            } catch (e: CancellationException) {
                running = false
                throw e
            } catch (e: Exception) {
                running = false
                val msg = (e as? I2vApiException)?.message ?: e.message ?: "任务失败"
                errorText = "失败：$msg"
                statusText = errorText
                Toast.makeText(context, errorText, Toast.LENGTH_LONG).show()
            }
        }
    }

    Surface(
        shape = RoundedCornerShape(12.dp),
        color = Color.White,
        border = BorderStroke(1.dp, Color(0xFFE7D9CA)),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (title.isNotBlank()) Text(title, fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Color(0xFF2B2520))
            if (subtitle.isNotBlank()) Text(subtitle, fontSize = 11.5.sp, lineHeight = 16.sp, color = Color(0xFF7A6A5B))
            if (showProgress && (running || progress > 0)) {
                LinearProgressIndicator(
                    progress = { (progress.coerceIn(0, 100) / 100f) },
                    modifier = Modifier.fillMaxWidth().height(7.dp).clip(RoundedCornerShape(999.dp)),
                    color = MaterialTheme.colorScheme.primary,
                    trackColor = Color(0xFFEADFD3)
                )
            }
            if (statusText.isNotBlank()) {
                Text(
                    statusText,
                    fontSize = 12.sp,
                    lineHeight = 17.sp,
                    color = if (errorText.isNotBlank()) Color(0xFFB3261E) else Color(0xFF7A6A5B)
                )
            }
            Button(
                onClick = { startJob() },
                enabled = !running,
                shape = RoundedCornerShape(11.dp),
                modifier = Modifier.fillMaxWidth()
            ) { Text(if (running) runningLabel else startLabel, fontSize = 13.sp, fontWeight = FontWeight.Bold) }
            if (running) {
                OutlinedButton(
                    onClick = { cancelJob() },
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.fillMaxWidth()
                ) { Text(cancelLabel, fontSize = 12.sp, fontWeight = FontWeight.SemiBold) }
            }
        }
    }
}

private fun sduiResolvePayload(payload: JSONObject, o: JSONObject, rt: SduiRuntime): JSONObject {
    val resolved = sduiResolveObject(payload, rt.state)
    return sduiTransformBody(
        resolved,
        sduiStringList(o.opt("parse_json_fields")).toSet(),
        sduiStringList(o.opt("array_fields")).toSet(),
        sduiStringList(o.opt("int_fields")).toSet(),
        sduiStringList(o.opt("float_fields")).toSet(),
        sduiStringList(o.opt("bool_fields")).toSet(),
        sduiStringList(o.opt("yuan_to_cents_fields")).toSet()
    )
}

private suspend fun runConfigAction(o: JSONObject, rt: SduiRuntime) {
    val action = sduiInterpolate(
        o.optString("action").ifBlank { o.optString("onClick") }, rt.state
    ).trim().lowercase()
    val target = sduiInterpolate(
        o.optString("target").ifBlank { o.optString("key") }.ifBlank { o.optString("page") }, rt.state
    ).trim()
    val message = sduiInterpolate(
        o.optString("message").ifBlank { o.optString("text") }, rt.state
    ).trim()
    try {
        when (action) {
            "back", "close" -> rt.onBack()
            "navigate", "open_feature", "open" -> if (target.isNotBlank()) rt.onNavigate(target)
            "login" -> rt.onShowLogin()
            "copy" -> {
                val cm = rt.context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                cm?.setPrimaryClip(ClipData.newPlainText("aiju", target.ifBlank { message }))
                Toast.makeText(rt.context, "已复制", Toast.LENGTH_SHORT).show()
            }
            "url", "open_url" -> {
                if (target.isNotBlank()) {
                    runCatching {
                        rt.context.startActivity(
                            Intent(Intent.ACTION_VIEW, Uri.parse(target)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                    }
                }
            }
            "refresh_config" -> {
                AppUiConfigStore.refreshNow(rt.context)
                Toast.makeText(rt.context, "已请求最新配置", Toast.LENGTH_SHORT).show()
            }
            "reload", "refresh" -> {
                rt.reload.value += 1
                if (message.isNotBlank()) Toast.makeText(rt.context, message, Toast.LENGTH_SHORT).show()
            }
            "set", "set_state" -> {
                val k = sduiBindKey(o)
                val v = sduiInterpolate(o.optString("value").ifBlank { o.optString("text") }, rt.state)
                if (k.isNotBlank()) rt.state[k] = v
                if (message.isNotBlank()) Toast.makeText(rt.context, message, Toast.LENGTH_SHORT).show()
            }
            "api", "api_call", "api_get", "api_post", "http" -> {
                val path = sduiInterpolate(
                    o.optString("api").ifBlank { o.optString("url") }.ifBlank { o.optString("target") }, rt.state
                ).trim()
                if (path.isNotBlank()) {
                    val method = when (action) {
                        "api_get" -> "GET"
                        "api_post" -> "POST"
                        else -> o.optString("method", "GET").ifBlank { "GET" }.uppercase()
                    }
                    val body = if (method == "GET" || method == "HEAD") null else sduiResolveBody(o, rt)
                    val res = rt.api.sduiRequest(path, method, body)
                    val rb = o.optString("result_bind").trim()
                    if (rb.isNotBlank()) sduiApplyApiResult(rb, res, rt.state)
                    if (o.optBoolean("refresh", false) || o.optBoolean("reload", false)) rt.reload.value += 1
                    val okMsg = sduiInterpolate(
                        o.optString("success_message").ifBlank { "请求成功" }, rt.state
                    ).trim().ifBlank { "请求成功" }
                    Toast.makeText(rt.context, okMsg, Toast.LENGTH_SHORT).show()
                }
            }
            "batch", "sequence" -> {
                val arr = o.optJSONArray("actions")
                if (arr != null) {
                    for (i in 0 until arr.length()) {
                        val sub = arr.optJSONObject(i) ?: continue
                        runConfigAction(sub, rt)
                    }
                }
            }
            "promo_wait" -> {
                val payload = o.optJSONObject("payload")
                if (payload == null) {
                    Toast.makeText(rt.context, "未配置 AI 任务参数", Toast.LENGTH_SHORT).show()
                } else {
                    val res = rt.api.promoWait(sduiResolvePayload(payload, o, rt))
                    val rb = o.optString("result_bind").trim()
                    if (rb.isNotBlank()) sduiApplyApiResult(rb, res, rt.state)
                    if (o.optBoolean("refresh", false) || o.optBoolean("reload", false)) rt.reload.value += 1
                    val msg = sduiInterpolate(
                        o.optString("success_message").ifBlank { "AI 处理完成" }, rt.state
                    ).trim().ifBlank { "AI 处理完成" }
                    Toast.makeText(rt.context, msg, Toast.LENGTH_SHORT).show()
                }
            }
            "save_quick_job" -> {
                val kind = sduiInterpolate(o.optString("kind"), rt.state).trim()
                val tmpl = o.optJSONObject("job")
                if (kind.isNotBlank() && tmpl != null) {
                    val job = sduiResolveObject(tmpl, rt.state)
                    val saved = CloudSync.upsertQuickJob(rt.context, kind, job)
                    val okMsg = sduiInterpolate(
                        o.optString("success_message").ifBlank { "已保存到项目管理" }, rt.state
                    ).trim().ifBlank { "已保存到项目管理" }
                    Toast.makeText(rt.context, if (saved) okMsg else "云端保存失败", Toast.LENGTH_SHORT).show()
                }
            }
            "save_cloud_array" -> {
                val key = sduiInterpolate(o.optString("key"), rt.state).trim()
                val tmpl = o.optJSONObject("item")
                if (key.isNotBlank() && tmpl != null) {
                    val item = sduiResolveObject(tmpl, rt.state)
                    val max = o.optInt("max_count", 50).coerceAtLeast(1)
                    val saved = CloudSync.upsertArrayKey(rt.context, key, item, max = max)
                    val okMsg = sduiInterpolate(
                        o.optString("success_message").ifBlank { "已保存" }, rt.state
                    ).trim().ifBlank { "已保存" }
                    Toast.makeText(rt.context, if (saved) okMsg else "云端保存失败", Toast.LENGTH_SHORT).show()
                }
            }
            "toast", "message", "" -> {
                if (message.isNotBlank()) Toast.makeText(rt.context, message, Toast.LENGTH_SHORT).show()
            }
            else -> if (message.isNotBlank()) Toast.makeText(rt.context, message, Toast.LENGTH_SHORT).show()
        }
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        if (o.optBoolean("silent", false)) return
        val msg = (e as? I2vApiException)?.message ?: e.message ?: "请求失败"
        Toast.makeText(rt.context, "请求失败：$msg", Toast.LENGTH_LONG).show()
    }
}

private fun adminProviderLabel(pid: String): String {
    val p = pid.trim().lowercase()
    return when (p) {
        "deepseek" -> "DeepSeek"
        "baidu" -> "百度千帆"
        "qwen" -> "千问AI"
        "aliyun" -> "阿里云"
        "ark", "ark_audio", "volcengine" -> "火山方舟"
        "aimasker" -> "AiMasker"
        "happywan" -> "HappyWan"
        "mediakit", "volcengine_mediakit" -> "火山引擎 AI MediaKit"
        "tecmz" -> "TecMZ"
        "minimax" -> "MiniMax"
        "muye" -> "牧野"
        "seedance20", "seedancefast" -> "Seedance"
        "suno", "sunoapi" -> "Suno"
        "custom" -> "自定义"
        else -> pid.ifBlank { "未配置" }
    }
}

private fun parseColor(raw: String): Color? {
    val s = raw.trim()
    if (s.isBlank()) return null
    return try {
        val hex = s.removePrefix("#")
        when (hex.length) {
            6 -> Color(0xFF000000L or hex.toLong(16))
            8 -> Color(hex.toLong(16))
            else -> null
        }
    } catch (_: Exception) {
        null
    }
}
