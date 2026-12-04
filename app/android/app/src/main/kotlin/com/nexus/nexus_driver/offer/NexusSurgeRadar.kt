package com.nexus.nexus_driver.offer

import java.util.Locale

/**
 * Lê dinâmica/boost **já visível** na tela (Uber/99) sem forçar refresh.
 * Passivo: só observa a11y/OCR.
 *
 * Uber BR:
 * - Banner: "Próxima viagem: +R$ 9,25"  ← valor do motorista (prioridade)
 * - Pins: map_marker_title "+R$ 11,50" etc. (área)
 */
data class SurgeReading(
    val amount: Double?,
    val label: String,
    val source: String,
    val raw: String,
) {
    val display: String
        get() = when {
            amount != null && amount > 0 ->
                "+R$ ${"%.2f".format(Locale("pt", "BR"), amount)}"
            else -> label
        }

    fun toMap(): Map<String, Any?> = mapOf(
        "amount" to amount,
        "label" to label,
        "source" to source,
        "raw" to raw,
        "display" to display,
        "ts" to System.currentTimeMillis(),
    )
}

object NexusSurgeRadar {
    /** Normaliza NBSP / espaços estreitos que a Uber coloca em "R$ 9,25". */
    private fun normalize(s: String): String =
        s.replace('\u00a0', ' ')
            .replace('\u202f', ' ')
            .replace('\u2007', ' ')
            .trim()

    private val moneyAmt =
        """(\d{1,3}(?:\.\d{3})*(?:,\d{2})?|\d+(?:[.,]\d{1,2})?)"""

    /** Banner principal: "Próxima viagem: +R$ 9,25" */
    private val nextTrip = Regex(
        """pr[oó]xima\s+viagem[^0-9R$+\-]{0,16}\+?\s*(?:R\$|R\s*\$|RS)\s*$moneyAmt""",
        RegexOption.IGNORE_CASE,
    )

    private val dinamicaMoney = Regex(
        """din[aá]mica[^0-9R$+\-]{0,24}\+?\s*(?:R\$|R\s*\$|RS)?\s*$moneyAmt""" +
            """|\+?\s*(?:R\$|R\s*\$|RS)\s*$moneyAmt\s*(?:de\s+)?din[aá]mica""",
        setOf(RegexOption.IGNORE_CASE),
    )

    private val boostMoney = Regex(
        """(?:boost|b[oô]nus|turbo\+|turbo\s*\+|prioridade)[^0-9R$+\-]{0,24}\+?\s*(?:R\$|R\s*\$|RS)?\s*$moneyAmt""",
        RegexOption.IGNORE_CASE,
    )

    /** Pin do mapa Uber: exige o "+", senão pega "R$ 0,00" de ganhos. */
    private val plusMoney = Regex(
        """(?<![A-Za-z0-9])\+\s*(?:R\$|R\s*\$|RS)\s*$moneyAmt(?![A-Za-z0-9])""",
        setOf(RegexOption.IGNORE_CASE, RegexOption.MULTILINE),
    )

