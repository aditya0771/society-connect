# SocietyConnect — Testing Report

**Date**: 2026-12-18

## 1. Environment Status & Execution Honesty Notice
During implementation in this Windows workspace:
- **Installed tools**: `git` (`2.54.0`), `node`, `npm`, `python`.
- **Not installed in this environment**: `flutter`, `dart`, `supabase`, `psql`, `docker`.

Because `flutter`, `dart`, `supabase`, and `psql` are not installed on this machine, **live compilation (`flutter analyze`, `flutter test`, `flutter build`) and live PostgreSQL RLS execution (`supabase db push` / `psql`) have NOT yet been executed in this session**. Do not treat unexecuted tests as passing until run on a machine with Flutter SDK and Supabase/PostgreSQL installed.

## 2. Test Suites Authored & Ready to Run

### A. PostgreSQL RLS & Business Logic Tests (`supabase/tests/rls_and_workflow_tests.sql`)
Covers:
1. Super Admin allowlist verification (`naik.aditya531@gmail.com`).
2. Verification that every table in `public` has `ENABLE ROW LEVEL SECURITY` and `FORCE ROW LEVEL SECURITY`.
3. Privilege escalation prevention (normal authenticated user blocked from assigning `super_admin`).
4. Automatic `super_admin` assignment strictly for allowlisted verified email.
5. Financial deletion protection triggers (`trg_payments_no_delete`).

Run command:
```bash
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/rls_and_workflow_tests.sql
```

### B. Flutter Automated Tests (`test/`)
- `test/unit/validators_and_excel_test.dart`: Tests INR formatting, Indian mobile/pincode/email validators, XLSX template generation across all 8 import types, CSV parsing, row-wise validation errors, and failed-row CSV report output.
- `test/unit/pdf_and_payment_service_test.dart`: Tests Maintenance Receipt PDF byte generation, separate Rent Receipt PDF byte generation, and verification that `PaymentService` refuses to simulate payments when unconfigured (`GATEWAY_NOT_CONFIGURED`).
- `test/widget/login_and_dashboard_test.dart`: Widget test verifying `LoginScreen` Email/Gmail, Mobile OTP, and Google OAuth UI flows.
- `test/integration/role_routing_test.dart`: Verifies all 6 server-resolved roles, Super Admin allowlist constant, and multi-role switching.

Run command (once Flutter SDK is installed):
```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
```
