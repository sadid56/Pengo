package dev.pengo.app.engine

import java.security.MessageDigest
import org.junit.Assert.*
import org.junit.Test

class PasswordRecordTest {
    @Test fun currentFormatUsesFreshSaltAndVerifiesUnicode() {
        val value = "sample-密码"
        val first = PasswordRecord.create(value)
        assertTrue(first.startsWith("pbkdf2-sha256:600000:"))
        assertNotEquals(first, PasswordRecord.create(value))
        assertTrue(PasswordRecord.matches(first, value))
        assertFalse(PasswordRecord.matches(first, "incorrect"))
    }

    @Test fun legacyCredentialsRemainVerifiable() {
        val salt = "ab".repeat(16)
        val hash = MessageDigest.getInstance("SHA-256").digest("$salt:example".toByteArray())
            .joinToString("") { "%02x".format(it) }
        val legacy = PasswordRecord.legacy(salt, hash)
        assertTrue(PasswordRecord.matches(legacy, "example"))
        assertFalse(PasswordRecord.matches(legacy, "wrong"))
    }

    @Test fun malformedCredentialsNeverAuthorize() {
        assertEquals(PasswordRecord.NONE, PasswordRecord.create(null))
        for (record in listOf(PasswordRecord.legacy("ab".repeat(16), null),
            PasswordRecord.legacy(null, "00".repeat(32)), "pbkdf2-sha256:600000:bad:?", "", "legacy::")) {
            assertNotEquals(PasswordRecord.NONE, record)
            assertFalse(PasswordRecord.matches(record, "example"))
        }
    }
}
