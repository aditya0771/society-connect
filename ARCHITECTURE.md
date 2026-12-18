# SocietyConnect — System Architecture

## 1. Overview
**SocietyConnect** is a production-grade, multi-tenant Indian Housing Society Management System targeting **Android** and **iOS** (with web-ready responsive architecture for future Super Admin web dashboard).

- **Country / Currency / Timezone**: India | INR (`₹`) | `Asia/Kolkata`
- **Localization**: English (`en`) primary, with full ARB/l10n scaffolding for Hindi (`hi`) and Marathi (`mr`).
- **Stack**:
  - **Frontend**: Flutter (Dart), Material 3 (Light & Dark), `flutter_riverpod`, `go_router`, `flutter_localizations`
  - **Backend**: Supabase (PostgreSQL 15+, PostgREST, Auth, Storage, Realtime, Edge Functions in Deno/TypeScript)
  - **Notifications**: Firebase Cloud Messaging (FCM) + Supabase `notifications` table
  - **Documents & Reporting**: `pdf`, `printing`, `excel`, `csv`, `share_plus`, `qr_flutter`, `mobile_scanner`
  - **Payments**: Pluggable Payment Gateway interface (Razorpay / Cashfree) verified exclusively via signed server-side webhooks + offline Cash/Cheque recording by Treasurer/authorized Secretary.

## 2. Clean Modular Folder Structure

```text
├── android/                        # Android Gradle & Manifest configuration
├── ios/                            # iOS Runner Info.plist & Podfile
├── lib/
│   ├── main.dart                   # App bootstrap (Supabase, optional FCM, Riverpod)
│   ├── app.dart                    # MaterialApp.router (Material 3 Light/Dark + l10n)
│   ├── core/
│   │   ├── config/                 # EnvConfig (--dart-define, zero hardcoded secrets)
│   │   ├── constants/              # AppRole, enums, Indian constants (INR, IST)
│   │   ├── errors/                 # Typed failures & Postgrest error mapper
│   │   ├── router/                 # GoRouter with role-based ShellRoutes & auth guards
│   │   ├── services/               # Supabase client, Biometric, FCM, PDF, Excel, Payment
│   │   ├── theme/                  # Material 3 color schemes, typography, spacing
│   │   ├── utils/                  # INR currency formatter, IST dates, validators
│   │   └── widgets/                # Reusable cards, states, confirm dialogs, badges
│   ├── l10n/                       # app_en.arb, app_hi.arb, app_mr.arb
│   └── features/
│       ├── auth/                   # Email, Phone OTP, Google OAuth, Forgot PW, Biometric
│       ├── super_admin/            # Cross-society control, allowlist, role mgmt, audit logs
│       ├── secretary/              # Society KPIs, members, bulk Excel/CSV import, society setup
│       ├── treasurer/              # Accounting, Cash/Bankbook, Ledger, Reconciliations, Reports
│       ├── owner/                  # Flat dashboard, bills, family members, complaints, visitors
│       ├── tenant/                 # Tenancy dashboard, separate rent records & rent receipt PDFs
│       ├── guard/                  # Visitor gate entry/exit, QR/OTP verify, immutable attendance
│       ├── maintenance/            # Billing heads, flat bills, late fees, payment & receipts
│       ├── accounting/             # Double-entry journal engine, vouchers, statements
│       ├── visitors/               # Pre-approval, QR pass, delivery/cab/emergency logs
│       ├── complaints/             # Ticket lifecycle, photo uploads, assignment, resolution
│       ├── announcements/          # Scheduled/urgent notices, PDF/image attachments, read tracking
│       ├── documents/              # Role-restricted society repository
│       ├── parking/                # 2W/4W/visitor slots, allocation, transfers
│       ├── notifications/          # In-app notification center & preferences
│       └── community/              # Events, AGM, Polls/Voting, SOS, Lost&Found, Tankers, Assets
├── supabase/
│   ├── config.toml                 # Local Supabase CLI config
│   ├── migrations/                 # Sequential SQL migrations (schema, RLS, triggers, RPCs)
│   ├── seed/                       # Development-only sample seed data
│   ├── functions/                  # Deno Edge Functions (webhooks, bulk-import, FCM, roles)
│   └── tests/                      # pgTAP / SQL RLS isolation & workflow tests
└── test/                           # Flutter unit, widget, and integration tests
```

## 3. Security & Zero-Trust Authorization Architecture

1. **Zero Client Role Trust**:
   - The Flutter client NEVER dictates or overrides user roles.
   - Roles are stored in `public.user_roles` (`resident_owner`, `resident_tenant`, `secretary`, `treasurer`, `security_guard`, `super_admin`) and resolved server-side via `SECURITY DEFINER` PostgreSQL helper functions (`auth_is_super_admin()`, `auth_has_society_role(...)`, `auth_user_flat_ids()`).
   - No `service_role` key ever exists in Flutter code or `.env` bundled into mobile assets.
