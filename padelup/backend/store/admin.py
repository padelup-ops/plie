from django.contrib import admin

from .models import AutoBookingUse, StorePurchase, StoreSubscription


@admin.register(StorePurchase)
class StorePurchaseAdmin(admin.ModelAdmin):
    list_display = ('user', 'kind', 'product_id', 'environment', 'transaction_id', 'purchased_at', 'used_at')
    list_filter = ('kind', 'environment')
    search_fields = ('user__username', 'transaction_id', 'original_transaction_id')
    readonly_fields = [f.name for f in StorePurchase._meta.fields]


@admin.register(StoreSubscription)
class StoreSubscriptionAdmin(admin.ModelAdmin):
    list_display = ('user', 'product_id', 'environment', 'expires_at', 'revoked_at', 'updated_at')
    list_filter = ('product_id', 'environment')
    search_fields = ('user__username', 'original_transaction_id')
    readonly_fields = [f.name for f in StoreSubscription._meta.fields]


@admin.register(AutoBookingUse)
class AutoBookingUseAdmin(admin.ModelAdmin):
    list_display = ('user', 'club_name', 'provider', 'start', 'free', 'created_at')
    list_filter = ('free', 'provider')
    search_fields = ('user__username', 'club_name')
