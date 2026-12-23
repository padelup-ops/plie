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
@override_settings(PADELUP_PLUS=True)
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


@override_settings(PADELUP_PLUS=True)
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


# --- PadelUp+ : réservation auto payante ------------------------------------------------------------------------------

from .models import AutoBookingUse, StoreSubscription  # noqa: E402

TEST_BUNDLE = 'com.padelup.padelup-test'
MONTHLY, YEARLY = 'padelup.test.plus.mensuel', 'padelup.test.plus.annuel'
PRODUCTS = {TEST_BUNDLE: [MONTHLY, YEARLY]}


def sub_tx(user=None, days=30, **extra):
    now_ms = int(timezone.now().timestamp() * 1000)
    data = {'bundleId': TEST_BUNDLE, 'productId': MONTHLY, 'transactionId': '3000000001', 'originalTransactionId': '3000000001',
            'purchaseDate': now_ms, 'expiresDate': now_ms + days * 86400000, 'revocationDate': None, 'environment': 'Sandbox',
            'type': 'Auto-Renewable Subscription', 'appAccountToken': str(apple.account_token(user)) if user else None,
            'quantity': 1}
    data.update(extra)
    return data


@override_settings(REST_FRAMEWORK=NO_THROTTLE, AUTOBOOK_PRODUCTS=PRODUCTS, AUTOBOOK_FREE=3)
@override_settings(PADELUP_PLUS=True)
class AutoBookingPaywallTests(TestCase):
    def setUp(self):
        self.api = APIClient()
        self.me = make_user('me')
        self.api.force_authenticate(self.me)

    def use(self, key):
        return self.api.post('/api/store/autobook/use/', {'key': key, 'club': 'Padel Club', 'provider': 'Playtomic',
                                                          'start': '2026-12-10T18:00:00Z'}, format='json')

    def test_three_free_then_payment_required(self):
        r = self.api.get(f'/api/store/autobook/?bundle={TEST_BUNDLE}')
        self.assertEqual(r.status_code, 200)
        self.assertEqual((r.data['free_left'], r.data['can_autobook'], r.data['subscribed']), (3, True, False))
        self.assertEqual(r.data['products'], [MONTHLY, YEARLY])
        self.assertEqual(r.data['account_token'], str(apple.account_token(self.me)))
        for i in range(3):
            self.assertEqual(self.use(f'r1:{i}').status_code, 200)
        # La même réservation renvoyée (réseau coupé, nouvel essai) n'est pas comptée deux fois.
        r = self.use('r1:2')
        self.assertEqual((r.status_code, r.data['counted'], r.data['free_left']), (200, False, 0))
        r = self.use('r1:3')
        self.assertEqual(r.status_code, 402)
        self.assertFalse(r.data['can_autobook'])
        self.assertEqual(AutoBookingUse.objects.filter(user=self.me).count(), 3)
        # Un autre joueur a ses propres réservations offertes.
        other = APIClient()
        other.force_authenticate(make_user('other'))
        self.assertEqual(other.get('/api/store/autobook/').data['free_left'], 3)

    def test_subscription_unlocks_and_is_tied_to_one_account(self):
        for i in range(3):
            self.use(f'k{i}')
        with mock.patch('store.apple.verify_signed_transaction', return_value=sub_tx(self.me)):
            r = self.api.post('/api/store/autobook/subscription/', {'signed_transactions': ['a.b.c'], 'bundle': TEST_BUNDLE},
                              format='json')
        self.assertEqual(r.status_code, 200, r.data)
        self.assertTrue(r.data['subscribed'])
        self.assertEqual(r.data['plan'], MONTHLY)
        r = self.use('k3')
        self.assertEqual(r.status_code, 200)
        self.assertFalse(AutoBookingUse.objects.get(key='k3').free)
        # Acheté avec un autre compte PadelUp (identifiant d'achat différent) : refusé.
        other_user = make_user('other')
        other = APIClient()
        other.force_authenticate(other_user)
        with mock.patch('store.apple.verify_signed_transaction', return_value=sub_tx(self.me)):
            r = other.post('/api/store/autobook/subscription/', {'signed_transactions': ['a.b.c']}, format='json')
        self.assertEqual(r.status_code, 400)
        # Même abonnement Apple sans identifiant d'achat, déjà lié à un autre compte : refusé aussi.
        with mock.patch('store.apple.verify_signed_transaction', return_value=sub_tx(None)):
            r = other.post('/api/store/autobook/subscription/', {'signed_transactions': ['a.b.c']}, format='json')
        self.assertEqual(r.status_code, 400)
        self.assertIn('autre compte', r.data['error'])
        self.assertEqual(StoreSubscription.objects.get().user, self.me)

    def test_other_products_and_expired_or_refunded(self):
        with mock.patch('store.apple.verify_signed_transaction', return_value=sub_tx(self.me, productId='autre.produit')):
            r = self.api.post('/api/store/autobook/subscription/', {'signed_transactions': ['a.b.c']}, format='json')
        self.assertFalse(r.data['subscribed'])
        self.assertEqual(StoreSubscription.objects.count(), 0)
        with mock.patch('store.apple.verify_signed_transaction', return_value=sub_tx(self.me, days=-1)):
            r = self.api.post('/api/store/autobook/subscription/', {'signed_transactions': ['a.b.c']}, format='json')
        self.assertFalse(r.data['subscribed'])
        with mock.patch('store.apple.verify_signed_transaction', side_effect=apple.PurchaseError('Signature invalide')):
            r = self.api.post('/api/store/autobook/subscription/', {'signed_transactions': ['a.b.c']}, format='json')
        self.assertEqual(r.status_code, 400)
        self.assertEqual(r.data['error'], 'Signature invalide')

    def test_apple_notifications_renew_and_refund(self):
        with mock.patch('store.apple.verify_signed_transaction', return_value=sub_tx(self.me, productId=YEARLY, days=2)):
            self.api.post('/api/store/autobook/subscription/', {'signed_transactions': ['a.b.c']}, format='json')
        sub = StoreSubscription.objects.get()
        anon = APIClient()
        renewed = sub_tx(None, productId=YEARLY, days=367, transactionId='3000000002')
        with mock.patch('store.apple.verify_notification', return_value=('DID_RENEW', None, renewed)):
            r = anon.post('/api/store/apple/notifications/', {'signedPayload': 'x.y.z'}, format='json')
        self.assertEqual(r.status_code, 200)
        sub.refresh_from_db()
        self.assertGreater(sub.expires_at, timezone.now() + timedelta(days=360))
        self.assertEqual(sub.last_transaction_id, '3000000002')
        # Une transaction plus ancienne arrivée en retard ne raccourcit pas l'abonnement.
        with mock.patch('store.apple.verify_notification', return_value=('DID_RENEW', None, sub_tx(None, productId=YEARLY, days=2))):
            anon.post('/api/store/apple/notifications/', {'signedPayload': 'x.y.z'}, format='json')
        sub.refresh_from_db()
        self.assertGreater(sub.expires_at, timezone.now() + timedelta(days=360))
        with mock.patch('store.apple.verify_notification', return_value=('REFUND', None, renewed)):
            anon.post('/api/store/apple/notifications/', {'signedPayload': 'x.y.z'}, format='json')
        sub.refresh_from_db()
        self.assertIsNotNone(sub.revoked_at)
        self.assertFalse(self.api.get('/api/store/autobook/').data['subscribed'])
        # Abonnement inconnu : rien n'est créé. Signature refusée : 400.
        with mock.patch('store.apple.verify_notification', return_value=('SUBSCRIBED', None, sub_tx(None, originalTransactionId='9'))):
            anon.post('/api/store/apple/notifications/', {'signedPayload': 'x.y.z'}, format='json')
        self.assertEqual(StoreSubscription.objects.count(), 1)
        with mock.patch('store.apple.verify_notification', side_effect=apple.PurchaseError('non')):
            self.assertEqual(anon.post('/api/store/apple/notifications/', {'signedPayload': 'x'}, format='json').status_code, 400)

    def test_login_required(self):
        anon = APIClient()
        self.assertEqual(anon.get('/api/store/autobook/').status_code, 401)
        self.assertEqual(anon.post('/api/store/autobook/use/', {'key': 'a'}, format='json').status_code, 401)
