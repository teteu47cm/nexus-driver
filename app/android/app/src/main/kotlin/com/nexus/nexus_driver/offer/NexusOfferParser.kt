package com.nexus.nexus_driver.offer

import android.view.accessibility.AccessibilityNodeInfo
import com.nexus.nexus_driver.NexusCopilotState
import java.util.Locale
import kotlin.math.roundToInt

data class ParsedOffer(
    val appPackage: String,
    val appName: String,
    val value: Double,
    val distanceKm: Double,
    val minutes: Int,
    val rating: Double = 0.0,
    /** Viagens do passageiro, ex. 597 em "4,96 (597)". */
    val passengerTrips: Int = 0,
    val pickup: String? = null,
    val destination: String? = null,
    val fingerprint: String,
) {
    val perKm: Double get() = if (distanceKm > 0) value / distanceKm else 0.0
    val perHour: Double get() = if (minutes > 0) (value / minutes) * 60.0 else 0.0
    val profit: Double get() = NexusCopilotState.estimatedProfit(value, distanceKm)

    fun toMap(verdict: String): Map<String, Any> {
        return mapOf(
            "id" to fingerprint,
            "appPackage" to appPackage,
            "appName" to appName,
            "value" to value,
            "distanceKm" to distanceKm,
            "minutes" to minutes,
            "rating" to rating,
            "passengerTrips" to passengerTrips,
            "perKm" to perKm,
            "perHour" to perHour,
            "profit" to profit,
            "verdict" to verdict,
            "pickup" to (pickup ?: ""),
            "destination" to (destination ?: ""),
            "ts" to System.currentTimeMillis(),
        )
    }
}

object NexusOfferParser {
    private val moneyRe = Regex(
        """(?:R\$|R\s*\$|RS|R5)\s*(\d{1,3}(?:\.\d{3})*(?:,\d{2})?|\d+(?:[.,]\d{1,2})?)""",
        RegexOption.IGNORE_CASE,
    )
    private val moneyLooseRe = Regex(
        """(?<![\d])(\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2})(?![\d])""",
    )
    /** Uber/99: "6 min (1.7 km)" / "3 min · 1,2 km" / "34 minutos (24.7 km)". */
    private val segmentRe = Regex(
        """(\d+)\s*min(?:utos?)?\s*[\(·•|/\-–,]\s*(\d+(?:[.,]\d+)?)\s*km""",
        RegexOption.IGNORE_CASE,
    )
    /** Par frouxo: "7 min" … até 40 chars … "3.9 km" (OCR/99 em linhas separadas). */
    private val loosePairRe = Regex(
        """(\d+)\s*min(?:utos?)?\D{0,40}?(\d+(?:[.,]\d+)?)\s*km""",
        RegexOption.IGNORE_CASE,
    )
    private val kmRe = Regex(
        """(\d+(?:[.,]\d+)?)\s*km\b""",
        RegexOption.IGNORE_CASE,
    )
    /** 99 curto: "850 m" / "850m" até o passageiro (não confundir com "min"). */
    private val metersRe = Regex(
        """(?<![\d.,])(\d{2,4})\s*m\b(?!\s*in)""",
        RegexOption.IGNORE_CASE,
    )
    private val minRe = Regex(
        """(?<![\d\-])(\d+)\s*(?:min|minuto|minutos)\b""",
        RegexOption.IGNORE_CASE,
    )
    private val waitRangeRe = Regex(
        """\d+\s*[-–]\s*\d+\s*min""",
        RegexOption.IGNORE_CASE,
    )
    private val ratingRe = Regex(
        """(?:★|⭐|nota)?\s*(\d[.,]\d{2})\s*(?:\(|/|★|⭐)?""",
        RegexOption.IGNORE_CASE,
    )
    /** Uber BR: "4,96 (597)" na linha do passageiro. */
    private val ratingTripsRe = Regex(
        """(\d[.,]\d{2})\s*\((\d{1,6})\)""",
    )

    fun collectTexts(root: AccessibilityNodeInfo?): List<String> {
        if (root == null) return emptyList()
        val out = ArrayList<String>(96)
        walk(root, out)
        return out
    }

