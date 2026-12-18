# SocietyConnect — Deployment Guide

## 1. Prerequisites
- **Flutter SDK** (`>= 3.22` / Dart `>= 3.4`)
- **Android Studio** (Android SDK 35, JDK 17)
- **Xcode** (macOS only, for iOS IPA builds)
- **Supabase CLI** (`supabase`) & a free-tier Supabase project
- *(Optional)* **Firebase** project (`google-services.json` / `GoogleService-Info.plist`) for FCM push notifications
- *(Optional)* **Razorpay** or **Cashfree** merchant account for online UPI/NetBanking webhooks

## 2. Supabase Backend Setup
1. Link your Supabase project:
   ```bash
   supabase login
   supabase link --project-ref <your-project-ref>
   ```
2. Push schema, RLS policies, triggers, and RPCs:
   ```bash
   supabase db push
   ```
   *(For local/dev testing only, optionally load `supabase/seed/dev_seed.sql`.)*
3. Deploy Edge Functions:
   ```bash
   supabase functions deploy bulk-import
   supabase functions deploy create-payment-order
   supabase functions deploy payment-webhook --no-verify-jwt
   supabase functions deploy send-notification
   supabase functions deploy admin-manage-roles
   ```
4. Set Edge Function secrets (NEVER commit these):
   ```bash
   supabase secrets set RAZORPAY_KEY_ID=rzp_live_xxx RAZORPAY_KEY_SECRET=xxx RAZORPAY_WEBHOOK_SECRET=xxx
   supabase secrets set FCM_SERVER_KEY=xxx
   ```
5. Enable Auth Providers in Supabase Dashboard:
   - Email/Password (confirm email enabled)
   - Google OAuth (add redirect URL `io.societyconnect.app://login-callback`)
   - Phone SMS OTP (configure Twilio/MessageBird or Supabase SMS provider)
   - MFA (TOTP) recommended for Super Admin (`naik.aditya531@gmail.com`).

## 3. Flutter Mobile Build (Android & iOS)
1. Generate localization & install dependencies:
   ```bash
   flutter pub get
   flutter gen-l10n
   ```
2. Build Android Release AAB/APK:
   ```bash
   flutter build appbundle --release \
     --dart-define=SUPABASE_URL=https://<ref>.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=<anon-key> \
     --dart-define=PAYMENT_GATEWAY=razorpay \
     --dart-define=ENABLE_FCM=true
   ```
3. Build iOS Release IPA (on macOS):
   ```bash
   cd ios && pod install && cd ..
   flutter build ipa --release \
     --dart-define=SUPABASE_URL=https://<ref>.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=<anon-key>
   ```