2. **Super Admin Allowlist (`naik.aditya531@gmail.com`)**:
   - Seeded in `public.admin_allowlist` via trusted migration (`0002_rls_and_security.sql`).
   - Database trigger on `auth.users` / `public.users` automatically grants `super_admin` ONLY if `LOWER(email) = LOWER(allowlisted_email)` AND `email_confirmed_at IS NOT NULL`.
   - RLS & triggers prevent any non-super-admin from inserting/updating `super_admin` roles or modifying `admin_allowlist`.
   - MFA check helper (`auth_aal_level()`) enforces AAL2 awareness for sensitive Super Admin operations when MFA is enrolled.
3. **Society & Flat Data Isolation (RLS)**:
   - Every table has `ENABLE ROW LEVEL SECURITY` and `FORCE ROW LEVEL SECURITY`.
   - **Owners**: Only own profile, own flat(s), own family members, own maintenance bills/payments/receipts, own visitors/complaints, and society-wide permitted announcements/documents/events/polls.
   - **Tenants**: Only own profile, active/past tenancy record, privacy-filtered landlord name/contact policy, own rent records & rent receipts, own complaints/visitors, and maintenance payment access ONLY when `tenancy_records.can_pay_maintenance` / society setting permits.
   - **Security Guards**: Visitor management & own shift attendance ONLY. Zero SELECT access to `payments`, `maintenance_bills`, `expenses`, `journal_entries`, `rent_records`, `owner_details` financial/private fields. Cannot UPDATE/DELETE submitted `attendance` records.
   - **Treasurer**: Full read/write over society accounting, ledger, vouchers, reconciliations, and payment recording; cannot silently delete financial entries (enforced via `BEFORE DELETE` trigger blocking hard deletes on posted financial records).
   - **Secretary**: Full management of assigned society (flats, members, bulk import, maintenance billing, announcements, complaints, vendors, employees, visitor policies).
   - **Super Admin**: Full audited access across all societies.

## 4. Role Permission Matrix

| Module / Capability | Super Admin | Secretary | Treasurer | Owner | Tenant | Security Guard |
|---|:---:|:---:|:---:|:---:|:---:|:---:|
| Societies & System Settings | RW | R (Own) | R (Own) | - | - | - |
| Role Assignment & Allowlist | RW | R/W (Non-Admin in Society) | - | - | - | - |
| Flats, Buildings, Wings, Parking | RW | RW | R | R (Own) | R (Own) | - |
| Owners, Tenants, Family Members | RW | RW | R (Limited) | R/W (Own Family) | R (Own) | - |
| Bulk Excel/CSV Import | RW | RW | - | - | - | - |
| Maintenance Bill Generation | RW | RW | R | - | - | - |
| Maintenance Payment (Online/Offline) | RW | R/W (Offline if auth) | RW (Cash/Cheque/Reconcile) | Pay Own | Pay if Permitted | - |
| Double-Entry Accounting & Vouchers | RW | R | RW (No silent delete) | - | - | - |
| Rent Records & Rent Receipts | RW | R | R | RW (Own Tenant) | R / Download PDF | - |
| Visitor Entry/Exit & Verification | RW | RW | - | Pre-approve/Approve Own | Pre-approve/Approve Own | RW (Gate) |
| Guard Attendance | RW | R | - | - | - | Insert/Read Own (Immutable) |
| Complaints | RW | RW (Assign/Resolve) | R | RW (Own) | RW (Own) | - |
| Announcements & Polls | RW | RW | R | R / Vote | R / Vote | R (Notices) |
| Audit Logs | R | R (Own Society) | R (Financial) | - | - | - |

## 5. Accounting & Payment Integrity
- **Double-Entry Engine**: Every posted financial event (`payments`, `expenses`, `income_entries`, adjustments/reversals) creates a balanced `journal_entries` header (`SUM(debit) = SUM(credit)`) enforced by a `CONSTRAINT TRIGGER` (`trg_check_balanced_journal`).
- **Immutability**: Posted `journal_entries`, `payments`, `receipts`, and `rent_receipts` cannot be deleted or mutated silently; corrections use reversal journal entries (`reverses_entry_id`) logged in `audit_logs`.
- **Separate Rent vs Maintenance**: `rent_records` & `rent_receipts` are completely decoupled from `maintenance_bills` & `receipts`. Paying maintenance never generates a rent receipt.
- **Payment Gateway Safety**: Online payments require valid Edge Function order creation + signed webhook verification (`payment_webhooks`). No client-side payment success simulation exists.