    fun extract(lines: List<String>): SurgeReading? {
        val cleaned = lines.map { normalize(it) }.filter { it.isNotEmpty() }
        if (cleaned.isEmpty()) return null
        val blob = cleaned.joinToString("\n")
        val lower = blob.lowercase(Locale.ROOT)

        // 1) Banner "Próxima viagem" — o que o motorista vê como dinâmica atual
        nextTrip.find(blob)?.let { m ->
            val amt = parseBr(m.groupValues[1])
            if (amt != null && amt in 0.5..80.0) {
                return SurgeReading(amt, "Próxima viagem", "next_trip", m.value)
            }
        }

        dinamicaMoney.find(blob)?.let { m ->
            val rawAmt = m.groupValues.drop(1).firstOrNull { it.isNotBlank() }
            val amt = rawAmt?.let { parseBr(it) }
            if (amt != null && amt in 0.5..80.0) {
                return SurgeReading(amt, "Dinâmica", "dinamica", m.value)
            }
        }

        boostMoney.find(blob)?.let { m ->
            val amt = parseBr(m.groupValues[1])
            if (amt != null && amt in 0.5..80.0) {
                return SurgeReading(amt, "Boost", "boost", m.value)
            }
        }

        // 2) Pins "+R$X" no mapa — se não há banner, usa o maior da área
        val plusHits = plusMoney.findAll(blob).mapNotNull { m ->
            val rawAmt = m.groupValues.drop(1).firstOrNull { it.isNotBlank() } ?: return@mapNotNull null
            val amt = parseBr(rawAmt) ?: return@mapNotNull null
            if (amt in 0.5..80.0) amt to m.value else null
        }.toList()

        if (plusHits.isNotEmpty()) {
            val best = plusHits.maxBy { it.first }
            return SurgeReading(best.first, "Dinâmica (mapa)", "map_plus", best.second)
        }

        if (Regex("""\bdin[aá]mica\b|pre[cç]o\s+din[aâ]mico""", RegexOption.IGNORE_CASE)
                .containsMatchIn(blob)
        ) {
            return SurgeReading(null, "Dinâmica ativa", "flag", "dinamica")
        }
        if (Regex("""\bboost\b""", RegexOption.IGNORE_CASE).containsMatchIn(blob) ||
            lower.contains("turbo+")
        ) {
            return SurgeReading(null, "Boost ativo", "flag", "boost")
        }

        return null
    }

    /** Todas as dinâmicas visíveis (banner + pins). */
    fun extractAll(lines: List<String>): List<SurgeReading> {
        val cleaned = lines.map { normalize(it) }.filter { it.isNotEmpty() }
        if (cleaned.isEmpty()) return emptyList()
        val blob = cleaned.joinToString("\n")
        val out = mutableListOf<SurgeReading>()

        nextTrip.find(blob)?.let { m ->
            val amt = parseBr(m.groupValues[1])
            if (amt != null && amt in 0.5..80.0) {
                out += SurgeReading(amt, "Próxima viagem", "next_trip", m.value)
            }
        }

        for (m in plusMoney.findAll(blob)) {
            val rawAmt = m.groupValues.drop(1).firstOrNull { it.isNotBlank() } ?: continue
            val amt = parseBr(rawAmt) ?: continue
            if (amt !in 0.5..80.0) continue
            // Evita duplicar o valor do banner "Próxima viagem: +R$ 9,25"
            if (out.any { it.source == "next_trip" && it.amount == amt }) continue
            out += SurgeReading(amt, "Dinâmica", "map_plus", m.value)
        }

        return out.distinctBy { "${it.source}:${it.amount}" }
            .sortedByDescending { it.amount ?: 0.0 }
    }

    fun selfTest(): List<Map<String, Any?>> {
        val liveDump = listOf(
            "R$ 0,00",
            "Próxima viagem: +R$\u00a09,25",
            "Preço dinâmico mínimo",
            "Área de espera do motorista parceiro",
            "+R$\u00a011,50",
            "+R$\u00a08,50",
            "+R$\u00a09,50",
            "+R$\u00a06,25",
            "+R$\u00a03,25",
            "+R$\u00a03",
            "+R$\u00a05",
            "+R$\u00a01",
        )
        val samples = listOf(
            listOf("Dinâmica de R$3,00"),
            listOf("+R$\u00a02,75"),
            liveDump,
            listOf("UberX · Aceitar · 12,40"),
        )
        return samples.map { lines ->
            val r = extract(lines)
            val all = extractAll(lines)
            mapOf(
                "input" to lines.take(3).joinToString(" | ") + if (lines.size > 3) " …" else "",
                "primary" to r?.display,
                "source" to r?.source,
                "amount" to r?.amount,
                "pins" to all.map { it.display },
            )
        }
    }

    private fun parseBr(raw: String): Double? {
        val t = normalize(raw)
        return if (t.contains(',')) {
            t.replace(".", "").replace(',', '.').toDoubleOrNull()
        } else {
            t.toDoubleOrNull()
        }
    }
}
