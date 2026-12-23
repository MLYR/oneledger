package com.oneledger.android.core.network

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ServerUrlNormalizerTest {

    @Test
    fun normalizesDomainsLocalHostsAndApiSuffixes() {
        assertEquals("https://ledger.example.com/", ServerUrlNormalizer.normalize("ledger.example.com"))
        assertEquals("https://ledger.example.com/", ServerUrlNormalizer.normalize("https://ledger.example.com/api/v1/"))
        assertEquals("https://ledger.example.com/app/", ServerUrlNormalizer.normalize("https://ledger.example.com/app/api/v1"))
        assertEquals("http://10.0.2.2:8000/", ServerUrlNormalizer.normalize("10.0.2.2:8000"))
        assertEquals("http://192.168.1.20:8000/", ServerUrlNormalizer.normalize("192.168.1.20:8000/api/v1"))
        assertEquals("http://100.88.12.5:8000/", ServerUrlNormalizer.normalize("100.88.12.5:8000"))
    }

    @Test
    fun rejectsBlankAndUnsupportedSchemes() {
        assertNull(ServerUrlNormalizer.normalize("   "))
        assertNull(ServerUrlNormalizer.normalize("ftp://example.com"))
        assertNull(ServerUrlNormalizer.normalize("http://"))
    }
}
