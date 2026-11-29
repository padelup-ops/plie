from django.contrib.auth.models import User
from django.db import models


class StorePurchase(models.Model):
    """Un achat intégré Apple, vérifié et utilisé une seule fois.

    L'identifiant de transaction d'Apple est unique : un même achat ne peut pas servir deux fois, ni à deux comptes.
    """
    KIND_STATS_RESET = 'stats_reset'
    KIND_CHOICES = [(KIND_STATS_RESET, 'Réinitialisation des statistiques')]

    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name='store_purchases')
    kind = models.CharField(max_length=40, choices=KIND_CHOICES)
    product_id = models.CharField(max_length=200)
    transaction_id = models.CharField(max_length=100, unique=True)
    original_transaction_id = models.CharField(max_length=100, blank=True)
    bundle_id = models.CharField(max_length=200, blank=True)
    environment = models.CharField(max_length=20, blank=True)  # Production, Sandbox…
    purchased_at = models.DateTimeField(null=True, blank=True)
    used_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-used_at']
        verbose_name = 'Achat'

    def __str__(self):
        return f'{self.user.username} · {self.get_kind_display()} · {self.transaction_id}'
