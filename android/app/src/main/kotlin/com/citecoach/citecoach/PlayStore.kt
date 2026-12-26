package com.citecoach.citecoach

import android.app.Activity
import android.util.Base64
import com.android.billingclient.api.*
import com.android.billingclient.api.BillingClient.BillingResponseCode as Code
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.KeyFactory
import java.security.Signature
import java.security.spec.X509EncodedKeySpec

/** One permanent entitlement. This product must never be consumed. */
class PlayStore(private val activity: Activity, messenger: BinaryMessenger) {
    private val id = "thinkly_pro_lifetime"
    private val channel = MethodChannel(messenger, "thinkly/pro")
    private val key = activity.getString(R.string.thinkly_play_key)
    private var active = false
    private var connecting = false
    private var closed = false
    private var checkingOut = false
    private var revision = 0
    private val client = BillingClient.newBuilder(activity)
        .enableAutoServiceReconnection()
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .setListener { result, _ ->
            activity.runOnUiThread {
                checkingOut = false
                if (!closed) when(result.responseCode) {
                    Code.OK, Code.ITEM_ALREADY_OWNED -> refresh()
                    Code.USER_CANCELED -> notice("Purchase cancelled.")
                    else -> notice("Purchase incomplete. Restore purchase to check access.")
                }
            }
        }.build()

    init {
        channel.setMethodCallHandler { call, reply ->
            when(call.method) {
                "refresh", "restore" -> { active = true; refresh() }
                "buy" -> {
                    val price = call.arguments as? String
                    if (!checkingOut && client.isReady && !price.isNullOrBlank()) {
                        checkingOut = true
                        product(price)
                    } else if (!checkingOut) refresh()
                }
                else -> { reply.notImplemented(); return@setMethodCallHandler }
            }
            reply.success(null)
        }
    }
    private fun notice(message: String) = channel.invokeMethod("notice", message)
    fun resume() { if (active && !closed) refresh() }
    fun close() {
        closed = true
        channel.setMethodCallHandler(null)
        client.endConnection()
    }
    private fun refresh() {
        if (closed || connecting) return
        if (key == "unconfigured") {
            notice("Purchases are not configured in this build.")
            return
        }
        if (!client.isReady) {
            connecting = true
            client.startConnection(object : BillingClientStateListener {
                override fun onBillingSetupFinished(result: BillingResult) {
                    connecting = false
                    if (closed) return
                    if (result.responseCode == Code.OK && client.isReady) refresh()
                    else notice("Google Play is unavailable. Try again later.")
                }
                override fun onBillingServiceDisconnected() { connecting = false }
            })
            return
        }
        val current = ++revision
        product(null)
        val params = QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build()
        client.queryPurchasesAsync(params) { result, list ->
            activity.runOnUiThread {
                if (closed || current != revision) return@runOnUiThread
                if (result.responseCode != Code.OK) {
                    notice("Could not check purchases. Your saved access is unchanged.")
                    return@runOnUiThread
                }
                val matches = list.filter { id in it.products }
                val purchase = matches.firstOrNull { it.purchaseState == Purchase.PurchaseState.PURCHASED }
                when {
                    purchase != null && valid(purchase) -> deliver(purchase)
                    purchase != null -> notice("Could not verify this purchase. Retry restore.")
                    matches.any { it.purchaseState == Purchase.PurchaseState.PENDING } -> channel.invokeMethod("pending",true)
                    matches.isEmpty() -> channel.invokeMethod("ownership",false)
                    else -> notice("Purchase still being checked.")
                }
            }
        }
    }
    private fun valid(p: Purchase): Boolean = runCatching {
        val publicKey = KeyFactory.getInstance("RSA").generatePublic(
            X509EncodedKeySpec(Base64.decode(key, Base64.DEFAULT)))
        p.packageName == activity.packageName && p.purchaseToken.isNotBlank() &&
            Signature.getInstance("SHA1withRSA").run {
                initVerify(publicKey)
                update(p.originalJson.toByteArray(Charsets.UTF_8))
                verify(Base64.decode(p.signature, Base64.DEFAULT))
            }
    }.getOrDefault(false)
    private fun deliver(p: Purchase) {
        channel.invokeMethod("ownership",true,object: MethodChannel.Result {
            override fun success(result: Any?) {
                if (result != true || p.isAcknowledged || closed) return
                val params = AcknowledgePurchaseParams.newBuilder().setPurchaseToken(p.purchaseToken).build()
                client.acknowledgePurchase(params) { ack ->
                    if (ack.responseCode != Code.OK) activity.runOnUiThread {
                        if (!closed) notice("Reconnect and restore to finish confirming your purchase.")
                    }
                }
            }
            override fun error(code: String, message: String?, details: Any?) = Unit
            override fun notImplemented() = Unit
        })
    }
    private fun product(expected: String?) {
        val item = QueryProductDetailsParams.Product.newBuilder()
            .setProductId(id).setProductType(BillingClient.ProductType.INAPP).build()
        val params = QueryProductDetailsParams.newBuilder().setProductList(listOf(item)).build()
        client.queryProductDetailsAsync(params) { result, response ->
            activity.runOnUiThread {
                if (closed) return@runOnUiThread
                val details = response.productDetailsList.firstOrNull { it.productId == id }
                val offer = details?.oneTimePurchaseOfferDetailsList?.firstOrNull()
                    ?: details?.oneTimePurchaseOfferDetails
                if (result.responseCode != Code.OK || details == null || offer == null) {
                    if (expected != null) checkingOut = false
                    channel.invokeMethod("price",null)
                    return@runOnUiThread
                }
                channel.invokeMethod("price",offer.formattedPrice)
                if (expected == null) return@runOnUiThread
                if (offer.formattedPrice != expected || activity.isFinishing) {
                    checkingOut = false
                    notice("Review the current price and try again.")
                    return@runOnUiThread
                }
                val line = BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(details)
                offer.offerToken?.takeIf { it.isNotEmpty() }?.let { line.setOfferToken(it) }
                val flow = BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(line.build())).build()
                val launched = client.launchBillingFlow(activity,flow)
                if (launched.responseCode != Code.OK) {
                    checkingOut = false
                    if (launched.responseCode == Code.ITEM_ALREADY_OWNED) refresh()
                    else notice("Could not open checkout. Try again.")
                }
            }
        }
    }
}
