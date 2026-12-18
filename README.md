# SocietyConnect — Indian Housing Society Management Application

**SocietyConnect** is a full-stack, multi-tenant Housing Society Management System built with **Flutter (Android & iOS)** and **Supabase (PostgreSQL, Auth, Storage, Edge Functions)**, designed specifically for Indian housing societies (**INR ₹**, **Asia/Kolkata IST**, English + Hindi + Marathi localization support).

## Key Capabilities

1. **Six Server-Verified Roles**:
   - `super_admin` (Allowlist-protected for `naik.aditya531@gmail.com`)
   - `secretary` (Complete society management, member CRUD, bulk Excel/CSV import, billing, announcements)
   - `treasurer` (Double-entry accounting, Chart of Accounts, Journal Entries, Cashbook/Bankbook, Reconciliations, Vouchers, PDF/Excel reports)
   - `resident_owner` (Own flat dashboard, bills, PDF maintenance receipts, family members, complaints, visitor pre-approval, SOS)
   - `resident_tenant` (Tenancy dashboard, privacy-filtered owner info, configurable maintenance payment, **separate Rent Receipts PDF**)
   - `security_guard` (Gate visitor log, QR/OTP verification, delivery/cab/emergency entry, immutable shift attendance; zero access to financial or private member records)

2. **Database & Security**:
   - 50+ normalized PostgreSQL tables with UUID PKs, foreign keys, indexes, soft deletes, and `FORCE ROW LEVEL SECURITY` on every table.
   - Automatic audit logging (`audit_logs`), immutable posted financial records (reversals only), and balanced double-entry constraint triggers.
   - No `service_role` keys or hardcoded credentials in Flutter.

3. **Documents, Excel & Payments**:
   - Bulk XLSX/XLS/CSV import with template download, column mapping, Indian mobile/email/duplicate validation, failed-row CSV download, and Edge Function import.
   - Native PDF generation for Maintenance Receipts, separate Rent Receipts, and Financial Reports (`pdf`, `printing`, `share_plus`).
   - Pluggable Razorpay/Cashfree Edge Function order + HMAC-SHA256 webhook verification (never simulates fake payment success).

## Quick Start

1. Configure Supabase (`supabase/migrations/0001_core_schema.sql` through `0003_business_logic_rpcs.sql`).
2. Copy `.env.example` to `.env` (for local reference) and pass public defines at build/run time:
   ```bash
   flutter pub get
   flutter gen-l10n
   flutter run --dart-define=SUPABASE_URL=https://<ref>.supabase.co --dart-define=SUPABASE_ANON_KEY=<anon-key>
   ```
3. See [ARCHITECTURE.md](ARCHITECTURE.md), [DEPLOYMENT_GUIDE.md](DEPLOYMENT_GUIDE.md), [TESTING_REPORT.md](TESTING_REPORT.md), and [PROJECT_STATUS.md](PROJECT_STATUS.md).
