package com.kaamilpay.ussd.agent.ussd

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import androidx.core.net.toUri
import androidx.core.content.ContextCompat
import com.kaamilpay.ussd.agent.log.AgentLog

/**
 * Starts a USSD session with `ACTION_CALL` and the encoded code (`*712#` → `tel:*712%23`), on the phone's default
 * SIM for calls. No fallback to the dialler screen: that would need a person to press call.
 */
class UssdDialer(private val context: Context) {

    fun hasCallPermission(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.CALL_PHONE) == PackageManager.PERMISSION_GRANTED

    fun dial(code: String): Boolean {
        if (!hasCallPermission()) {
            AgentLog.warn(TAG, "Cannot dial: the phone-call permission is not granted")
            return false
        }
        val intent = Intent(Intent.ACTION_CALL, (TEL_SCHEME + Uri.encode(code)).toUri())
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            context.startActivity(intent)
            true
        } catch (exception: SecurityException) {
            AgentLog.warn(TAG, "Dial refused by the system: ${exception.javaClass.simpleName}")
            false
        } catch (exception: ActivityNotFoundException) {
            AgentLog.warn(TAG, "No app can place the USSD call")
            false
        }
    }

    private companion object {
        const val TAG = "UssdDialer"
        const val TEL_SCHEME = "tel:"
    }
}
