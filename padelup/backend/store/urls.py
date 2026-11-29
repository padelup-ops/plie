from django.urls import path

from .views import StatsResetView

urlpatterns = [
    path('stats/reset/', StatsResetView.as_view(), name='stats_reset'),
]
