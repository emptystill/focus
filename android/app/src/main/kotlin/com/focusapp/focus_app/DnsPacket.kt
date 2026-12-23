package com.focusapp.focus_app

/**
 * Utilidades mínimas para leer consultas DNS (IPv4 + UDP) que llegan por la
 * interfaz VPN y construir las respuestas que se escriben de vuelta.
 */
object DnsPacket {

    class Query(
        val srcIp: ByteArray,
        val dstIp: ByteArray,
        val srcPort: Int,
        val dstPort: Int,
        val payload: ByteArray,
        val domain: String?,
    )

    /** Devuelve la consulta si el paquete es IPv4/UDP hacia el puerto 53; si no, null. */
    fun parse(packet: ByteArray, length: Int): Query? {
        if (length < 28) return null
        val version = (packet[0].toInt() shr 4) and 0x0F
        if (version != 4) return null
        val ihl = (packet[0].toInt() and 0x0F) * 4
        if (ihl < 20 || length < ihl + 8) return null
        if ((packet[9].toInt() and 0xFF) != 17) return null // 17 = UDP

        val totalLength = minOf(u16(packet, 2), length)
        val dstPort = u16(packet, ihl + 2)
        if (dstPort != 53) return null

        val start = ihl + 8
        if (totalLength <= start + 12) return null
        val payload = packet.copyOfRange(start, totalLength)

        return Query(
            srcIp = packet.copyOfRange(12, 16),
            dstIp = packet.copyOfRange(16, 20),
            srcPort = u16(packet, ihl),
            dstPort = dstPort,
            payload = payload,
            domain = readQuestionName(payload),
        )
    }

    /** Lee el nombre de la primera pregunta DNS (ej. "www.example.com"). */
    private fun readQuestionName(dns: ByteArray): String? {
        if (dns.size < 13 || u16(dns, 4) < 1) return null
        val sb = StringBuilder()
        var i = 12
        while (i < dns.size) {
            val len = dns[i].toInt() and 0xFF
            if (len == 0) return sb.toString()
            if ((len and 0xC0) != 0) return null // compresión: no esperada en preguntas
            i++
            if (i + len > dns.size) return null
            if (sb.isNotEmpty()) sb.append('.')
            for (j in 0 until len) sb.append((dns[i + j].toInt() and 0xFF).toChar())
            i += len
        }
        return null
    }

    /** Respuesta NXDOMAIN ("el dominio no existe") para una consulta bloqueada. */
    fun buildNxDomain(query: ByteArray): ByteArray? {
        var i = 12
        while (i < query.size) {
            val len = query[i].toInt() and 0xFF
            if (len == 0) {
                i++
                break
            }
            i += len + 1
        }
        val questionEnd = i + 4 // QTYPE + QCLASS
        if (questionEnd > query.size) return null

        val r = query.copyOf(questionEnd)
        // QR=1, conserva OPCODE y RD; RA=1, RCODE=3 (NXDOMAIN)
        r[2] = ((query[2].toInt() and 0x79) or 0x80).toByte()
        r[3] = 0x83.toByte()
        r[4] = 0; r[5] = 1           // QDCOUNT = 1
        for (k in 6 until 12) r[k] = 0 // ANCOUNT, NSCOUNT, ARCOUNT = 0
        return r
    }

    private val FILTER_MARK = "cleanbrowsing".toByteArray(Charsets.US_ASCII)

    /**
     * true si la respuesta del DNS familiar es un bloqueo (NXDOMAIN con la
     * marca "cleanbrowsing.rpz" en la sección de autoridad), no un dominio inexistente.
     */
    fun isFilterBlock(response: ByteArray): Boolean {
        if (response.size < 12 || (response[3].toInt() and 0x0F) != 3) return false
        outer@ for (i in 12..response.size - FILTER_MARK.size) {
            for (j in FILTER_MARK.indices) {
                if (response[i + j] != FILTER_MARK[j]) continue@outer
            }
            return true
        }
        return false
    }

    /** Envuelve una respuesta DNS en un paquete IPv4/UDP dirigido a quien preguntó. */
    fun buildResponse(q: Query, dns: ByteArray): ByteArray {
        val udpLength = 8 + dns.size
        val total = 20 + udpLength
        val p = ByteArray(total)

        // Cabecera IPv4
        p[0] = 0x45
        p[2] = (total shr 8).toByte(); p[3] = total.toByte()
        p[6] = 0x40 // Don't Fragment
        p[8] = 64   // TTL
        p[9] = 17   // UDP
        System.arraycopy(q.dstIp, 0, p, 12, 4)
        System.arraycopy(q.srcIp, 0, p, 16, 4)
        val ipSum = checksum(p, 0, 20, 0)
        p[10] = (ipSum shr 8).toByte(); p[11] = ipSum.toByte()

        // Cabecera UDP
        p[20] = (q.dstPort shr 8).toByte(); p[21] = q.dstPort.toByte()
        p[22] = (q.srcPort shr 8).toByte(); p[23] = q.srcPort.toByte()
        p[24] = (udpLength shr 8).toByte(); p[25] = udpLength.toByte()
        System.arraycopy(dns, 0, p, 28, dns.size)

        // Checksum UDP con pseudo-cabecera
        var pseudo = 0
        pseudo += u16(p, 12) + u16(p, 14) + u16(p, 16) + u16(p, 18)
        pseudo += 17 + udpLength
        var udpSum = checksum(p, 20, udpLength, pseudo)
        if (udpSum == 0) udpSum = 0xFFFF
        p[26] = (udpSum shr 8).toByte(); p[27] = udpSum.toByte()
        return p
    }

    private fun checksum(b: ByteArray, offset: Int, length: Int, initial: Int): Int {
        var sum = initial.toLong()
        var i = offset
        val end = offset + length
        while (i + 1 < end) {
            sum += u16(b, i)
            i += 2
        }
        if (i < end) sum += (b[i].toInt() and 0xFF) shl 8
        while ((sum shr 16) != 0L) sum = (sum and 0xFFFF) + (sum shr 16)
        return sum.toInt().inv() and 0xFFFF
    }

    private fun u16(b: ByteArray, off: Int): Int =
        ((b[off].toInt() and 0xFF) shl 8) or (b[off + 1].toInt() and 0xFF)
}
