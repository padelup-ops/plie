from django.urls import path

from .autobook import AppleNotificationsView, AutoBookingAccessView, AutoBookingSubscriptionView, AutoBookingUseView
from .views import StatsResetView

urlpatterns = [
    path('stats/reset/', StatsResetView.as_view(), name='stats_reset'),
    # PadelUp+ : réservation auto payante
    path('store/autobook/', AutoBookingAccessView.as_view(), name='autobook_access'),
    path('store/autobook/subscription/', AutoBookingSubscriptionView.as_view(), name='autobook_subscription'),
    path('store/autobook/use/', AutoBookingUseView.as_view(), name='autobook_use'),
    path('store/apple/notifications/', AppleNotificationsView.as_view(), name='apple_notifications'),
]
