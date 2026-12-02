# Rejoint les migrations du serveur de test (0023-0025) et celles de padelup-backend-forked (0023-0025).

from django.db import migrations


class Migration(migrations.Migration):

    dependencies = [
        ("app", "0025_alerts"),
        ("app", "0025_playerstats_resets_count_playerstats_stats_reset_at"),
    ]

    operations = []
