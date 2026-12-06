package com.maoneart.music

import android.graphics.*
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.view.Surface
import java.io.File
import kotlin.math.ceil

object LyricVideoExporter {
    fun export(
        lines: List<String>,
        title: String,
        artist: String,
        ratio: String,
        bgStyle: String,
        fontFamily: String,
        fontWeight: Int,
        artworkPath: String?,
        outPath: String
    ): Boolean {
        val (width, height) = when (ratio) {
            "4:5" -> 720 to 900
            "9:16" -> 720 to 1280
            "16:9" -> 1280 to 720
            else -> 720 to 720 // 1:1
        }

        val fps = 24
        val words = lines.joinToString(" \n ").split(Regex("\\s+")).filter { it.isNotEmpty() }
        val totalWords = words.size.coerceAtLeast(1)
        val durationSec = (totalWords * 0.28 + 1.8).coerceIn(3.5, 12.0)
        val totalFrames = ceil(durationSec * fps).toInt()

        val artBitmap: Bitmap? = if (!artworkPath.isNullOrEmpty() && File(artworkPath).exists()) {
            BitmapFactory.decodeFile(artworkPath)
        } else null

        val blurredBg: Bitmap? = artBitmap?.let { createSoftBlurBg(it, width, height) }

        val outFile = File(outPath)
        if (outFile.exists()) outFile.delete()

        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, 2_800_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }

        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        val inputSurface: Surface = codec.createInputSurface()
        codec.start()