    private fun walk(node: AccessibilityNodeInfo, out: MutableList<String>) {
        node.text?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let { out.add(it) }
        node.contentDescription?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let { out.add(it) }
        node.hintText?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let { out.add(it) }
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            walk(child, out)
            child.recycle()
        }
    }

    fun parse(packageName: String, lines: List<String>): ParsedOffer? {
        val cleaned = lines.map { normalizeOcr(it) }.filter { it.isNotEmpty() }
        val blob = cleaned.joinToString("\n")
        if (blob.length < 4) return null
        if (!looksLikeOffer(blob)) return null

        val value = extractFare(blob) ?: return null

        // Embarque + corrida: SEMPRE somar os 2 trechos (99 costuma esconder o km do embarque).
        val resolved = resolvePickupAndTrip(
            packageName = packageName,
            blob = blob,
            lines = cleaned,
        ) ?: return null
        val distance = resolved.first
        val minutes = resolved.second

        val passenger = extractPassengerStats(blob, cleaned)

        val (pickup, destination) = extractAddresses(cleaned)

        val offer = ParsedOffer(
            appPackage = packageName,
            appName = appLabel(packageName),
            value = value,
            distanceKm = distance,
            minutes = minutes,
            rating = passenger.rating,
            passengerTrips = passenger.trips,
            pickup = pickup,
            destination = destination,
            fingerprint = String.format(
                Locale.US,
                "%s|%.2f|%.2f|%d",
                packageName,
                value,
                distance,
                minutes,
            ),
        )

        return if (isPlausible(offer)) offer else null
    }

    private data class PassengerStats(val rating: Double, val trips: Int)

    private fun extractPassengerStats(blob: String, lines: List<String>): PassengerStats {
        for (line in lines) {
            val m = ratingTripsRe.find(line) ?: continue
            val r = parseBrNumber(m.groupValues[1]) ?: continue
            val t = m.groupValues[2].toIntOrNull() ?: continue
            if (r in 4.50..5.0 && t in 1..50_000) {
                return PassengerStats(r, t)
            }
        }
        val rating = ratingRe.findAll(blob)
            .mapNotNull { parseBrNumber(it.groupValues[1]) }
            .filter { it in 4.50..5.0 }
            .maxOrNull() ?: 0.0
        return PassengerStats(rating, 0)
    }

    /**
     * Endereços Uber/99: logo abaixo de cada "X min (Y km)".
     * 1º = embarque, 2º = destino.
     */
    private fun extractAddresses(lines: List<String>): Pair<String?, String?> {
        val addresses = ArrayList<String>(4)
        var i = 0
        while (i < lines.size) {
            val line = lines[i].trim()
            val isSegment = segmentRe.containsMatchIn(line) ||
                loosePairRe.containsMatchIn(line) ||
                (
                    minRe.containsMatchIn(line) &&
                        i + 1 < lines.size &&
                        kmRe.containsMatchIn(lines[i + 1])
                )
            if (isSegment) {
                // Próximas linhas até achar endereço (pula km solto / ruído curto)
                var j = i + 1
                while (j < lines.size && j <= i + 3) {
                    val cand = lines[j].trim()
                    if (looksLikeAddress(cand)) {
                        addresses.add(cand)
                        break
                    }
                    // "3.9 km" sozinho — pula
                    if (kmRe.matches(cand) || minRe.containsMatchIn(cand)) {
                        j++
                        continue
                    }
                    j++
                }
            }
            i++
        }
        // Fallback: linhas com rua/av mesmo sem segmento colado
        if (addresses.size < 2) {
            for (line in lines) {
                val t = line.trim()
                if (looksLikeAddress(t) && addresses.none { it.equals(t, ignoreCase = true) }) {
                    addresses.add(t)
                }
                if (addresses.size >= 2) break
            }
        }
        val pickup = addresses.getOrNull(0)
        val destination = addresses.getOrNull(1)
        return pickup to destination
    }

    private fun looksLikeAddress(raw: String): Boolean {
        val t = raw.trim()
        if (t.length < 8 || t.length > 120) return false
        val lower = t.lowercase(Locale.ROOT)
        if (moneyRe.containsMatchIn(t) || segmentRe.containsMatchIn(t)) return false
        if (waitRangeRe.containsMatchIn(t)) return false
        if (Regex("""^\d+[.,]\d+\s*km$""", RegexOption.IGNORE_CASE).matches(t)) return false
        if (Regex("""^\d+\s*min""", RegexOption.IGNORE_CASE).containsMatchIn(t) &&
            t.length < 20
        ) {
            return false
        }
        val junk = listOf(
            "aceitar", "interesse", "recusar", "tenho interesse", "uberx", "ganhos",
            "procurando", "incluído", "incluido", "dinâmico", "dinamico", "est. de",
            "nexus", "bom", "ruim", "médio", "medio", "nota", "lucro", "r$/km",
            "passageiro", "buscar", "corrida", "opções", "opcoes",
            "taxa de serviço", "cartão", "cartao", "cpf", "verif", "promo",
        )
        if (junk.any { lower.contains(it) }) return false
        if (ratingRe.containsMatchIn(t) && t.length < 16) return false
        // Precisa parecer rua/bairro: tem letra e (vírgula ou tipo de logradouro)
        if (!t.any { it.isLetter() }) return false
        val streetHint = listOf(
            "rua", "r.", "av.", "avenida", "travessa", "tv.", "estrada", "rodovia",
            "alameda", "praça", "praca", "largo", "acesso", "br-", "rs-", "shopping",
            "porto alegre", "sarandi", "gravataí", "gravatai", "viamão", "viamao",
            "canoas", "alvorada", "cachoeirinha", ",",
        )
        return streetHint.any { lower.contains(it) } || (t.contains(',') && t.length >= 12)
    }

    /**
     * Soma km/min até o passageiro + corrida.
     * 99 frequentemente mostra embarque só como "3 min" / "850 m" e a corrida como "5,3 km".
     */
    private fun resolvePickupAndTrip(
        packageName: String,
        blob: String,
        lines: List<String>,
    ): Pair<Double, Int>? {
        val is99 = packageName.contains("app99", ignoreCase = true)
        val segments = extractRouteSegments(blob, lines)
        if (segments.size >= 2) {
            val use = segments.take(2)
            return use.sumOf { it.second }.coerceIn(0.4, 100.0) to
                use.sumOf { it.first }.coerceIn(2, 240)
        }

        val blobNoWait = waitRangeRe.replace(blob) { "" }
        val kms = collectKms(blobNoWait)
        val mins = collectMins(blobNoWait)
        val meterKms = metersRe.findAll(blobNoWait)
            .mapNotNull { it.groupValues[1].toIntOrNull() }
            .filter { it in 80..3500 }
            .map { it / 1000.0 }
            .filter { it in 0.08..3.5 }
            .toList()

        if (segments.size == 1) {
            val (segMin, segKm) = segments.first()
            val extraKm = (kms + meterKms)
                .filter { kotlin.math.abs(it - segKm) > 0.12 }
                .distinctBy { (it * 20).roundToInt() }
            val extraMin = mins.filter { it != segMin }

            // Preferir o outro km (embarque); se 99 e só veio tempo, estima km do tempo
            val pickupKm = when {
                extraKm.isNotEmpty() -> {
                    // Embarque costuma ser o menor, mas na 99 às vezes é o 1º da lista
                    if (is99 && extraKm.size == 1) extraKm.first()
                    else extraKm.minOrNull()!!
                }
                extraMin.isNotEmpty() -> estimateKmFromMinutes(extraMin.minOrNull()!!)
                is99 && mins.size >= 2 -> {
                    val other = mins.filter { it != segMin }.minOrNull()
                    other?.let { estimateKmFromMinutes(it) }
                }
                else -> null
            }
            val pickupMin = when {
                extraMin.isNotEmpty() -> extraMin.minOrNull()
                pickupKm != null -> estimateMinutes(pickupKm)
                else -> null
            }
            if (pickupKm != null) {
                return (segKm + pickupKm).coerceIn(0.4, 100.0) to
                    (segMin + (pickupMin ?: 0)).coerceIn(2, 240)
            }
            // 99: 1 segmento sem extra → ainda tenta metros soltos
            if (is99 && meterKms.isNotEmpty()) {
                val m = meterKms.first()
                return (segKm + m).coerceIn(0.4, 100.0) to
                    (segMin + estimateMinutes(m)).coerceIn(2, 240)
            }
            return segKm to segMin
        }

        // Sem segmento estruturado
        when {
            kms.size >= 2 -> {
                // Dois km distintos = embarque + corrida (soma os 2 primeiros na ordem da tela)
                val useKm = kms.take(2)
                val useMin = when {
                    mins.size >= 2 -> mins.take(2)
                    mins.size == 1 -> listOf(mins.first(), estimateMinutes(useKm[1]))
                    else -> useKm.map { estimateMinutes(it) }
                }
                return useKm.sum().coerceIn(0.4, 100.0) to
                    useMin.sum().coerceIn(2, 240)
            }
            kms.size == 1 && (mins.size >= 2 || meterKms.isNotEmpty()) -> {
                // Caso clássico 99: só 1 km (corrida) + tempo/metros do embarque
                val tripKm = kms.first()
                val pickKm = meterKms.firstOrNull()
                    ?: if (mins.size >= 2) estimateKmFromMinutes(mins.minOrNull()!!) else null
                val pickMin = if (mins.size >= 2) mins.minOrNull()!! else pickKm?.let { estimateMinutes(it) }
                val tripMin = if (mins.size >= 2) mins.maxOrNull()!! else estimateMinutes(tripKm)
                if (pickKm != null) {
                    return (tripKm + pickKm).coerceIn(0.4, 100.0) to
                        (tripMin + (pickMin ?: 0)).coerceIn(2, 240)
                }
                return tripKm to tripMin
            }
            kms.size == 1 -> return kms.first() to (mins.firstOrNull() ?: estimateMinutes(kms.first()))
            mins.size >= 2 -> {
                // Só tempos: estima km dos dois trechos
                val use = mins.sorted().takeLast(2)
                val kmSum = use.sumOf { estimateKmFromMinutes(it) }
                return kmSum.coerceIn(0.4, 100.0) to use.sum().coerceIn(2, 240)
            }
            mins.isNotEmpty() -> {
                val m = mins.maxOrNull()!!
                return estimateKmFromMinutes(m) to m
            }
            meterKms.isNotEmpty() -> {
                val k = meterKms.first()
                return k to estimateMinutes(k)
            }
            else -> return null
        }
    }

    private fun collectKms(blob: String): List<Double> =
        kmRe.findAll(blob)
            .mapNotNull { parseBrNumber(it.groupValues[1]) }
            .filter { it in 0.15..60.0 }
            .distinctBy { (it * 20).roundToInt() }
            .toList()

    private fun collectMins(blob: String): List<Int> =
        minRe.findAll(blob)
            .mapNotNull { it.groupValues[1].toIntOrNull() }
            .filter { it in 1..120 }
            .distinct()
            .toList()

    /**
     * Extrai até 2 trechos de rota (embarque → passageiro, depois corrida).
     * Aceita OCR com quebra de linha e formato 99 "3 min · 1,2 km".
     */
    private fun extractRouteSegments(blob: String, lines: List<String>): List<Pair<Int, Double>> {
        val flat = blob.replace(Regex("""\s+"""), " ")
        val out = ArrayList<Pair<Int, Double>>(4)

        fun add(min: Int, km: Double) {
            if (min !in 1..180 || km !in 0.08..80.0) return
            if (out.any { it.first == min && kotlin.math.abs(it.second - km) < 0.12 }) return
            out.add(min to km)
        }

        for (src in listOf(blob, flat)) {
            segmentRe.findAll(src).forEach { m ->
                val min = m.groupValues[1].toIntOrNull() ?: return@forEach
                val km = parseBrNumber(m.groupValues[2]) ?: return@forEach
                add(min, km)
            }
            loosePairRe.findAll(src).forEach { m ->
                val min = m.groupValues[1].toIntOrNull() ?: return@forEach
                val km = parseBrNumber(m.groupValues[2]) ?: return@forEach
                add(min, km)
            }
            if (out.size >= 2) return out.take(2)
        }

        // Pares em linhas vizinhas: "3 min" / "1,2 km" (muito comum na 99)
        var i = 0
        while (i < lines.size - 1 && out.size < 2) {
            val a = lines[i].trim()
            val b = lines[i + 1].trim()
            val minOnly = Regex("""^(\d+)\s*min(?:utos?)?$""", RegexOption.IGNORE_CASE)
                .find(a)
            val kmOnly = Regex("""^(\d+(?:[.,]\d+)?)\s*km$""", RegexOption.IGNORE_CASE)
                .find(b)
            if (minOnly != null && kmOnly != null) {
                val min = minOnly.groupValues[1].toIntOrNull()
                val km = parseBrNumber(kmOnly.groupValues[1])
                if (min != null && km != null) add(min, km)
            }
            // Também "1,2 km" depois "3 min"
            val kmFirst = Regex("""^(\d+(?:[.,]\d+)?)\s*km$""", RegexOption.IGNORE_CASE).find(a)
            val minSecond = Regex("""^(\d+)\s*min(?:utos?)?$""", RegexOption.IGNORE_CASE).find(b)
            if (kmFirst != null && minSecond != null) {
                val km = parseBrNumber(kmFirst.groupValues[1])
                val min = minSecond.groupValues[1].toIntOrNull()
                if (min != null && km != null) add(min, km)
            }
            i++
        }
        return out.take(2)
    }

    /** Rejeita lixo tipo R$5,88 / 71 km (histórico errado). */
    fun isPlausible(offer: ParsedOffer): Boolean {
        if (offer.value !in 6.0..500.0) return false
        if (offer.distanceKm !in 0.4..80.0) return false
        if (offer.minutes !in 2..200) return false
        if (offer.perKm < 0.85 || offer.perKm > 18.0) return false
        if (offer.perHour < 10.0 || offer.perHour > 350.0) return false
        return true
    }

    /** Prefere oferta com km total (embarque+corrida) em vez de só a corrida. */
    fun completenessScore(offer: ParsedOffer): Double {
        var s = offer.distanceKm
        if (offer.minutes >= 8) s += 0.5
        if (offer.rating >= 4.5) s += 0.25
        return s
    }

    private fun extractFare(blob: String): Double? {
        val candidates = moneyRe.findAll(blob).mapNotNull { m ->
            val v = parseBrNumber(m.groupValues[1]) ?: return@mapNotNull null
            val start = m.range.first
            val before = blob.substring((start - 3).coerceAtLeast(0), start)
            val after = blob.substring(m.range.last + 1).take(10).lowercase(Locale.ROOT)
            // Ignora +R$ (dinâmico incluso) e R$/km
            if (before.contains('+')) return@mapNotNull null
            if (after.trimStart().startsWith("/km") || after.trimStart().startsWith("/h")) {
                return@mapNotNull null
            }
            if (v !in 6.0..800.0) return@mapNotNull null
            v
        }.toList()

        if (candidates.isNotEmpty()) return candidates.maxOrNull()

        if (!looksLikeOffer(blob)) return null
        return moneyLooseRe.findAll(blob)
            .mapNotNull { parseBrNumber(it.groupValues[1]) }
            .filter { it in 8.0..500.0 }
            .maxOrNull()
    }

    private fun normalizeOcr(line: String): String {
        return line
            .replace('٫', ',')
            .replace('，', ',')
            .replace('·', '·')
            .replace('|', '·')
            .replace(Regex("""R\s*[S5$]\s*""", RegexOption.IGNORE_CASE)) { "R$ " }
            // "1,2km" / "1.2km" → "1,2 km"
            .replace(Regex("""(\d+(?:[.,]\d+)?)km\b""", RegexOption.IGNORE_CASE)) { m ->
                "${m.groupValues[1]} km"
            }
            .replace(Regex("""(\d+(?:[.,]\d+)?)min\b""", RegexOption.IGNORE_CASE)) { m ->
                "${m.groupValues[1]} min"
            }
            .replace(Regex("""(\d)\s+km""", RegexOption.IGNORE_CASE)) { m -> "${m.groupValues[1]} km" }
            .replace(Regex("""(\d)\s+min""", RegexOption.IGNORE_CASE)) { m -> "${m.groupValues[1]} min" }
    }

    private fun looksLikeOffer(blob: String): Boolean {
        val lower = blob.lowercase(Locale.ROOT)
        return listOf(
            "aceitar",
            "interesse",
            "recusar",
            "tenho interesse",
            "uberx",
            "destino",
            "ganhos",
            "passageiro",
            "embarque",
            "buscar",
            "corrida",
            "min (",
            "minutos (",
            "99pop",
            "99 pop",
            "até o passageiro",
            "ate o passageiro",
            "até você",
            "ate voce",
        ).any { lower.contains(it) }
    }

    private fun estimateMinutes(km: Double): Int {
        return (km / 22.0 * 60.0).roundToInt().coerceIn(3, 180)
    }

    private fun estimateKmFromMinutes(min: Int): Double {
        return (min / 60.0 * 22.0).coerceIn(0.5, 80.0)
    }

    private fun parseBrNumber(raw: String): Double? {
        val t = raw.trim()
        return when {
            t.contains(',') && t.contains('.') ->
                t.replace(".", "").replace(',', '.').toDoubleOrNull()
            t.contains(',') ->
                t.replace(',', '.').toDoubleOrNull()
            else -> t.toDoubleOrNull()
        }
    }

    fun appLabel(pkg: String): String = when (pkg) {
        "com.ubercab.driver" -> "Uber"
        "com.ubermoto.driver" -> "Uber Moto"
        "com.ubereats.driver" -> "Uber Delivery"
        "com.app99.driver" -> "99"
        "com.app99.food.driver" -> "99 Food"
        "sinet.startup.inDriver" -> "InDrive"
        "com.ifood.driver.app" -> "iFood"
        else -> pkg.substringAfterLast('.')
    }
}
