# Credential Manager finds its Play services provider by reflection, so release shrinking must keep
# it (developer.android.com/identity/sign-in/credential-manager, "Add support for proguard").
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** {
  *;
}
