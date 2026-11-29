from django.contrib import admin

from .models import StorePurchase


@admin.register(StorePurchase)
class StorePurchaseAdmin(admin.ModelAdmin):
    list_display = ('user', 'kind', 'product_id', 'environment', 'transaction_id', 'purchased_at', 'used_at')
    list_filter = ('kind', 'environment')
    search_fields = ('user__username', 'transaction_id', 'original_transaction_id')
    readonly_fields = [f.name for f in StorePurchase._meta.fields]
