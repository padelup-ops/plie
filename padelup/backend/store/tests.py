from datetime import timedelta
from unittest import mock

from django.contrib.auth.models import User
from django.test import TestCase, override_settings
from django.utils import timezone
from rest_framework.test import APIClient

from app.models import Match, MatchParticipant, PlayerStats
from app.tests import NO_THROTTLE, make_club, make_user

from . import apple
from .models import StorePurchase

PRODUCT = 'com.padelup.neo.statsreset'


def tx(user=None, **extra):
    data = {'bundleId': 'com.padelup.neo', 'productId': PRODUCT, 'transactionId': '2000000111', 'originalTransactionId': '2000000111',
            'purchaseDate': 1764400000000, 'revocationDate': None, 'environment': 'Sandbox', 'type': 'Consumable',
            'appAccountToken': str(apple.account_token(user)) if user else None, 'quantity': 1}
    data.update(extra)
    return data


@override_settings(REST_FRAMEWORK=NO_THROTTLE, STATS_RESET_PRODUCT_ID=PRODUCT)
class StatsResetTests(TestCase):
    def setUp(self):
        self.api = APIClient()
        self.me = make_user('me')
        self.api.force_authenticate(self.me)
        self.club = make_club()
        stats, _ = PlayerStats.objects.get_or_create(user=self.me)
        stats.matches_played, stats.matches_won, stats.matches_lost, stats.total_hours = 12, 8, 4, 18.0
        stats.skill_progression = [{'skill_level': 3, 'date': '2026-01-01'}]
        stats.save()

    def match(self, when, winners=(), losers=()):
        m = Match.objects.create(title='M', club=self.club, organizer=self.me, date_time=when, max_players=4, is_public=True,
                                 status='completed')
        MatchParticipant.objects.create(match=m, user=self.me, status='confirmed')
        return m

    def reset(self, payload, jws='a.b.c'):
        with mock.patch('store.apple.verify_signed_transaction', return_value=payload):
            return self.api.post('/api/stats/reset/', {'signed_transaction': jws}, format='json')

    def test_offer_gives_product_and_account_token(self):
        r = self.api.get('/api/stats/reset/')
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.data['product_id'], PRODUCT)
        self.assertEqual(r.data['account_token'], str(apple.account_token(self.me)))
        self.assertEqual(r.data['resets_count'], 0)

    def test_login_required(self):
        self.assertIn(APIClient().post('/api/stats/reset/', {'signed_transaction': 'a.b.c'}, format='json').status_code, (401, 403))

    def test_reset_after_verified_purchase(self):
        old = self.match(timezone.now() - timedelta(days=3))
        old.winners.add(self.me)
        r = self.reset(tx(self.me))
        self.assertEqual(r.status_code, 200, r.data)
        self.assertTrue(r.data['reset'])
        s = r.data['stats']
        self.assertEqual((s['matches_played'], s['matches_won'], s['matches_lost'], s['total_hours']), (0, 0, 0, 0.0))
        self.assertEqual(s['win_rate'], 0.0)
        self.assertEqual(s['skill_progression'], [])
        self.assertEqual(s['resets_count'], 1)
        self.assertEqual(StorePurchase.objects.get().transaction_id, '2000000111')
        # Les matchs d'avant ne comptent plus, ceux d'après oui.
        new = self.match(timezone.now() + timedelta(minutes=5))
        new.mark_winners([self.me.id], [])
        # Nouvelle requête, comme dans l'app : le joueur est relu (pas l'objet gardé en mémoire par le test).
        self.api.force_authenticate(User.objects.get(pk=self.me.pk))
        s = self.api.get('/api/stats/').data
        stats = s.get('stats', s)
        self.assertEqual((stats['matches_played'], stats['matches_won']), (1, 1))

    def test_result_of_old_match_changed_after_reset_is_ignored(self):
        old = self.match(timezone.now() - timedelta(days=2))
        self.reset(tx(self.me))
        old.mark_winners([self.me.id], [])
        stats = PlayerStats.objects.get(user=self.me)
        self.assertEqual((stats.matches_played, stats.matches_won), (0, 0))

    def test_same_purchase_twice_is_applied_once(self):
        self.assertFalse(self.reset(tx(self.me)).data['already_applied'])
        stats = PlayerStats.objects.get(user=self.me)
        stats.matches_played = 5
        stats.save()
        r = self.reset(tx(self.me))
        self.assertEqual(r.status_code, 200)
        self.assertTrue(r.data['already_applied'])
        self.assertEqual(PlayerStats.objects.get(user=self.me).matches_played, 5)
        self.assertEqual(StorePurchase.objects.count(), 1)

    def test_purchase_cannot_serve_another_account(self):
        self.reset(tx(self.me))
        other = make_user('other')
        self.api.force_authenticate(other)
        self.assertEqual(self.reset(tx(None)).status_code, 409)

    def test_purchase_made_for_another_account_is_refused(self):
        other = make_user('other2')
        self.assertEqual(self.reset(tx(other)).status_code, 403)
        self.assertEqual(PlayerStats.objects.get(user=self.me).matches_played, 12)

    def test_wrong_product_refunded_or_invalid(self):
        self.assertEqual(self.reset(tx(self.me, productId='com.padelup.neo.other')).status_code, 400)
        self.assertEqual(self.reset(tx(self.me, revocationDate=1764400100000)).status_code, 400)
        with mock.patch('store.apple.verify_signed_transaction', side_effect=apple.PurchaseError('signature')):
            r = self.api.post('/api/stats/reset/', {'signed_transaction': 'x.y.z'}, format='json')
        self.assertEqual(r.status_code, 400)
        self.assertEqual(PlayerStats.objects.get(user=self.me).matches_played, 12)
        self.assertFalse(StorePurchase.objects.exists())


