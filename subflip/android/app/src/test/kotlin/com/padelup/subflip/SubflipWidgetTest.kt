package com.padelup.subflip

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.TextView
import java.io.File
import java.util.GregorianCalendar
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.json.JSONArray
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Le widget, dessiné pour de bon à partir des fiches d'exemple que l'app écrit (test/fixtures, côté Flutter) :
 * ce qu'il affiche est vérifié, et ses images sont laissées dans build/widget pour être regardées.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-xxhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class SubflipWidgetTest {
    private val context: Context get() = RuntimeEnvironment.getApplication()

    // Le jour de la vidéo du concept : le 17 décembre 2026.
    private val today = WidgetData.epochDay(2026, 12, 17)
    private val month = 2026 * 12 + 11

    private fun sample(name: String) = WidgetData.parse(File("../../test/fixtures/$name.json").readText())

    private fun draw(data: WidgetData, width: Float, height: Float, name: String, day: Long = today, ym: Int = month): View {
        val density = context.resources.displayMetrics.density
        val w = (width * density).toInt()
        val h = (height * density).toInt()
        val view = SubflipWidget.render(context, data, width, height, day, ym).apply(context, FrameLayout(context))
        view.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY))
        view.layout(0, 0, w, h)
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        view.draw(Canvas(bitmap))
        val out = File(System.getProperty("subflip.widget.out") ?: "build/widget").apply { mkdirs() }
        File(out, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        return view
    }

    private fun texts(view: View): List<String> = when {
        view.visibility != View.VISIBLE -> emptyList()
        view is TextView -> listOf(view.text.toString())
        view is ViewGroup -> (0 until view.childCount).flatMap { texts(view.getChildAt(it)) }
        else -> emptyList()
    }

    /** Vrai si un texte est coupé : par « … », par le nombre de lignes permis, ou par la hauteur de sa place. */
    private fun isCut(text: TextView): Boolean {
        val layout = text.layout ?: return false
        return (0 until layout.lineCount).any { layout.getEllipsisCount(it) > 0 } ||
            layout.lineCount > text.maxLines ||
            layout.height > text.height - text.paddingTop - text.paddingBottom + 1
    }

    /** Vrai si rien n'est coupé : aucun texte, et aucun élément qui dépasse de sa place. */
    private fun fits(view: View): Boolean = when {
        view.visibility != View.VISIBLE -> true
        view is TextView -> !isCut(view)
        view is ViewGroup -> (0 until view.childCount).all { i ->
            val child = view.getChildAt(i)
            child.visibility != View.VISIBLE ||
                (child.left >= 0 && child.top >= 0 && child.right <= view.width && child.bottom <= view.height && fits(child))
        }
        else -> true
    }

    /** Les textes coupés, tels qu'ils sont écrits en entier. */
    private fun cut(view: View): List<String> = when {
        view.visibility != View.VISIBLE -> emptyList()
        view is TextView -> if (isCut(view)) listOf(view.text.toString()) else emptyList()
        view is ViewGroup -> (0 until view.childCount).flatMap { cut(view.getChildAt(it)) }
        else -> emptyList()
    }

    /**
     * Jour après jour, le widget lit dans la fiche ce que l'app affiche ce jour-là : les jours d'exemple sont écrits
     * par l'app elle-même, avec son propre calcul du mois (test/home_widgets_test.dart).
     */
    private fun sameAsTheApp(name: String) {
        val data = sample(name)
        val days = JSONArray(File("../../test/fixtures/${name}_days.json").readText())
        assertTrue(days.length() >= 100)
        for (i in 0 until days.length()) {
            val shown = days.getJSONObject(i)
            val date = shown.getJSONArray("date")
            val (y, m, d) = Triple(date.getInt(0), date.getInt(1), date.getInt(2))
            val label = "$name $y-$m-$d"
            val day = shown.getLong("day")
            val ym = shown.getInt("month")
            assertEquals(label, day, WidgetData.epochDay(y, m, d))
            // Le jour du téléphone, tôt le matin comme tard le soir.
            assertEquals(label, day to ym, WidgetData.today(GregorianCalendar(y, m - 1, d, 0, 30)))
            assertEquals(label, day to ym, WidgetData.today(GregorianCalendar(y, m - 1, d, 23, 30)))
            assertEquals(label, WidgetData.State.READY, data.state(day))
            assertEquals(label, shown.getString("amount"), data.amount(day, ym))
            val rows = shown.getJSONArray("rows")
            assertEquals(
                label,
                (0 until rows.length()).map { r -> rows.getJSONArray(r).let { listOf(it.getString(0), it.getString(1), it.getString(2)) } },
                data.rows(day, rows.length()).map { listOf(it.name, it.whenText, it.price) },
            )
        }
    }

    @Test
    fun `jour apres jour, le widget affiche ce que l'app affiche`() {
        sameAsTheApp("widget")
        sameAsTheApp("widget_fr")
    }

    @Test
    fun `des noms longs et de gros montants - seuls les noms sont raccourcis`() {
        val names = listOf("Adobe Creative Cloud Toutes les applications", "Salle de sport du quartier", "YouTube Premium Famille", "Assurance habitation")
        val sizes = listOf(Triple(320f, 150f, "long_wide"), Triple(250f, 110f, "long_wide_low"), Triple(190f, 190f, "long_roomy"), Triple(155f, 155f, "long_small"), Triple(110f, 110f, "long_low"))
        for ((width, height, name) in sizes) {
            val view = draw(sample("widget_long"), width, height, name)
            assertEquals(name, emptyList<String>(), cut(view) - names.toSet())
            // Le montant entier : plus de treize mille euros.
            assertTrue(name, texts(view).contains("13\u202F654,12\u00A0€"))
        }
        // Dans la case large, les prix restent entiers à côté des noms raccourcis.
        assertTrue(texts(draw(sample("widget_long"), 320f, 150f, "long_wide")).containsAll(listOf("1\u202F234,56\u00A0€", "49,90\u00A0€", "23,99\u00A0€")))
    }

    @Test
    fun `les jours se comptent comme dans l'app`() {
        assertEquals(0L, WidgetData.epochDay(1970, 1, 1))
        assertEquals(20804L, today)
        assertEquals(20804L + 15, WidgetData.epochDay(2027, 1, 1))
        assertEquals(19782L, WidgetData.epochDay(2024, 2, 29))
        assertEquals(today to month, WidgetData.today(GregorianCalendar(2026, 11, 17, 23, 59)))
        assertEquals(today + 1 to month, WidgetData.today(GregorianCalendar(2026, 11, 18, 0, 0)))
    }

    @Test
    fun `la case large - ce qui reste a payer et les prochains paiements`() {
        val view = draw(sample("widget"), 320f, 150f, "wide")
        assertEquals(
            listOf("Left this month", "$58.97", "Spotify", "Tomorrow", "$12.99", "Figma", "Mon, Dec 21", "$16.00", "Dropbox", "Thu, Dec 24", "$11.99"),
            texts(view),
        )
        assertTrue(fits(view))
        // Moins haute et moins large, elle montre moins de paiements, sans leur prix, plutôt que de couper les noms.
        val low = draw(sample("widget"), 250f, 110f, "wide_low")
        assertEquals(listOf("Left this month", "$58.97", "Spotify", "Tomorrow", "Figma", "Mon, Dec 21"), texts(low))
        assertTrue(fits(low))
        // Plus haute, elle en montre quatre.
        assertEquals(4, texts(draw(sample("widget"), 360f, 190f, "wide_tall")).count { it.startsWith("$") } - 1)
    }

    @Test
    fun `la petite case - le montant et le prochain paiement`() {
        // Assez large, chaque paiement donne son jour et son prix.
        val roomy = draw(sample("widget"), 190f, 190f, "small_roomy")
        assertEquals(listOf("Left this month", "$58.97", "Spotify", "Tomorrow · $12.99", "Figma", "Mon, Dec 21 · $16.00", "Dropbox", "Thu, Dec 24 · $11.99"), texts(roomy))
        assertTrue(fits(roomy))
        // Plus étroite, le jour seulement : rien n'est coupé.
        val view = draw(sample("widget"), 155f, 155f, "small")
        assertEquals(listOf("Left this month", "$58.97", "Spotify", "Tomorrow", "Figma", "Mon, Dec 21"), texts(view))
        assertTrue(fits(view))
        // La plus petite case des anciens téléphones : le montant et le prochain paiement.
        val low = draw(sample("widget"), 110f, 110f, "small_low")
        assertEquals(listOf("Left this month", "$58.97", "Spotify", "Tomorrow"), texts(low))
        assertTrue(fits(low))
    }

    @Test
    fun `les jours passent sans que l'app soit rouverte`() {
        val data = sample("widget")
        // Le lendemain du paiement de Spotify, il est sorti du reste à payer.
        val view = draw(data, 320f, 150f, "wide_dec19", today + 2)
        assertEquals(listOf("Left this month", "$45.98", "Figma", "Mon, Dec 21", "$16.00"), texts(view).take(5))
        // Après le dernier paiement du mois : zéro, et la liste montre janvier.
        assertEquals(listOf("Left this month", "$0.00", "Notion", "Sat, Jan 2", "$12.00"), texts(draw(data, 320f, 150f, "wide_dec29", today + 12)).take(5))
        // Très longtemps après : le widget demande de rouvrir l'app.
        assertEquals(listOf("Subflip", "Open Subflip to refresh"), texts(draw(data, 320f, 150f, "stale", today + 400, month + 13)))
    }

    @Test
    fun `en francais`() {
        val view = draw(sample("widget_fr"), 320f, 150f, "wide_fr")
        assertEquals(listOf("Reste ce mois-ci", "58,97\u00A0€", "Spotify", "Demain", "12,99\u00A0€"), texts(view).take(5))
        assertTrue(fits(view))
        assertTrue(fits(draw(sample("widget_fr"), 155f, 155f, "small_fr")))
    }

    @Test
    @Config(qualifiers = "w411dp-h891dp-night-xxhdpi")
    fun `quand le telephone est en sombre`() {
        assertTrue(fits(draw(sample("widget"), 320f, 150f, "night_wide")))
        assertTrue(fits(draw(sample("widget"), 155f, 155f, "night_small")))
        assertTrue(fits(draw(sample("widget_locked"), 155f, 155f, "night_locked")))
    }

    @Test
    fun `sans Subflip Pro - le widget invite a le debloquer`() {
        assertEquals(listOf("Widgets come with Subflip Pro", "Unlock"), texts(draw(sample("widget_locked"), 320f, 150f, "locked_wide")))
        assertTrue(fits(draw(sample("widget_locked"), 155f, 155f, "locked_small")))
        // Dans la plus petite case, la phrase reste entière ; le bouton lui laisse la place s'il le faut.
        val low = draw(sample("widget_locked"), 110f, 110f, "locked_low")
        assertTrue(fits(low))
        assertEquals("Widgets come with Subflip Pro", texts(low).first())
        // En français, la phrase est plus longue.
        assertEquals(listOf("Les widgets font partie de Subflip Pro", "Débloquer"), texts(draw(sample("widget_locked_fr"), 155f, 155f, "locked_small_fr")))
        assertTrue(fits(draw(sample("widget_locked_fr"), 155f, 155f, "locked_small_fr")))
        val lowFr = draw(sample("widget_locked_fr"), 110f, 110f, "locked_low_fr")
        assertTrue(fits(lowFr))
        assertEquals(listOf("Les widgets font partie de Subflip Pro"), texts(lowFr))
        assertTrue(fits(draw(sample("widget_locked_fr"), 320f, 150f, "locked_wide_fr")))
        assertTrue(fits(draw(sample("widget_locked_fr"), 250f, 100f, "locked_wide_low_fr")))
    }

    @Test
    fun `aucun abonnement, et l'app jamais ouverte`() {
        assertEquals(listOf("Left this month", "$0.00", "Add a subscription in Subflip"), texts(draw(sample("widget_empty"), 320f, 150f, "empty")))
        assertEquals(listOf("Subflip", "Open Subflip to set up this widget"), texts(draw(WidgetData.parse(null), 155f, 155f, "setup")))
        assertEquals(listOf("Subflip", "Open Subflip to set up this widget"), texts(draw(WidgetData.parse("{pas du json"), 155f, 155f, "broken")))
    }
}
