package com.daytive.duetledger

import org.junit.Assert.*
import org.junit.Test

class ReceiptPhotoTest {
    @Test fun normalJpegAndPngKeepOriginalBytesForDuplicateChecks() {
        assertTrue(ReceiptPhoto.canUseOriginal("image/jpeg", 5_242_880, 4000, 4000))
        assertTrue(ReceiptPhoto.canUseOriginal("image/png", 1024, 1200, 6000))
    }

    @Test fun prepareLargeOrUnsupportedPhotosForUpload() {
        assertFalse(ReceiptPhoto.canUseOriginal("image/jpeg", 5_242_881, 4000, 4000))
        assertFalse(ReceiptPhoto.canUseOriginal("image/jpeg", 1024, 4000, 4001))
        assertFalse(ReceiptPhoto.canUseOriginal("image/png", 1024, 12001, 100))
        assertFalse(ReceiptPhoto.canUseOriginal("image/heic", 1024, 3000, 4000))
        assertFalse(ReceiptPhoto.canUseOriginal("image/jpeg", -1, 100, 100))
        assertFalse(ReceiptPhoto.canUseOriginal("image/png", 1, -1, -1))
    }

    @Test fun samplingBoundsBitmapMemoryInEitherOrientation() {
        assertEquals(1, ReceiptPhoto.sampleSize(1280, 2560))
        assertEquals(2, ReceiptPhoto.sampleSize(4032, 3024))
        assertEquals(4, ReceiptPhoto.sampleSize(6000, 8000))
        assertEquals(8, ReceiptPhoto.sampleSize(12000, 3000))
    }
}
