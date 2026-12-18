package com.daytive.duetledger

import org.junit.Assert.*
import org.junit.Test

class ServerAddressTest {
    @Test fun canonicalizesOriginsAndPreservesCustomPorts() {
        assertEquals("https://ledger.example.com", ServerAddress.parse(" Ledger.Example.com:443/ ")?.origin)
        assertEquals("https://ledger.example.com:8443", ServerAddress.parse("https://ledger.example.com:8443")?.origin)
        assertEquals("https://[::1]:8443", ServerAddress.parse("https://[::1]:8443")?.origin)
    }

    @Test fun rejectsAddressesThatWouldChangeTheServerOrExposeCredentials() {
        for (input in listOf("https://ledger.example.com/app", "https://ledger.example.com?x=1",
            "https://ledger.example.com#invite=code", "https://name@ledger.example.com",
            "https://ledger.example.com:70000", "file:///data/ledger", "http://ledger.example.com")) {
            assertNull(input, ServerAddress.parse(input))
        }
        assertNull(ServerAddress.parse("http://10.0.2.2"))
        assertNotNull(ServerAddress.parse("http://10.0.2.2:18088", allowDebugHttp = true))
        assertNull(ServerAddress.parse("http://example.com", allowDebugHttp = true))
    }

    @Test fun allowsOnlyTheChosenOrigin() {
        val server = ServerAddress.parse("ledger.example.com")!!
        assertTrue(server.permits("https://ledger.example.com:443/ledger#invite=code"))
        assertFalse(server.permits("https://ledger.example.com.evil.example/ledger"))
        assertFalse(server.permits("https://ledger.example.com:444/ledger"))
        assertFalse(server.permits("https://someone@ledger.example.com/ledger"))
        assertFalse(server.permits("http://ledger.example.com/ledger"))
    }
}