class AppleVerificationTests(TestCase):
    def jws(self, payload):
        import base64
        import json
        part = base64.urlsafe_b64encode(json.dumps(payload).encode()).decode().rstrip('=')
        return 'eyJhbGciOiJFUzI1NiJ9.' + part + '.sig'

    def test_garbage_is_refused(self):
        for bad in (None, '', 'abc', 'a.b'):
            with self.assertRaises(apple.PurchaseError):
                apple.verify_signed_transaction(bad)

    def test_other_app_is_refused(self):
        with self.assertRaises(apple.PurchaseError):
            apple.verify_signed_transaction(self.jws({'bundleId': 'com.example.other', 'environment': 'Sandbox'}))

    @override_settings(APPLE_APP_IDS={})
    def test_production_needs_app_id(self):
        with self.assertRaises(apple.PurchaseError):
            apple.verify_signed_transaction(self.jws({'bundleId': 'com.padelup.neo', 'environment': 'Production'}))

    @override_settings(APPLE_ALLOW_SANDBOX=False)
    def test_sandbox_can_be_refused(self):
        with self.assertRaises(apple.PurchaseError):
            apple.verify_signed_transaction(self.jws({'bundleId': 'com.padelup.neo', 'environment': 'Sandbox'}))

    def test_apple_root_certificate_is_embedded(self):
        import hashlib
        certs = apple._root_certificates()
        self.assertEqual(hashlib.sha256(certs[0]).hexdigest(), '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179')

    def test_forged_transaction_fails_against_real_apple_root(self):
        # Avec le vrai certificat racine d'Apple : une transaction fabriquée (signature bidon) est refusée.
        with self.assertRaises(apple.PurchaseError):
            apple.verify_signed_transaction(self.jws({'bundleId': 'com.padelup.neo', 'environment': 'Sandbox', 'productId': PRODUCT}))

    def test_forged_signature_is_refused(self):
        # Une transaction fabriquée (pas signée par Apple) : la bibliothèque d'Apple la rejette.
        with mock.patch('store.apple._root_certificates', return_value=[b'not-a-cert']):
            with self.assertRaises(apple.PurchaseError):
                apple.verify_signed_transaction(self.jws({'bundleId': 'com.padelup.neo', 'environment': 'Sandbox'}))
