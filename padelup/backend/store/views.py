from datetime import datetime, timezone as dt_timezone

from django.conf import settings
from django.db import transaction
from django.utils import timezone
from rest_framework import status
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from app.models import PlayerStats
from app.serializers import PlayerStatsSerializer

from . import apple
from .models import StorePurchase


def reset_stats(stats):
    """Page blanche : matchs, victoires, défaites, heures et courbe de progression repartent de zéro.
    Le niveau, les badges, les amis et l'historique des matchs restent. Les matchs d'avant ne comptent plus."""
    stats.matches_played = 0
    stats.matches_won = 0
    stats.matches_lost = 0
    stats.total_hours = 0.0
    stats.skill_progression = []
    stats.stats_reset_at = timezone.now()
    stats.resets_count = (stats.resets_count or 0) + 1
    stats.save()
    return stats


class StatsResetView(APIView):
    """GET : de quoi afficher l'offre (produit, identifiant d'achat du compte, dernière remise à zéro).
    POST {"signed_transaction": "<JWS StoreKit 2>"} : vérifie l'achat Apple puis remet les statistiques à zéro."""
    permission_classes = [IsAuthenticated]

    def get(self, request):
        stats, _ = PlayerStats.objects.get_or_create(user=request.user)
        return Response({
            'product_id': settings.STATS_RESET_PRODUCT_ID,
            'account_token': str(apple.account_token(request.user)),
            'last_reset_at': stats.stats_reset_at,
            'resets_count': stats.resets_count,
            'stats': PlayerStatsSerializer(stats).data,
        })

    def post(self, request):
        jws = request.data.get('signed_transaction')
        try:
            tx = apple.verify_signed_transaction(jws)
        except apple.PurchaseError as e:
            return Response({'error': str(e)}, status=status.HTTP_400_BAD_REQUEST)

        if tx.get('productId') != settings.STATS_RESET_PRODUCT_ID:
            return Response({'error': "Cet achat n'est pas une réinitialisation des statistiques."}, status=status.HTTP_400_BAD_REQUEST)
        if tx.get('revocationDate'):
            return Response({'error': 'Cet achat a été remboursé ou annulé.'}, status=status.HTTP_400_BAD_REQUEST)
        token = tx.get('appAccountToken')
        if token and str(token).lower() != str(apple.account_token(request.user)).lower():
            return Response({'error': 'Cet achat a été fait pour un autre compte.'}, status=status.HTTP_403_FORBIDDEN)
        transaction_id = str(tx.get('transactionId') or '')
        if not transaction_id:
            return Response({'error': 'Achat illisible.'}, status=status.HTTP_400_BAD_REQUEST)

        with transaction.atomic():
            existing = StorePurchase.objects.select_for_update().filter(transaction_id=transaction_id).first()
            stats, _ = PlayerStats.objects.select_for_update().get_or_create(user=request.user)
            if existing:
                if existing.user_id != request.user.id:
                    return Response({'error': 'Cet achat a déjà servi à un autre compte.'}, status=status.HTTP_409_CONFLICT)
                # Déjà appliqué (l'app renvoie l'achat si elle n'a pas eu la réponse) : même résultat, rien de plus.
                return Response({'reset': True, 'already_applied': True, 'stats': PlayerStatsSerializer(stats).data})
            purchased = tx.get('purchaseDate')
            StorePurchase.objects.create(
                user=request.user, kind=StorePurchase.KIND_STATS_RESET, product_id=tx['productId'],
                transaction_id=transaction_id, original_transaction_id=str(tx.get('originalTransactionId') or ''),
                bundle_id=tx.get('bundleId') or '', environment=tx.get('environment') or '',
                purchased_at=datetime.fromtimestamp(purchased / 1000, tz=dt_timezone.utc) if purchased else None,
            )
            reset_stats(stats)
        return Response({'reset': True, 'already_applied': False, 'stats': PlayerStatsSerializer(stats).data})
