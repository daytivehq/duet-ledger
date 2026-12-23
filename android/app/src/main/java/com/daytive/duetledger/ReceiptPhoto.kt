package com.daytive.duetledger

import android.content.ContentResolver
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import androidx.exifinterface.media.ExifInterface
import android.net.Uri
import android.os.Build
import java.io.File

/** Match the server's receipt limits without changing the user's original photo. */
internal object ReceiptPhoto {
    private const val MAX_BYTES = 5L * 1024 * 1024
    private const val MAX_PIXELS = 16_000_000L
    private const val MAX_EDGE = 12_000
    private const val TARGET_EDGE = 2560

    fun canUseOriginal(mime: String?, bytes: Long, width: Int, height: Int): Boolean =
        (mime == "image/jpeg" || mime == "image/png") &&
            bytes in 1..MAX_BYTES && width in 1..MAX_EDGE && height in 1..MAX_EDGE &&
            width.toLong() * height <= MAX_PIXELS

    fun sampleSize(width: Int, height: Int): Int {
        require(width > 0 && height > 0)
        var sample = 1
        while (maxOf(width, height).toLong() > TARGET_EDGE.toLong() * sample) sample *= 2
        return sample
    }

    // A null result means the original URI can be used directly.
    fun prepare(resolver: ContentResolver, uri: Uri, directory: File): File? {
        val info = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        val size = resolver.openAssetFileDescriptor(uri, "r")!!.use { descriptor ->
            val length = descriptor.length
            descriptor.createInputStream().use { BitmapFactory.decodeStream(it, null, info) }
            length
        }
        if (canUseOriginal(info.outMimeType, size, info.outWidth, info.outHeight)) return null
        val sample = sampleSize(info.outWidth, info.outHeight)
        val bitmap = if (Build.VERSION.SDK_INT >= 28) {
            // ImageDecoder also applies rotation and mirroring from EXIF.
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(resolver, uri)) { decoder, _, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetSampleSize(sample)
            }
        } else {
            val options = BitmapFactory.Options().apply { inSampleSize = sample }
            resolver.openInputStream(uri)!!.use { checkNotNull(BitmapFactory.decodeStream(it, null, options)) }
        }
        try {
            directory.mkdirs()
            val output = File.createTempFile("receipt-", ".jpg", directory)
            try {
                for (quality in listOf(92, 82, 70)) {
                    output.outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.JPEG, quality, it)) }
                    if (output.length() <= MAX_BYTES) break
                }
                if (Build.VERSION.SDK_INT < 28 && info.outMimeType == "image/jpeg") {
                    val orientation = resolver.openInputStream(uri)!!.use {
                        ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)
                    }
                    if (orientation in 2..8) {
                        ExifInterface(output.path).apply {
                            setAttribute(ExifInterface.TAG_ORIENTATION, orientation.toString())
                            saveAttributes()
                        }
                    }
                }
                check(canUseOriginal("image/jpeg", output.length(), bitmap.width, bitmap.height))
                return output
            } catch (e: Exception) {
                output.delete()
                throw e
            }
        } finally {
            bitmap.recycle()
        }
    }
}
