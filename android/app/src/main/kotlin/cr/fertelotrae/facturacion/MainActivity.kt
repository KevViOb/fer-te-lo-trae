package cr.fertelotrae.facturacion

import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "cr.fertelotrae.facturacion/capturas",
        ).setMethodCallHandler { llamada, respuesta ->
            when (llamada.method) {
                "bloquear" -> {
                    window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    respuesta.success(null)
                }
                "permitir" -> {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    respuesta.success(null)
                }
                else -> respuesta.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "cr.fertelotrae.facturacion/pantalla",
        ).setMethodCallHandler { llamada, respuesta ->
            when (llamada.method) {
                "mantener" -> {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    respuesta.success(null)
                }
                "soltar" -> {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    respuesta.success(null)
                }
                else -> respuesta.notImplemented()
            }
        }
    }
}
