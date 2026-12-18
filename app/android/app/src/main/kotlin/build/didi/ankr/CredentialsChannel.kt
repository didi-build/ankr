// Android's account sheet for the Flutter side (lib/auth/credentials.dart, ADR 0029 decision 4).
// One method channel, three calls: a Google ID token, a passkey sign-in, and a new passkey. Errors
// come back as one of three codes the Dart side understands: "cancelled", "none" or "failed".

package build.didi.ankr

import android.app.Activity
import androidx.credentials.CreateCredentialResponse
import androidx.credentials.CreatePublicKeyCredentialRequest
import androidx.credentials.CreatePublicKeyCredentialResponse
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetPublicKeyCredentialOption
import androidx.credentials.PublicKeyCredential
import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import org.json.JSONObject

class CredentialsChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, NAME)
    private val manager = CredentialManager.create(activity)
    private val scope: CoroutineScope = MainScope()

    init {
        channel.setMethodCallHandler(this)
    }

    fun close() {
        channel.setMethodCallHandler(null)
        scope.cancel()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "googleIdToken" -> answer(result) {
                googleIdToken(call.argument<String>("clientId")!!, call.argument<String>("nonce")!!)
            }
            "getPasskey" -> answer(result) {
                getPasskey(call.argument<String>("requestJson")!!, call.argument<Boolean>("silent") ?: false)
            }
            "createPasskey" -> answer(result) {
                createPasskey(call.argument<String>("requestJson")!!)
            }
            else -> result.notImplemented()
        }
    }

    /** Runs [work] and reports its answer, or the matching error code, to Dart. */
    private fun answer(result: MethodChannel.Result, work: suspend () -> String) {
        scope.launch {
            try {
                result.success(work())
            } catch (error: GetCredentialCancellationException) {
                result.error("cancelled", error.message, null)
            } catch (error: CreateCredentialCancellationException) {
                result.error("cancelled", error.message, null)
            } catch (error: NoCredentialException) {
                result.error("none", error.message, null)
            } catch (error: GetCredentialException) {
                result.error("failed", "${error.type}: ${error.message}", null)
            } catch (error: CreateCredentialException) {
                result.error("failed", "${error.type}: ${error.message}", null)
            } catch (error: Exception) {
                result.error("failed", error.toString(), null)
            }
        }
    }

    /**
     * Google's "Sign in with Google" sheet for Ankr's web client id. Answers JSON with the ID token
     * and the account's photo address (some Workspace tokens carry no `picture` claim).
     */
    private suspend fun googleIdToken(clientId: String, nonce: String): String {
        val option = GetSignInWithGoogleOption.Builder(clientId).setNonce(nonce).build()
        val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
        val credential = manager.getCredential(activity, request).credential
        if (credential is CustomCredential &&
            credential.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL
        ) {
            val google = GoogleIdTokenCredential.createFrom(credential.data)
            return JSONObject()
                .put("idToken", google.idToken)
                .put("pictureUrl", google.profilePictureUri?.toString() ?: JSONObject.NULL)
                .toString()
        }
        throw IllegalStateException("unexpected credential ${credential.type}")
    }

    /** Signs the WebAuthn request with a passkey; [silent] shows nothing when none is ready. */
    private suspend fun getPasskey(requestJson: String, silent: Boolean): String {
        val request = GetCredentialRequest.Builder()
            .addCredentialOption(GetPublicKeyCredentialOption(requestJson))
            .setPreferImmediatelyAvailableCredentials(silent)
            .build()
        val credential = manager.getCredential(activity, request).credential
        if (credential is PublicKeyCredential) return credential.authenticationResponseJson
        throw IllegalStateException("unexpected credential ${credential.type}")
    }

    /** Makes a passkey for the WebAuthn creation options; answers the attestation JSON. */
    private suspend fun createPasskey(requestJson: String): String {
        val response: CreateCredentialResponse =
            manager.createCredential(activity, CreatePublicKeyCredentialRequest(requestJson))
        if (response is CreatePublicKeyCredentialResponse) return response.registrationResponseJson
        throw IllegalStateException("unexpected response ${response.type}")
    }

    companion object {
        const val NAME = "build.didi.ankr/credentials"
    }
}
