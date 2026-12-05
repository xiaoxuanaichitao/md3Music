package com.md3music.md3music

import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream

/**
 * 媒体文件保存插件：MethodChannel "com.md3music.md3music/image_saver"
 *
 * 支持保存图片至系统相册、保存动态封面 MP4 至系统视频相册、
 * 保存歌曲音频至系统音乐库（Music/天乐）以及保存同名 LRC 歌词文件。
 */
class ImageSaverPlugin(private val context: Context) {

    companion object {
        private const val CHANNEL_NAME = "com.md3music.md3music/image_saver"
        private const val ALBUM_NAME = "MD3Music"
        private const val MUSIC_DIR_NAME = "天乐"
        private const val FALLBACK_NAME = "image.jpg"
        private const val MAX_NAME_LENGTH = 60
        private const val MAX_MEDIA_NAME_LENGTH = 90

        /** 净化图片文件名：只保留字母数字与 . - _，裁掉首尾杂字符，过长截断且保留扩展名。 */
        internal fun sanitizeFileName(raw: String): String {
            val cleaned = raw
                .map { if (it.isLetterOrDigit() || it == '.' || it == '-' || it == '_') it else '_' }
                .joinToString("")
                .trim('_', '.', ' ')
            if (cleaned.isEmpty()) return FALLBACK_NAME
            if (cleaned.length <= MAX_NAME_LENGTH) return cleaned
            val dot = cleaned.lastIndexOf('.')
            if (dot <= 0) return cleaned.substring(0, MAX_NAME_LENGTH)
            val ext = cleaned.substring(dot)
            val stem = cleaned.substring(0, dot)
            return stem.take((MAX_NAME_LENGTH - ext.length).coerceAtLeast(1)) + ext
        }

        /** 净化音频/歌词文件名：保留空格以便 "歌手 - 歌名.flac" 更易读。 */
        internal fun sanitizeMediaFileName(raw: String, fallback: String): String {
            val cleaned = raw
                .map {
                    if (it.isLetterOrDigit() || it == '.' || it == '-' || it == '_' || it == ' ') {
                        it
                    } else {
                        '_'
                    }
                }
                .joinToString("")
                .trim('_', '.', ' ')
            if (cleaned.isEmpty()) return fallback
            if (cleaned.length <= MAX_MEDIA_NAME_LENGTH) return cleaned
            val dot = cleaned.lastIndexOf('.')
            if (dot <= 0) return cleaned.substring(0, MAX_MEDIA_NAME_LENGTH)
            val ext = cleaned.substring(dot)
            val stem = cleaned.substring(0, dot)
            return stem.take((MAX_MEDIA_NAME_LENGTH - ext.length).coerceAtLeast(1)) + ext
        }

        /** 同名时追加 -2 / -3 … 直到 [exists] 返回 false。 */
        internal fun dedupeFileName(base: String, exists: (String) -> Boolean): String {
            if (!exists(base)) return base
            val dot = base.lastIndexOf('.')
            val stem = if (dot > 0) base.substring(0, dot) else base
            val ext = if (dot > 0) base.substring(dot) else ""
            var i = 2
            while (exists("$stem-$i$ext")) i++
            return "$stem-$i$ext"
        }

        private fun mimeOf(fileName: String): String =
            when (fileName.substringAfterLast('.', "").lowercase()) {
                "png" -> "image/png"
                "gif" -> "image/gif"
                "webp" -> "image/webp"
                "bmp" -> "image/bmp"
                else -> "image/jpeg"
            }

        private fun audioMimeOf(fileName: String): String =
            when (fileName.substringAfterLast('.', "").lowercase()) {
                "flac" -> "audio/flac"
                "m4a", "aac" -> "audio/mp4"
                "wav" -> "audio/wav"
                "ogg" -> "audio/ogg"
                else -> "audio/mpeg"
            }
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL_NAME)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveImage" -> handleSaveImage(call, result)
                    "saveVideo" -> handleSaveVideo(call, result)
                    "saveAudio" -> handleSaveAudio(call, result)
                    "saveLyric" -> handleSaveLyric(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun handleSaveImage(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        if (path.isNullOrEmpty()) {
            result.error("INVALID_ARGUMENT", "path is required", null)
            return
        }
        val src = File(path)
        if (!src.isFile) {
            result.error("FILE_NOT_FOUND", "源文件不存在: $path", null)
            return
        }
        val fileName = sanitizeFileName(call.argument<String>("fileName") ?: src.name)
        Thread {
            try {
                val saved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    saveViaMediaStore(src, fileName)
                } else {
                    saveViaPublicDir(src, fileName)
                }
                android.util.Log.i("ImageSaver", "saved=$saved fileName=$fileName")
                mainHandler.post { result.success(saved) }
            } catch (e: SecurityException) {
                android.util.Log.e("ImageSaver", "PERMISSION_DENIED", e)
                mainHandler.post {
                    result.error("PERMISSION_DENIED", "缺少存储写入权限", null)
                }
            } catch (e: Exception) {
                android.util.Log.e("ImageSaver", "SAVE_FAILED", e)
                mainHandler.post {
                    result.error(
                        "SAVE_FAILED",
                        "${e.javaClass.simpleName}: ${e.message}",
                        null,
                    )
                }
            }
        }.start()
    }

