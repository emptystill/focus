package com.focusapp.focus_app

import android.content.Context
import android.net.Uri
import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/**
 * Copia de seguridad de Focus en un archivo .focus.
 *
 * El contenido va cifrado (AES-GCM) para que no se pueda leer ni editar a mano:
 * incluye las palabras clave ocultas del escudo, que nunca deben verse.
 * No es una caja fuerte contra alguien decidido (la clave va dentro de la app),
 * pero sí impide abrirlo como texto o modificarlo sin que Focus lo detecte.
 */
object Backup {
    private val MAGIC = "FOCUSBK1".toByteArray(Charsets.US_ASCII)
    private const val IV_LEN = 12

    private fun key(): SecretKeySpec {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest("focus-app/backup/v1/7f3c9a1e-mantente-firme".toByteArray(Charsets.UTF_8))
        return SecretKeySpec(digest, "AES")
    }

    fun encrypt(plain: String): ByteArray {
        val iv = ByteArray(IV_LEN).also { SecureRandom().nextBytes(it) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key(), GCMParameterSpec(128, iv))
        return MAGIC + iv + cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
    }

    /** Devuelve null si el archivo no es una copia de Focus o fue modificado. */
    fun decrypt(data: ByteArray): String? {
        if (data.size <= MAGIC.size + IV_LEN || !data.copyOfRange(0, MAGIC.size).contentEquals(MAGIC)) return null
        return try {
            val iv = data.copyOfRange(MAGIC.size, MAGIC.size + IV_LEN)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, iv))
            String(cipher.doFinal(data.copyOfRange(MAGIC.size + IV_LEN, data.size)), Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    fun write(context: Context, uri: Uri, plain: String): Boolean = try {
        context.contentResolver.openOutputStream(uri, "wt")?.use { it.write(encrypt(plain)) } != null
    } catch (_: Exception) {
        false
    }

    fun read(context: Context, uri: Uri): String? = try {
        context.contentResolver.openInputStream(uri)?.use { it.readBytes() }?.let { decrypt(it) }
    } catch (_: Exception) {
        null
    }
}