        val muxer = MediaMuxer(outPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        var trackIndex = -1
        var muxerStarted = false
        val bufferInfo = MediaCodec.BufferInfo()

        fun drainEncoder(endOfStream: Boolean) {
            if (endOfStream) codec.signalEndOfInputStream()
            while (true) {
                val outIdx = codec.dequeueOutputBuffer(bufferInfo, 10_000)
                if (outIdx == MediaCodec.INFO_TRY_AGAIN_LATER) {
                    if (!endOfStream) break
                } else if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    if (muxerStarted) throw RuntimeException("Format changed twice")
                    trackIndex = muxer.addTrack(codec.outputFormat)
                    muxer.start()
                    muxerStarted = true
                } else if (outIdx >= 0) {
                    val encodedData = codec.getOutputBuffer(outIdx) ?: continue
                    if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
                        bufferInfo.size = 0
                    }
                    if (bufferInfo.size != 0 && muxerStarted) {
                        encodedData.position(bufferInfo.offset)
                        encodedData.limit(bufferInfo.offset + bufferInfo.size)
                        muxer.writeSampleData(trackIndex, encodedData, bufferInfo)
                    }
                    codec.releaseOutputBuffer(outIdx, false)
                    if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) break
                }
            }
        }

        val baseTypeface = when (fontFamily) {
            "Serif" -> Typeface.SERIF
            "Mono" -> Typeface.MONOSPACE
            else -> Typeface.SANS_SERIF
        }
        val typeface = if (android.os.Build.VERSION.SDK_INT >= 28) {
            Typeface.create(baseTypeface, fontWeight, false)
        } else {
            Typeface.create(baseTypeface, if (fontWeight >= 600) Typeface.BOLD else Typeface.NORMAL)
        }

        val lyricPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            this.typeface = typeface
            textSize = (width * 0.056f).coerceIn(28f, 44f)
            color = Color.WHITE
        }
        val dimPaint = TextPaint(lyricPaint).apply {
            color = Color.argb(85, 255, 255, 255)
        }
        val metaPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            this.typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            textSize = (width * 0.030f).coerceIn(18f, 26f)
            color = Color.WHITE
        }
        val subMetaPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = (width * 0.025f).coerceIn(15f, 22f)
            color = Color.argb(190, 255, 255, 255)
        }

        val pad = width * 0.09f
        val contentWidth = (width - pad * 2).toInt()

        try {
            for (frame in 0 until totalFrames) {
                drainEncoder(false)
                val canvas = inputSurface.lockCanvas(null)
                try {
                    drawBackground(canvas, width, height, bgStyle, blurredBg)

                    // Optional glass card for Kaca style
                    if (bgStyle == "Kaca") {
                        val cardPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                            color = Color.argb(52, 255, 255, 255)
                        }
                        val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                            style = Paint.Style.STROKE
                            strokeWidth = 2f
                            color = Color.argb(90, 255, 255, 255)
                        }
                        val rect = RectF(pad * 0.55f, height * 0.10f, width - pad * 0.55f, height * 0.90f)
                        canvas.drawRoundRect(rect, 36f, 36f, cardPaint)
                        canvas.drawRoundRect(rect, 36f, 36f, borderPaint)
                    }

                    // Header: artwork thumbnail + title + artist
                    val headerY = height * 0.15f
                    val thumbSize = (width * 0.11f).coerceIn(58f, 84f)
                    if (artBitmap != null) {
                        val dst = RectF(pad, headerY, pad + thumbSize, headerY + thumbSize)
                        val save = canvas.save()
                        val clip = Path().apply { addRoundRect(dst, 16f, 16f, Path.Direction.CW) }
                        canvas.clipPath(clip)
                        canvas.drawBitmap(artBitmap, null, dst, null)
                        canvas.restoreToCount(save)
                    }
                    val textLeft = pad + (if (artBitmap != null) thumbSize + 18f else 0f)
                    canvas.drawText(title.take(28), textLeft, headerY + thumbSize * 0.44f, metaPaint)
                    canvas.drawText(artist.take(32), textLeft, headerY + thumbSize * 0.82f, subMetaPaint)

                    // Word-by-word animated reveal
                    val revealEndTime = (totalFrames * 0.80f).coerceAtLeast(1f)
                    val progress = (frame / revealEndTime).coerceIn(0f, 1f)
                    val visibleCount = ((progress * totalWords).toInt() + 1).coerceIn(1, totalWords)
                    val visibleText = buildRevealedText(lines, visibleCount)

                    val lyricTop = headerY + thumbSize + height * 0.07f
                    canvas.save()
                    canvas.translate(pad, lyricTop)
                    val layout = StaticLayout.Builder.obtain(
                        visibleText, 0, visibleText.length, lyricPaint, contentWidth
                    ).setAlignment(Layout.Alignment.ALIGN_NORMAL)
                        .setLineSpacing(10f, 1.15f)
                        .build()
                    layout.draw(canvas)
                    canvas.restore()

                    // Footer watermark
                    canvas.drawText("MaoneArt Music", pad, height * 0.86f, subMetaPaint)
                } finally {
                    inputSurface.unlockCanvasAndPost(canvas)
                }
            }
            drainEncoder(true)
        } finally {
            try { codec.stop() } catch (_: Exception) {}
            try { codec.release() } catch (_: Exception) {}
            try { if (muxerStarted) muxer.stop() } catch (_: Exception) {}
            try { muxer.release() } catch (_: Exception) {}
            inputSurface.release()
            blurredBg?.recycle()
        }
        return outFile.exists() && outFile.length() > 0
    }

    private fun buildRevealedText(lines: List<String>, visibleWords: Int): String {
        var remaining = visibleWords
        val sb = StringBuilder()
        for ((i, line) in lines.withIndex()) {
            val wList = line.split(Regex("\\s+")).filter { it.isNotEmpty() }
            if (remaining <= 0) break
            val take = remaining.coerceAtMost(wList.size)
            if (i > 0 && take > 0) sb.append('\n')
            sb.append(wList.take(take).joinToString(" "))
            remaining -= take
        }
        return sb.toString()
    }

    private fun drawBackground(canvas: Canvas, w: Int, h: Int, style: String, blurred: Bitmap?) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        when (style) {
            "Polos" -> {
                canvas.drawColor(Color.parseColor("#11131A"))
            }
            "Gradasi" -> {
                paint.shader = LinearGradient(
                    0f, 0f, w.toFloat(), h.toFloat(),
                    intArrayOf(
                        Color.parseColor("#4C1D95"),
                        Color.parseColor("#9D174D"),
                        Color.parseColor("#0F172A")
                    ),
                    null,
                    Shader.TileMode.CLAMP
                )
                canvas.drawRect(0f, 0f, w.toFloat(), h.toFloat(), paint)
            }
            else -> {
                // Kaca or Buram
                if (blurred != null) {
                    canvas.drawBitmap(blurred, null, Rect(0, 0, w, h), null)
                    canvas.drawColor(Color.argb(120, 10, 12, 20))
                } else {
                    paint.shader = LinearGradient(
                        0f, 0f, w.toFloat(), h.toFloat(),
                        intArrayOf(Color.parseColor("#2E1065"), Color.parseColor("#090D16")),
                        null,
                        Shader.TileMode.CLAMP
                    )
                    canvas.drawRect(0f, 0f, w.toFloat(), h.toFloat(), paint)
                }
            }
        }
    }

    private fun createSoftBlurBg(src: Bitmap, w: Int, h: Int): Bitmap {
        val tiny = Bitmap.createScaledBitmap(src, 24, 24, true)
        val scaled = Bitmap.createScaledBitmap(tiny, w, h, true)
        tiny.recycle()
        return scaled
    }
}
