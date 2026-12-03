"""Retire les notes sans avis et les prix par défaut des clubs sans terrain (voir la commande nettoyer_clubs)."""
from decimal import Decimal

from django.db import migrations


def clean(apps, schema_editor):
    Club = apps.get_model('app', 'Club')
    Club.objects.filter(review_count=0).exclude(rating=0).update(rating=0)
    ids = list(Club.objects.filter(courts__isnull=True, price_min=Decimal('25.00'), price_max=Decimal('60.00'))
               .values_list('pk', flat=True))
    Club.objects.filter(pk__in=ids).update(price_min=0, price_max=0)


class Migration(migrations.Migration):
    dependencies = [('app', '0027_weather_forecast')]
    operations = [migrations.RunPython(clean, migrations.RunPython.noop)]
