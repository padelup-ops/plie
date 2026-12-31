package com.padelup.subflip

import android.content.Context
import java.util.Calendar
import java.util.GregorianCalendar
import org.json.JSONArray
import org.json.JSONObject

/** Un paiement à venir, tel que le widget l'affiche. */
class WidgetRow(val name: String, val price: String, val whenText: String, val service: String?, val color: String, val ink: String, val letter: String)

/**
 * La fiche que l'app donne à ses widgets (lib/widget_data.dart), lue pour un jour donné : les prix, les dates et
 * ce qui reste à payer y sont déjà écrits, il ne reste qu'à regarder quel jour on est.
 */
class WidgetData private constructor(private val json: JSONObject?) {
    enum class State { SETUP, LOCKED, STALE, READY }

    private val texts: JSONObject? = json?.optJSONObject("t")

    fun text(key: String): String = texts?.optString(key).orEmpty()

    fun state(today: Long): State = when {
        json == null || texts == null -> State.SETUP
        !json.optBoolean("pro") -> State.LOCKED
        today > json.optLong("until", Long.MAX_VALUE) -> State.STALE
        else -> State.READY
    }

    /** Vrai si la personne n'a encore aucun abonnement. */
    val empty: Boolean get() = (json?.optJSONArray("subs")?.length() ?: 0) == 0

    private fun firstFrom(due: JSONArray, today: Long): Int {
        for (i in 0 until due.length()) {
            if (due.getJSONArray(i).getLong(0) >= today) return i
        }
        return -1
    }

    /** Ce qui reste à payer dans le mois [month] (année x 12 + mois, janvier = 0), à partir du jour [today]. */
    fun amount(today: Long, month: Int): String {
        val due = json?.optJSONArray("due") ?: return text("zero")
        val first = firstFrom(due, today)
        if (first < 0 || due.getJSONArray(first).getInt(4) != month) return text("zero")
        return due.getJSONArray(first).getString(2)
    }

    /** Les [count] prochains paiements à partir du jour [today]. */
    fun rows(today: Long, count: Int): List<WidgetRow> {
        val due = json?.optJSONArray("due") ?: return emptyList()
        val subs = json.optJSONArray("subs") ?: return emptyList()
        val first = firstFrom(due, today)
        if (first < 0) return emptyList()
        return (first until minOf(due.length(), first + count)).map { i ->
            val entry = due.getJSONArray(i)
            val sub = subs.getJSONObject(entry.getInt(1))
            val whenText = when (entry.getLong(0) - today) {
                0L -> text("today")
                1L -> text("tomorrow")
                else -> entry.getString(3)
            }
            WidgetRow(
                name = sub.optString("n"),
                price = sub.optString("p"),
                whenText = whenText,
                service = if (sub.has("s")) sub.getString("s") else null,
                color = sub.optString("c", "#3b5bdb"),
                ink = sub.optString("f", "#ffffff"),
                letter = sub.optString("l", "?"),
            )
        }
    }

    companion object {
        private const val FILE = "subflip_widget"
        private const val KEY = "snapshot"

        fun parse(text: String?): WidgetData {
            if (text.isNullOrEmpty()) return WidgetData(null)
            return try {
                WidgetData(JSONObject(text))
            } catch (_: Exception) {
                // Une fiche illisible : le widget demande d'ouvrir l'app, qui la récrira.
                WidgetData(null)
            }
        }

        fun save(context: Context, text: String?) {
            context.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putString(KEY, text).apply()
        }

        fun load(context: Context): WidgetData =
            parse(context.getSharedPreferences(FILE, Context.MODE_PRIVATE).getString(KEY, null))

        /** Le nombre de jours entre le 1er janvier 1970 et une date du calendrier. */
        fun epochDay(year: Int, month: Int, day: Int): Long {
            val y = if (month <= 2) year - 1 else year
            val era = (if (y >= 0) y else y - 399) / 400
            val yearOfEra = y - era * 400
            val dayOfYear = (153 * (month + (if (month > 2) -3 else 9)) + 2) / 5 + day - 1
            val dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
            return era * 146097L + dayOfEra - 719468L
        }

        /**
         * Le jour d'aujourd'hui à l'heure du téléphone, et son mois (année x 12 + mois, janvier = 0). Toujours dans
         * le calendrier grégorien, comme l'app, même si le téléphone en affiche un autre.
         */
        fun today(now: Calendar = GregorianCalendar()): Pair<Long, Int> {
            val year = now.get(Calendar.YEAR)
            val month = now.get(Calendar.MONTH)
            return epochDay(year, month + 1, now.get(Calendar.DAY_OF_MONTH)) to year * 12 + month
        }
    }
}
