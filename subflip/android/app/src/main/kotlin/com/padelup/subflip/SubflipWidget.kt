package com.padelup.subflip

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.text.StaticLayout
import android.text.TextPaint
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar
import java.util.GregorianCalendar

/**
 * Le widget de l'écran d'accueil : ce qui reste à payer ce mois-ci et les prochains paiements. Il fait partie de
 * Subflip Pro : sans lui, il invite à le débloquer et ouvre l'app sur la feuille d'achat.
 */
class SubflipWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val data = WidgetData.load(context)
        for (id in ids) manager.updateAppWidget(id, views(context, data, manager.getAppWidgetOptions(id)))
        scheduleMidnight(context)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        manager.updateAppWidget(id, views(context, WidgetData.load(context), options))
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            // Minuit, ou l'heure du téléphone a changé : « demain » est devenu « aujourd'hui ».
            ACTION_REFRESH, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> refresh(context)
            else -> super.onReceive(context, intent)
        }
    }

    override fun onDisabled(context: Context) {
        (context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager)?.cancel(midnight(context))
    }

    companion object {
        private const val ACTION_REFRESH = "com.padelup.subflip.WIDGET_REFRESH"

        /** Les liens du widget : ouvrir l'app, ou l'ouvrir sur la feuille de Subflip Pro. */
        const val OPEN = "subflip://open"
        const val PRO = "subflip://pro"

        /** En dessous de cette largeur, le widget est en colonne (montant, puis le prochain paiement). */
        private const val WIDE = 220f

        /** En dessous de cette largeur, la case large n'a pas la place d'écrire les prix à côté des noms. */
        private const val ROOMY = 300f

        /** Redessine tous les widgets posés sur l'écran d'accueil. */
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, SubflipWidget::class.java))
            if (ids.isEmpty()) return
            val data = WidgetData.load(context)
            for (id in ids) manager.updateAppWidget(id, views(context, data, manager.getAppWidgetOptions(id)))
            scheduleMidnight(context)
        }

        private fun midnight(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, SubflipWidget::class.java).setAction(ACTION_REFRESH),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        /** Demande à être réveillé peu après minuit, sans réveiller le téléphone s'il dort. */
        private fun scheduleMidnight(context: Context) {
            val alarms = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val next = GregorianCalendar().apply {
                add(Calendar.DAY_OF_MONTH, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 5)
                set(Calendar.MILLISECOND, 0)
            }
            try {
                alarms.set(AlarmManager.RTC, next.timeInMillis, midnight(context))
            } catch (_: Exception) {
                // Sans réveil, le widget se remet à jour au passage suivant du système (toutes les heures).
            }
        }

        /** Le widget pour chacune des tailles que l'écran d'accueil lui donne (portrait, paysage). */
        private fun views(context: Context, data: WidgetData, options: Bundle?): RemoteViews {
            val (today, month) = WidgetData.today()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                @Suppress("DEPRECATION")
                val sizes = options?.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
                if (!sizes.isNullOrEmpty()) {
                    return RemoteViews(sizes.associateWith { render(context, data, it.width, it.height, today, month) })
                }
            }
            val width = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) ?: 0
            val height = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0) ?: 0
            return render(context, data, if (width > 0) width.toFloat() else 250f, if (height > 0) height.toFloat() else 110f, today, month)
        }

        /** Le widget dans une case de [width] x [height] dp, tel qu'il est le jour [today]. */
        fun render(context: Context, data: WidgetData, width: Float, height: Float, today: Long, month: Int): RemoteViews {
            val state = data.state(today)
            val views = when (state) {
                WidgetData.State.SETUP -> message(context, context.getString(R.string.widget_setup))
                WidgetData.State.STALE -> message(context, data.text("stale"))
                WidgetData.State.LOCKED -> locked(context, data, width, height)
                WidgetData.State.READY -> content(context, data, width, height, today, month)
            }
            val link = if (state == WidgetData.State.LOCKED) PRO else OPEN
            val open = Intent(Intent.ACTION_VIEW, Uri.parse(link), context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            views.setOnClickPendingIntent(
                android.R.id.background,
                PendingIntent.getActivity(context, if (link == PRO) 1 else 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE),
            )
            return views
        }

        /** Le widget sans Subflip Pro : il dit qu'il en fait partie, et ouvre l'app sur la feuille d'achat. */
        private fun locked(context: Context, data: WidgetData, width: Float, height: Float): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_locked)
            val text = data.text("lock")
            val button = data.text("unlock")
            views.setTextViewText(R.id.widget_text, text)
            views.setTextViewText(R.id.widget_button, button)
            // La phrase s'écrit toujours en entier : dans une petite case elle rapetisse, puis le bouton lui laisse
            // la place (toucher le widget ouvre de toute façon la feuille de Subflip Pro).
            val room = width - 28f
            val under = textHeight(context, button, 13f, room) + 22f
            val choice = listOf(14f to true, 13f to true, 12f to true, 12f to false, 11f to false, 10f to false)
                .firstOrNull { (sp, withButton) -> textHeight(context, text, sp, room) + (if (withButton) under else 0f) <= height - 28f }
                ?: (10f to false)
            views.setTextViewTextSize(R.id.widget_text, TypedValue.COMPLEX_UNIT_SP, choice.first)
            views.setViewVisibility(R.id.widget_button, if (choice.second) View.VISIBLE else View.GONE)
            return views
        }

        /** La hauteur en dp que prend [text], en gras à la taille [sp], dans une largeur de [width] dp. */
        private fun textHeight(context: Context, text: String, sp: Float, width: Float): Float {
            val metrics = context.resources.displayMetrics
            val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, sp, metrics)
                typeface = Typeface.DEFAULT_BOLD
            }
            val pixels = (width * metrics.density).toInt().coerceAtLeast(1)
            return StaticLayout.Builder.obtain(text, 0, text.length, paint, pixels).build().height / metrics.density
        }

        private fun message(context: Context, text: String) =
            RemoteViews(context.packageName, R.layout.widget_message).apply { setTextViewText(R.id.widget_text, text) }

        private fun content(context: Context, data: WidgetData, width: Float, height: Float, today: Long, month: Int): RemoteViews {
            val wide = width >= WIDE
            val views = RemoteViews(context.packageName, if (wide) R.layout.widget_wide else R.layout.widget_small)
            views.setTextViewText(R.id.widget_caption, data.text("left"))
            views.setTextViewText(R.id.widget_amount, data.amount(today, month))
            // Autant de paiements que la hauteur en laisse voir : un dans la petite case, jusqu'à quatre dans la large.
            val count = if (wide) ((height - 20f) / 36f).toInt().coerceIn(1, 4) else ((height - 78f) / 36f).toInt().coerceIn(1, 3)
            val rows = data.rows(today, count)
            views.removeAllViews(R.id.widget_rows)
            if (rows.isEmpty()) {
                views.setViewVisibility(R.id.widget_note, View.VISIBLE)
                views.setTextViewText(R.id.widget_note, data.text(if (data.empty) "empty" else "none"))
            } else {
                views.setViewVisibility(R.id.widget_note, View.GONE)
                val size = (30 * context.resources.displayMetrics.density).toInt().coerceIn(30, 120)
                // Le prix s'écrit là où il tient en entier : à droite dans une case assez large, après le jour dans
                // la petite case. Sinon la ligne s'en passe, plutôt que de couper le nom ou le jour.
                val room = width - 28f - 36f - 4f
                val priced = if (wide) width >= ROOMY else rows.all { textWidth(context, it.whenText + " · " + it.price, 11f) <= room }
                // Dans une case très étroite, la tuile ne laisserait pas la place d'écrire le jour : la ligne s'en passe.
                val plain = !wide && room < 56f
                for (row in rows) {
                    val line = RemoteViews(
                        context.packageName,
                        if (wide) R.layout.widget_row else if (plain) R.layout.widget_row_plain else R.layout.widget_row_small,
                    )
                    if (!plain) line.setImageViewBitmap(R.id.widget_tile, tile(context, row, size))
                    line.setTextViewText(R.id.widget_name, row.name)
                    if (wide) {
                        line.setTextViewText(R.id.widget_when, row.whenText)
                        line.setTextViewText(R.id.widget_price, row.price)
                        line.setViewVisibility(R.id.widget_price, if (priced) View.VISIBLE else View.GONE)
                    } else {
                        line.setTextViewText(R.id.widget_when, if (priced) row.whenText + " · " + row.price else row.whenText)
                    }
                    views.addView(R.id.widget_rows, line)
                }
            }
            return views
        }

        /** La largeur d'un texte, en dp, à la taille [sp] et avec le réglage de taille de texte du téléphone. */
        private fun textWidth(context: Context, text: String, sp: Float): Float {
            val metrics = context.resources.displayMetrics
            val paint = Paint().apply { textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, sp, metrics) }
            return paint.measureText(text) / metrics.density
        }

        /** La tuile d'un abonnement : le dessin de son service, ou son initiale sur sa couleur. */
        private fun tile(context: Context, row: WidgetRow, size: Int): Bitmap {
            if (row.service != null) {
                try {
                    context.assets.open("tiles/${row.service}.png").use { stream ->
                        BitmapFactory.decodeStream(stream)?.let { return it }
                    }
                } catch (_: Exception) {
                    // Un service sans image : son initiale, comme un abonnement saisi à la main.
                }
            }
            val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            paint.color = color(row.color, 0xFF3B5BDB.toInt())
            val radius = size * 0.27f
            canvas.drawRoundRect(RectF(0f, 0f, size.toFloat(), size.toFloat()), radius, radius, paint)
            paint.color = color(row.ink, Color.WHITE)
            paint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            paint.textAlign = Paint.Align.CENTER
            paint.textSize = size * (if (row.letter.length > 1) 0.40f else 0.52f)
            canvas.drawText(row.letter, size / 2f, size / 2f - (paint.descent() + paint.ascent()) / 2f, paint)
            return bitmap
        }

        private fun color(hex: String, fallback: Int): Int = try {
            Color.parseColor(hex)
        } catch (_: Exception) {
            fallback
        }
    }
}