    /** API 29+：MediaStore 分区存储，免权限。 */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun saveViaMediaStore(src: File, fileName: String): String {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Images.Media.MIME_TYPE, mimeOf(fileName))
            put(
                MediaStore.Images.Media.RELATIVE_PATH,
                Environment.DIRECTORY_PICTURES + "/" + ALBUM_NAME,
            )
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("MediaStore insert 返回 null")
        try {
            val out = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("openOutputStream 返回 null")
            out.use { output -> FileInputStream(src).use { it.copyTo(output) } }
        } catch (e: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            throw e
        }
        values.clear()
        values.put(MediaStore.Images.Media.IS_PENDING, 0)
        resolver.update(uri, values, null, null)
        return uri.toString()
    }

    /** API < 29：公共 Pictures 目录。 */
    private fun saveViaPublicDir(src: File, fileName: String): String {
        val granted = ContextCompat.checkSelfPermission(
            context,
            android.Manifest.permission.WRITE_EXTERNAL_STORAGE,
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) throw SecurityException("WRITE_EXTERNAL_STORAGE 未授予")

        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
            ALBUM_NAME,
        )
        if (!dir.isDirectory && !dir.mkdirs()) {
            throw IllegalStateException("创建目录失败: $dir")
        }
        val target = File(dir, dedupeFileName(fileName) { File(dir, it).exists() })
        FileInputStream(src).use { input -> target.outputStream().use { input.copyTo(it) } }
        MediaScannerConnection.scanFile(context, arrayOf(target.absolutePath), null, null)
        return target.absolutePath
    }

    private fun handleSaveAudio(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        if (path.isNullOrEmpty()) {
            result.error("INVALID_ARGUMENT", "path is required", null)
            return
        }
        val src = File(path)
        if (!src.isFile) {
            result.error("FILE_NOT_FOUND", "源文件不存在: $path", null)
            return
        }
        val rawFileName = call.argument<String>("fileName") ?: src.name
        val fileName = sanitizeMediaFileName(rawFileName, "audio.mp3")
        val title = call.argument<String>("title") ?: src.nameWithoutExtension
        val artist = call.argument<String>("artist") ?: MUSIC_DIR_NAME
        val album = call.argument<String>("album") ?: ""

        Thread {
            try {
                val saved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    saveAudioViaMediaStore(src, fileName, title, artist, album)
                } else {
                    saveAudioViaPublicDir(src, fileName)
                }
                android.util.Log.i("ImageSaver", "savedAudio=$saved fileName=$fileName")
                mainHandler.post { result.success(saved) }
            } catch (e: SecurityException) {
                android.util.Log.e("ImageSaver", "PERMISSION_DENIED", e)
                mainHandler.post {
                    result.error("PERMISSION_DENIED", "缺少存储写入权限", null)
                }
            } catch (e: Exception) {
                android.util.Log.e("ImageSaver", "SAVE_AUDIO_FAILED", e)
                mainHandler.post {
                    result.error(
                        "SAVE_AUDIO_FAILED",
                        "${e.javaClass.simpleName}: ${e.message}",
                        null,
                    )
                }
            }
        }.start()
    }

    /** API 29+：MediaStore 音频分区存储。写入 Music/天乐 目录并自动通知系统媒体库索引。 */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun saveAudioViaMediaStore(
        src: File,
        fileName: String,
        title: String,
        artist: String,
        album: String,
    ): String {
        val resolver = context.contentResolver
        val mime = audioMimeOf(fileName)
        val values = ContentValues().apply {
            put(MediaStore.Audio.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Audio.Media.TITLE, title)
            put(MediaStore.Audio.Media.ARTIST, artist)
            if (album.isNotEmpty()) {
                put(MediaStore.Audio.Media.ALBUM, album)
            }
            put(MediaStore.Audio.Media.IS_MUSIC, 1)
            put(MediaStore.Audio.Media.MIME_TYPE, mime)
            put(
                MediaStore.Audio.Media.RELATIVE_PATH,
                Environment.DIRECTORY_MUSIC + "/" + MUSIC_DIR_NAME,
            )
            put(MediaStore.Audio.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("MediaStore Audio insert 返回 null")
        try {
            val out = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("openOutputStream 返回 null")
            out.use { output -> FileInputStream(src).use { it.copyTo(output) } }
        } catch (e: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            throw e
        }
        values.clear()
        values.put(MediaStore.Audio.Media.IS_PENDING, 0)
        resolver.update(uri, values, null, null)
        // 同步触发一次路径扫描兜底，确保第三方/应用内本地扫描器立即可见
        runCatching {
            val publicFile = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
                "$MUSIC_DIR_NAME/$fileName",
            )
            if (publicFile.exists()) {
                MediaScannerConnection.scanFile(
                    context,
                    arrayOf(publicFile.absolutePath),
                    arrayOf(mime),
                    null,
                )
            }
        }
        return uri.toString()
    }

    /** API < 29：公共 Music 目录并触发 MediaScanner。 */
    private fun saveAudioViaPublicDir(src: File, fileName: String): String {
        val granted = ContextCompat.checkSelfPermission(
            context,
            android.Manifest.permission.WRITE_EXTERNAL_STORAGE,
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) throw SecurityException("WRITE_EXTERNAL_STORAGE 未授予")

        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
            MUSIC_DIR_NAME,
        )
        if (!dir.isDirectory && !dir.mkdirs()) {
            throw IllegalStateException("创建目录失败: $dir")
        }
        val target = File(dir, dedupeFileName(fileName) { File(dir, it).exists() })
        FileInputStream(src).use { input -> target.outputStream().use { input.copyTo(it) } }
        MediaScannerConnection.scanFile(
            context,
            arrayOf(target.absolutePath),
            arrayOf(audioMimeOf(fileName)),
            null,
        )
        return target.absolutePath
    }

    /** 保存同名 .lrc 歌词文件至 Music/天乐 目录（API 29+ 若被限制则降级至 Download/天乐）。 */
    private fun handleSaveLyric(call: MethodCall, result: MethodChannel.Result) {
        val content = call.argument<String>("content")
        val rawFileName = call.argument<String>("fileName")
        if (content.isNullOrEmpty() || rawFileName.isNullOrEmpty()) {
            result.error("INVALID_ARGUMENT", "content and fileName are required", null)
            return
        }
        val sanitized = sanitizeMediaFileName(rawFileName, "lyric.lrc")
        val fileName = if (sanitized.endsWith(".lrc", ignoreCase = true)) {
            sanitized
        } else {
            "$sanitized.lrc"
        }
        Thread {
            try {
                val saved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    saveLyricViaMediaStore(content, fileName)
                } else {
                    saveLyricViaPublicDir(content, fileName)
                }
                android.util.Log.i("ImageSaver", "savedLyric=$saved fileName=$fileName")
                mainHandler.post { result.success(saved) }
            } catch (e: Exception) {
                android.util.Log.w("ImageSaver", "SAVE_LYRIC_FAILED: ${e.message}")
                mainHandler.post {
                    result.error(
                        "SAVE_LYRIC_FAILED",
                        "${e.javaClass.simpleName}: ${e.message}",
                        null,
                    )
                }
            }
        }.start()
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun saveLyricViaMediaStore(content: String, fileName: String): String {
        val resolver = context.contentResolver
        val bytes = content.toByteArray(Charsets.UTF_8)

        fun tryInsert(collection: android.net.Uri, relativePath: String): String? {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                put(MediaStore.MediaColumns.MIME_TYPE, "text/plain")
                put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = resolver.insert(collection, values) ?: return null
            return try {
                val out = resolver.openOutputStream(uri)
                    ?: throw IllegalStateException("openOutputStream 返回 null")
                out.use { it.write(bytes) }
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                uri.toString()
            } catch (e: Exception) {
                runCatching { resolver.delete(uri, null, null) }
                null
            }
        }

        // 优先写到与音频相同的 Music/天乐 目录，便于本地播放器自动匹配同名 .lrc
        return tryInsert(
            MediaStore.Files.getContentUri("external"),
            Environment.DIRECTORY_MUSIC + "/" + MUSIC_DIR_NAME,
        ) ?: tryInsert(
            MediaStore.Downloads.EXTERNAL_CONTENT_URI,
            Environment.DIRECTORY_DOWNLOADS + "/" + MUSIC_DIR_NAME,
        ) ?: throw IllegalStateException("无法写入歌词文件")
    }

    private fun saveLyricViaPublicDir(content: String, fileName: String): String {
        val granted = ContextCompat.checkSelfPermission(
            context,
            android.Manifest.permission.WRITE_EXTERNAL_STORAGE,
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) throw SecurityException("WRITE_EXTERNAL_STORAGE 未授予")

        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
            MUSIC_DIR_NAME,
        )
        if (!dir.isDirectory && !dir.mkdirs()) {
            throw IllegalStateException("创建目录失败: $dir")
        }
        val target = File(dir, fileName)
        target.writeText(content, Charsets.UTF_8)
        return target.absolutePath
    }

    private fun handleSaveVideo(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        if (path.isNullOrEmpty()) {
            result.error("INVALID_ARGUMENT", "path is required", null)
            return
        }
        val src = File(path)
        if (!src.isFile) {
            result.error("FILE_NOT_FOUND", "源文件不存在: $path", null)
            return
        }
        val rawName = call.argument<String>("fileName") ?: src.name
        val sanitized = sanitizeFileName(rawName)
        val fileName = if (sanitized.endsWith(".mp4", ignoreCase = true)) {
            sanitized
        } else {
            "$sanitized.mp4"
        }
        Thread {
            try {
                val saved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    saveVideoViaMediaStore(src, fileName)
                } else {
                    saveVideoViaPublicDir(src, fileName)
                }
                android.util.Log.i("ImageSaver", "savedVideo=$saved fileName=$fileName")
                mainHandler.post { result.success(saved) }
            } catch (e: SecurityException) {
                android.util.Log.e("ImageSaver", "PERMISSION_DENIED", e)
                mainHandler.post {
                    result.error("PERMISSION_DENIED", "缺少存储写入权限", null)
                }
            } catch (e: Exception) {
                android.util.Log.e("ImageSaver", "SAVE_VIDEO_FAILED", e)
                mainHandler.post {
                    result.error(
                        "SAVE_VIDEO_FAILED",
                        "${e.javaClass.simpleName}: ${e.message}",
                        null,
                    )
                }
            }
        }.start()
    }

    /** API 29+：MediaStore 视频分区存储，写入 Movies/MD3Music 目录。 */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun saveVideoViaMediaStore(src: File, fileName: String): String {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            put(
                MediaStore.Video.Media.RELATIVE_PATH,
                Environment.DIRECTORY_MOVIES + "/" + ALBUM_NAME,
            )
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("MediaStore Video insert 返回 null")
        try {
            val out = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("openOutputStream 返回 null")
            out.use { output -> FileInputStream(src).use { it.copyTo(output) } }
        } catch (e: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            throw e
        }
        values.clear()
        values.put(MediaStore.Video.Media.IS_PENDING, 0)
        resolver.update(uri, values, null, null)
        return uri.toString()
    }

    /** API < 29：公共 Movies 目录。 */
    private fun saveVideoViaPublicDir(src: File, fileName: String): String {
        val granted = ContextCompat.checkSelfPermission(
            context,
            android.Manifest.permission.WRITE_EXTERNAL_STORAGE,
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) throw SecurityException("WRITE_EXTERNAL_STORAGE 未授予")

        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES),
            ALBUM_NAME,
        )
        if (!dir.isDirectory && !dir.mkdirs()) {
            throw IllegalStateException("创建目录失败: $dir")
        }
        val target = File(dir, dedupeFileName(fileName) { File(dir, it).exists() })
        FileInputStream(src).use { input -> target.outputStream().use { input.copyTo(it) } }
        MediaScannerConnection.scanFile(context, arrayOf(target.absolutePath), arrayOf("video/mp4"), null)
        return target.absolutePath
    }
}
