package com.example.drink_water_app

import com.alipay.sdk.app.PayTask
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "drink_798/alipay"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "pay" -> {
                    val orderInfo = call.argument<String>("orderInfo")
                    if (orderInfo.isNullOrBlank()) {
                        result.error("INVALID_ARGUMENT", "支付参数为空", null)
                        return@setMethodCallHandler
                    }
                    // PayTask 会阻塞网络请求，必须离开主线程；结果回到主线程。
                    Thread {
                        try {
                            val payResult = PayTask(this).payV2(orderInfo, true)
                            runOnUiThread { result.success(payResult) }
                        } catch (error: Throwable) {
                            runOnUiThread {
                                result.error(
                                    "ALIPAY_ERROR",
                                    error.message ?: "支付宝调用失败",
                                    null
                                )
                            }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }
}
