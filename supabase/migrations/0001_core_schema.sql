-- =============================================================================
-- SocietyConnect - 0001 Core PostgreSQL Schema
-- Country: India | Currency: INR (₹) | Timezone: Asia/Kolkata
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Set database default timezone context helper
ALTER DATABASE postgres SET timezone TO 'Asia/Kolkata';

-- =============================================================================
-- ENUMS
-- =============================================================================
CREATE TYPE app_role AS ENUM (
  'resident_owner',
  'resident_tenant',
  'secretary',
  'treasurer',
  'security_guard',
  'super_admin'
);

CREATE TYPE flat_occupancy_status AS ENUM (
  'vacant',
  'owner_occupied',
  'tenant_occupied',
  'under_renovation'
);

CREATE TYPE parking_vehicle_type AS ENUM (
  'two_wheeler',
  'four_wheeler',
  'visitor',
  'ev_charging'
);

CREATE TYPE bill_status AS ENUM (
  'draft',
  'pending',
  'partially_paid',
  'paid',
  'overdue',
  'cancelled'
);

CREATE TYPE payment_method AS ENUM (
  'upi',
  'net_banking',
  'cash',
  'cheque',
  'card',
  'bank_transfer'
);

CREATE TYPE payment_status AS ENUM (
  'initiated',
  'pending_verification',
  'captured',
  'failed',
  'bounced',
  'refunded',
  'reversed'
);

CREATE TYPE account_type AS ENUM (
  'asset',
  'liability',
  'equity',
  'income',
  'expense'
);

CREATE TYPE visitor_type AS ENUM (
  'guest',
  'delivery',
  'cab',
  'domestic_help',
  'vendor',
  'emergency'
);

CREATE TYPE visitor_approval_status AS ENUM (
  'pre_approved',
  'pending',
  'approved',
  'rejected',
  'checked_in',
  'checked_out',
  'expired'
);

CREATE TYPE complaint_category AS ENUM (
  'plumbing',
  'electricity',
  'lift',
  'security',
  'housekeeping',
  'parking',
  'water',
  'noise',
  'repairs',
  'other'
);

CREATE TYPE complaint_priority AS ENUM (
  'low',
  'medium',
  'high',
  'critical'
);

CREATE TYPE complaint_status AS ENUM (
  'submitted',
  'acknowledged',
  'assigned',
  'in_progress',
  'resolved',
  'closed',
  'reopened'
);

CREATE TYPE announcement_category AS ENUM (
  'agm',
  'society_meeting',
  'festival',
  'water_supply',
  'electricity_shutdown',
  'repairs',
  'emergency',
  'society_rules',
  'important_notice'
);

CREATE TYPE document_category AS ENUM (
  'society_registration',
  'bylaws',
  'agm_minutes',
  'audit_reports',
  'financial_statements',
  'society_rules',
  'insurance',
  'vendor_agreements',
  'maintenance_contracts',
  'circulars'
);

CREATE TYPE import_entity_type AS ENUM (
  'owners',
  'tenants',
  'secretaries',
  'treasurers',
  'security_guards',
  'flats',
  'parking',
  'maintenance'
);

CREATE TYPE import_job_status AS ENUM (
  'pending',
  'validating',
  'validated_with_errors',
  'ready',
  'importing',
  'completed',
  'failed',
  'rolled_back'
);

-- =============================================================================
-- UPDATED_AT TRIGGER HELPER
-- =============================================================================
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

-- =============================================================================
-- 1. SOCIETIES, BUILDINGS, WINGS, FLATS
-- =============================================================================
CREATE TABLE public.societies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  registration_number TEXT NOT NULL UNIQUE,
  address_line1 TEXT NOT NULL,
  address_line2 TEXT,
  city TEXT NOT NULL,
  state TEXT NOT NULL DEFAULT 'Maharashtra',
  pincode TEXT NOT NULL CHECK (pincode ~ '^[1-9][0-9]{5}$'),
  country TEXT NOT NULL DEFAULT 'India',
  currency TEXT NOT NULL DEFAULT 'INR',
  timezone TEXT NOT NULL DEFAULT 'Asia/Kolkata',
  gstin TEXT,
  pan_number TEXT,
  contact_email TEXT,
  contact_phone TEXT,
  logo_url TEXT,
  maintenance_due_day INTEGER NOT NULL DEFAULT 10 CHECK (maintenance_due_day BETWEEN 1 AND 28),
  late_fee_type TEXT NOT NULL DEFAULT 'fixed' CHECK (late_fee_type IN ('fixed', 'percentage')),
  late_fee_value NUMERIC(12,2) NOT NULL DEFAULT 100.00 CHECK (late_fee_value >= 0),
  tenant_can_pay_maintenance_default BOOLEAN NOT NULL DEFAULT FALSE,
  require_guard_selfie BOOLEAN NOT NULL DEFAULT FALSE,
  require_guard_gps BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE public.buildings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  code TEXT NOT NULL,
  total_floors INTEGER NOT NULL DEFAULT 1 CHECK (total_floors >= 1),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (society_id, code)
);

CREATE TABLE public.wings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  building_id UUID NOT NULL REFERENCES public.buildings(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  code TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (building_id, code)
);

CREATE TABLE public.flats (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  building_id UUID NOT NULL REFERENCES public.buildings(id) ON DELETE CASCADE,
  wing_id UUID REFERENCES public.wings(id) ON DELETE SET NULL,
  flat_number TEXT NOT NULL,
  floor_number INTEGER NOT NULL DEFAULT 0,
  bhk_type TEXT NOT NULL DEFAULT '2BHK',
  carpet_area_sqft NUMERIC(10,2) CHECK (carpet_area_sqft IS NULL OR carpet_area_sqft > 0),
  super_builtup_sqft NUMERIC(10,2) CHECK (super_builtup_sqft IS NULL OR super_builtup_sqft > 0),
  occupancy_status flat_occupancy_status NOT NULL DEFAULT 'vacant',
  intercom_extension TEXT,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (society_id, building_id, wing_id, flat_number)
);

-- =============================================================================
-- 2. USERS, ROLES, ALLOWLIST
-- =============================================================================
CREATE TABLE public.users (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL,
  email TEXT UNIQUE,
  phone TEXT UNIQUE,
  avatar_url TEXT,
  preferred_language TEXT NOT NULL DEFAULT 'en' CHECK (preferred_language IN ('en', 'hi', 'mr')),
  biometric_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  fcm_tokens TEXT[] NOT NULL DEFAULT '{}',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  last_login_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE public.admin_allowlist (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email TEXT NOT NULL UNIQUE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.user_roles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  society_id UUID REFERENCES public.societies(id) ON DELETE CASCADE,
  role app_role NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  granted_by UUID REFERENCES public.users(id) ON DELETE SET NULL,
  granted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  revoked_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT chk_super_admin_society CHECK (
    (role = 'super_admin' AND society_id IS NULL) OR
    (role <> 'super_admin' AND society_id IS NOT NULL)
  )
);

CREATE UNIQUE INDEX uq_user_roles_active
  ON public.user_roles (user_id, COALESCE(society_id, '00000000-0000-0000-0000-000000000000'::uuid), role)
  WHERE is_active = TRUE;

-- =============================================================================
-- 3. OWNERS, TENANTS, FAMILY MEMBERS, TENANCY RECORDS
-- =============================================================================
CREATE TABLE public.owner_details (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  flat_id UUID NOT NULL REFERENCES public.flats(id) ON DELETE CASCADE,
  ownership_percentage NUMERIC(5,2) NOT NULL DEFAULT 100.00 CHECK (ownership_percentage > 0 AND ownership_percentage <= 100),
  is_primary_owner BOOLEAN NOT NULL DEFAULT TRUE,
  possession_date DATE,
  ownership_start_date DATE NOT NULL DEFAULT CURRENT_DATE,
  ownership_end_date DATE,
  share_certificate_no TEXT,
  emergency_contact_name TEXT,
  emergency_contact_phone TEXT,
  hide_phone_from_tenant BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE public.tenant_details (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  permanent_address TEXT,
  id_proof_type TEXT,
  id_proof_masked TEXT,
  police_verification_status TEXT NOT NULL DEFAULT 'pending' CHECK (police_verification_status IN ('pending', 'submitted', 'verified', 'rejected')),
  employer_name TEXT,
  emergency_contact_name TEXT,
  emergency_contact_phone TEXT,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (society_id, user_id)
);

CREATE TABLE public.tenancy_records (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  flat_id UUID NOT NULL REFERENCES public.flats(id) ON DELETE CASCADE,
  owner_id UUID NOT NULL REFERENCES public.owner_details(id) ON DELETE RESTRICT,
  tenant_id UUID NOT NULL REFERENCES public.tenant_details(id) ON DELETE RESTRICT,
  lease_start_date DATE NOT NULL,
  lease_end_date DATE,
  monthly_rent NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (monthly_rent >= 0),
  security_deposit NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (security_deposit >= 0),
  agreement_document_url TEXT,
  can_pay_maintenance BOOLEAN NOT NULL DEFAULT FALSE,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('upcoming', 'active', 'moved_out', 'terminated')),
  move_out_date DATE,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE public.family_members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  flat_id UUID NOT NULL REFERENCES public.flats(id) ON DELETE CASCADE,
  primary_user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL,
  relationship TEXT NOT NULL,
  phone TEXT,
  email TEXT,
  photo_url TEXT,
  is_emergency_contact BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

-- =============================================================================
-- 4. PARKING MANAGEMENT
-- =============================================================================
CREATE TABLE public.parking_slots (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  building_id UUID REFERENCES public.buildings(id) ON DELETE SET NULL,
  slot_number TEXT NOT NULL,
  vehicle_type parking_vehicle_type NOT NULL,
  floor_or_zone TEXT NOT NULL DEFAULT 'Ground',
  monthly_charge NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (monthly_charge >= 0),
  is_visitor_slot BOOLEAN NOT NULL DEFAULT FALSE,
  is_occupied BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (society_id, slot_number)
);

CREATE TABLE public.parking_allocations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  parking_slot_id UUID NOT NULL REFERENCES public.parking_slots(id) ON DELETE CASCADE,
  flat_id UUID NOT NULL REFERENCES public.flats(id) ON DELETE CASCADE,
  user_id UUID REFERENCES public.users(id) ON DELETE SET NULL,
  vehicle_number TEXT NOT NULL,
  vehicle_make_model TEXT,
  sticker_number TEXT,
  allocated_from DATE NOT NULL DEFAULT CURRENT_DATE,
  allocated_to DATE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

-- =============================================================================
-- 5. EMPLOYEES & SECURITY GUARD ATTENDANCE
-- =============================================================================
CREATE TABLE public.employees (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  user_id UUID REFERENCES public.users(id) ON DELETE SET NULL,
  employee_code TEXT NOT NULL,
  full_name TEXT NOT NULL,
  role_title TEXT NOT NULL,
  phone TEXT NOT NULL,
  shift_name TEXT DEFAULT 'General',
  monthly_salary NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (monthly_salary >= 0),
  joining_date DATE NOT NULL DEFAULT CURRENT_DATE,
  photo_url TEXT,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (society_id, employee_code)
);

CREATE TABLE public.attendance (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  employee_id UUID REFERENCES public.employees(id) ON DELETE SET NULL,
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  attendance_date DATE NOT NULL DEFAULT (NOW() AT TIME ZONE 'Asia/Kolkata')::date,
  shift_start_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  shift_end_at TIMESTAMPTZ,
  start_latitude NUMERIC(10,7),
  start_longitude NUMERIC(10,7),
  end_latitude NUMERIC(10,7),
  end_longitude NUMERIC(10,7),
  start_selfie_url TEXT,
  end_selfie_url TEXT,
  status TEXT NOT NULL DEFAULT 'on_duty' CHECK (status IN ('on_duty', 'completed', 'absent', 'leave')),
  is_locked BOOLEAN NOT NULL DEFAULT FALSE,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================================
-- 6. CHART OF ACCOUNTS, DOUBLE-ENTRY LEDGER, VENDORS, INCOME & EXPENSES
-- =============================================================================
CREATE TABLE public.ledger_accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  code TEXT NOT NULL,
  name TEXT NOT NULL,
  account_type account_type NOT NULL,
  parent_account_id UUID REFERENCES public.ledger_accounts(id) ON DELETE SET NULL,
  is_system_account BOOLEAN NOT NULL DEFAULT FALSE,
  opening_balance NUMERIC(14,2) NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, code)
);

CREATE TABLE public.journal_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  entry_number TEXT NOT NULL,
  entry_date DATE NOT NULL DEFAULT (NOW() AT TIME ZONE 'Asia/Kolkata')::date,
  reference_type TEXT NOT NULL,
  reference_id UUID,
  narration TEXT NOT NULL,
  reverses_entry_id UUID REFERENCES public.journal_entries(id) ON DELETE RESTRICT,
  is_posted BOOLEAN NOT NULL DEFAULT TRUE,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, entry_number)
);

CREATE TABLE public.journal_entry_lines (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  journal_entry_id UUID NOT NULL REFERENCES public.journal_entries(id) ON DELETE CASCADE,
  ledger_account_id UUID NOT NULL REFERENCES public.ledger_accounts(id) ON DELETE RESTRICT,
  debit NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (debit >= 0),
  credit NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (credit >= 0),
  description TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT chk_debit_or_credit CHECK ((debit > 0 AND credit = 0) OR (credit > 0 AND debit = 0))
);

CREATE TABLE public.vendors (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  service_category TEXT NOT NULL,
  contact_person TEXT,
  phone TEXT NOT NULL,
  email TEXT,
  gstin TEXT,
  pan_number TEXT,
  bank_account_name TEXT,
  bank_account_number TEXT,
  bank_ifsc TEXT,
  upi_id TEXT,
  address TEXT,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE public.expenses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  voucher_number TEXT NOT NULL,
  expense_date DATE NOT NULL DEFAULT (NOW() AT TIME ZONE 'Asia/Kolkata')::date,
  category TEXT NOT NULL CHECK (category IN (
    'electricity', 'water', 'security', 'housekeeping', 'repairs',
    'lift_maintenance', 'staff_salary', 'vendor_payment', 'other'
  )),
  vendor_id UUID REFERENCES public.vendors(id) ON DELETE SET NULL,
  ledger_account_id UUID REFERENCES public.ledger_accounts(id) ON DELETE RESTRICT,
  payment_account_id UUID REFERENCES public.ledger_accounts(id) ON DELETE RESTRICT,
  payment_method payment_method NOT NULL DEFAULT 'bank_transfer',
  payment_reference TEXT,
  amount NUMERIC(14,2) NOT NULL CHECK (amount > 0),
  description TEXT NOT NULL,
  attachment_url TEXT,
  status TEXT NOT NULL DEFAULT 'posted' CHECK (status IN ('draft', 'posted', 'reversed')),
  is_reconciled BOOLEAN NOT NULL DEFAULT FALSE,
  reconciled_at TIMESTAMPTZ,
  journal_entry_id UUID REFERENCES public.journal_entries(id) ON DELETE RESTRICT,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, voucher_number)
);

CREATE TABLE public.income_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  voucher_number TEXT NOT NULL,
  income_date DATE NOT NULL DEFAULT (NOW() AT TIME ZONE 'Asia/Kolkata')::date,
  category TEXT NOT NULL CHECK (category IN (
    'monthly_maintenance', 'parking_charges', 'penalty', 'interest',
    'additional_contribution', 'other_income'
  )),
  ledger_account_id UUID REFERENCES public.ledger_accounts(id) ON DELETE RESTRICT,
  deposit_account_id UUID REFERENCES public.ledger_accounts(id) ON DELETE RESTRICT,
  payment_method payment_method NOT NULL DEFAULT 'upi',
  payment_reference TEXT,
  amount NUMERIC(14,2) NOT NULL CHECK (amount > 0),
  received_from TEXT NOT NULL,
  description TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'posted' CHECK (status IN ('draft', 'posted', 'reversed')),
  is_reconciled BOOLEAN NOT NULL DEFAULT FALSE,
  reconciled_at TIMESTAMPTZ,
  journal_entry_id UUID REFERENCES public.journal_entries(id) ON DELETE RESTRICT,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, voucher_number)
);

-- =============================================================================
-- 7. MAINTENANCE BILLING, PAYMENTS, ALLOCATIONS & RECEIPTS
-- =============================================================================
CREATE TABLE public.maintenance_heads (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  code TEXT NOT NULL,
  name TEXT NOT NULL,
  calculation_type TEXT NOT NULL DEFAULT 'fixed' CHECK (calculation_type IN ('fixed', 'per_sqft', 'manual')),
  default_amount NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (default_amount >= 0),
  ledger_account_id UUID REFERENCES public.ledger_accounts(id) ON DELETE SET NULL,
  is_recurring BOOLEAN NOT NULL DEFAULT TRUE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, code)
);

CREATE TABLE public.maintenance_bills (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  flat_id UUID NOT NULL REFERENCES public.flats(id) ON DELETE RESTRICT,
  bill_number TEXT NOT NULL,
  billing_month DATE NOT NULL, -- normalized to 1st of month (YYYY-MM-01)
  issue_date DATE NOT NULL DEFAULT (NOW() AT TIME ZONE 'Asia/Kolkata')::date,
  due_date DATE NOT NULL,
  subtotal_amount NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (subtotal_amount >= 0),
  penalty_amount NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (penalty_amount >= 0),
  discount_amount NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
  total_amount NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
  paid_amount NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (paid_amount >= 0),
  balance_amount NUMERIC(14,2) GENERATED ALWAYS AS (GREATEST(total_amount - paid_amount, 0)) STORED,
  status bill_status NOT NULL DEFAULT 'pending',
  notes TEXT,
  cancellation_reason TEXT,
  cancelled_by UUID REFERENCES public.users(id) ON DELETE SET NULL,
  cancelled_at TIMESTAMPTZ,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, bill_number),
  UNIQUE (society_id, flat_id, billing_month)
);

CREATE TABLE public.maintenance_bill_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  bill_id UUID NOT NULL REFERENCES public.maintenance_bills(id) ON DELETE CASCADE,
  head_id UUID REFERENCES public.maintenance_heads(id) ON DELETE SET NULL,
  item_name TEXT NOT NULL,
  amount NUMERIC(12,2) NOT NULL CHECK (amount >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.payments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  flat_id UUID NOT NULL REFERENCES public.flats(id) ON DELETE RESTRICT,
  paid_by_user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  recorded_by_user_id UUID REFERENCES public.users(id) ON DELETE SET NULL,
  payment_number TEXT NOT NULL,
  amount NUMERIC(14,2) NOT NULL CHECK (amount > 0),
  payment_method payment_method NOT NULL,
  payment_status payment_status NOT NULL DEFAULT 'initiated',
  gateway_name TEXT,
  gateway_order_id TEXT,
  gateway_payment_id TEXT,
  transaction_reference TEXT,
  cheque_number TEXT,
  cheque_date DATE,
  bank_name TEXT,
  payment_date TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  is_reconciled BOOLEAN NOT NULL DEFAULT FALSE,
  reconciled_by UUID REFERENCES public.users(id) ON DELETE SET NULL,
  reconciled_at TIMESTAMPTZ,
  journal_entry_id UUID REFERENCES public.journal_entries(id) ON DELETE RESTRICT,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, payment_number)
);

CREATE TABLE public.payment_allocations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  payment_id UUID NOT NULL REFERENCES public.payments(id) ON DELETE CASCADE,
  bill_id UUID NOT NULL REFERENCES public.maintenance_bills(id) ON DELETE RESTRICT,
  allocated_amount NUMERIC(14,2) NOT NULL CHECK (allocated_amount > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (payment_id, bill_id)
);

CREATE TABLE public.receipts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  payment_id UUID NOT NULL UNIQUE REFERENCES public.payments(id) ON DELETE RESTRICT,
  flat_id UUID NOT NULL REFERENCES public.flats(id) ON DELETE RESTRICT,
  receipt_number TEXT NOT NULL,
  member_name TEXT NOT NULL,
  flat_number TEXT NOT NULL,
  billing_month TEXT NOT NULL,
  payment_date TIMESTAMPTZ NOT NULL,
  payment_amount NUMERIC(14,2) NOT NULL CHECK (payment_amount > 0),
  payment_method payment_method NOT NULL,
  transaction_reference TEXT,
  authorized_signature_label TEXT NOT NULL DEFAULT 'Authorized Signatory',
  pdf_storage_path TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, receipt_number)
);

CREATE TABLE public.payment_webhooks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  gateway_name TEXT NOT NULL,
  event_id TEXT NOT NULL,
  event_type TEXT NOT NULL,
  signature_verified BOOLEAN NOT NULL DEFAULT FALSE,
  payload JSONB NOT NULL,
  processed BOOLEAN NOT NULL DEFAULT FALSE,
  processing_error TEXT,
  received_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  processed_at TIMESTAMPTZ,
  UNIQUE (gateway_name, event_id)
);

-- =============================================================================
-- 8. SEPARATE RENT RECORDS & RENT RECEIPTS (NEVER COUPLED WITH MAINTENANCE)
-- =============================================================================
CREATE TABLE public.rent_records (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  tenancy_id UUID NOT NULL REFERENCES public.tenancy_records(id) ON DELETE RESTRICT,
  flat_id UUID NOT NULL REFERENCES public.flats(id) ON DELETE RESTRICT,
  tenant_user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  landlord_name TEXT NOT NULL,
  landlord_pan TEXT,
  property_address TEXT NOT NULL,
  rent_period_start DATE NOT NULL,
  rent_period_end DATE NOT NULL,
  rent_amount NUMERIC(12,2) NOT NULL CHECK (rent_amount > 0),
  payment_date DATE NOT NULL,
  payment_method payment_method NOT NULL DEFAULT 'upi',
  transaction_reference TEXT,
  recorded_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.rent_receipts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  rent_record_id UUID NOT NULL UNIQUE REFERENCES public.rent_records(id) ON DELETE RESTRICT,
  tenant_user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  receipt_number TEXT NOT NULL,
  landlord_name TEXT NOT NULL,
  tenant_name TEXT NOT NULL,
  property_address TEXT NOT NULL,
  flat_number TEXT NOT NULL,
  rent_period TEXT NOT NULL,
  rent_amount NUMERIC(12,2) NOT NULL CHECK (rent_amount > 0),
  payment_date DATE NOT NULL,
  payment_method payment_method NOT NULL,
  pdf_storage_path TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, receipt_number)
);

-- =============================================================================
-- 9. VISITORS & VISITOR APPROVALS
-- =============================================================================
CREATE TABLE public.visitors (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  flat_id UUID REFERENCES public.flats(id) ON DELETE SET NULL,
  requested_by_user_id UUID REFERENCES public.users(id) ON DELETE SET NULL,
  logged_by_guard_id UUID REFERENCES public.users(id) ON DELETE SET NULL,
  visitor_name TEXT NOT NULL,
  visitor_phone TEXT NOT NULL,
  visitor_type visitor_type NOT NULL DEFAULT 'guest',
  purpose TEXT NOT NULL,
  expected_date DATE NOT NULL DEFAULT (NOW() AT TIME ZONE 'Asia/Kolkata')::date,
  expected_time TEXT,
  vehicle_number TEXT,
  photo_url TEXT,
  pass_code TEXT NOT NULL DEFAULT UPPER(SUBSTRING(REPLACE(gen_random_uuid()::text, '-', ''), 1, 6)),
  qr_token TEXT NOT NULL DEFAULT gen_random_uuid()::text,
  status visitor_approval_status NOT NULL DEFAULT 'pending',
  entry_at TIMESTAMPTZ,
  exit_at TIMESTAMPTZ,
  is_pre_approved BOOLEAN NOT NULL DEFAULT FALSE,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.visitor_approvals (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  visitor_id UUID NOT NULL REFERENCES public.visitors(id) ON DELETE CASCADE,
  flat_id UUID NOT NULL REFERENCES public.flats(id) ON DELETE CASCADE,
  responded_by_user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  decision TEXT NOT NULL CHECK (decision IN ('approved', 'rejected')),
  remarks TEXT,
  responded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================================
-- 10. ANNOUNCEMENTS, COMPLAINTS, DOCUMENTS, NOTIFICATIONS
-- =============================================================================
CREATE TABLE public.announcements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  category announcement_category NOT NULL DEFAULT 'important_notice',
  title TEXT NOT NULL,
  description TEXT NOT NULL,
  attachment_url TEXT,
  attachment_type TEXT CHECK (attachment_type IN ('pdf', 'image', 'none')),
  publish_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  is_urgent BOOLEAN NOT NULL DEFAULT FALSE,
  is_published BOOLEAN NOT NULL DEFAULT TRUE,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE public.announcement_reads (
  announcement_id UUID NOT NULL REFERENCES public.announcements(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  read_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (announcement_id, user_id)
);

CREATE TABLE public.complaints (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  flat_id UUID NOT NULL REFERENCES public.flats(id) ON DELETE RESTRICT,
  raised_by_user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  complaint_number TEXT NOT NULL,
  category complaint_category NOT NULL,
  priority complaint_priority NOT NULL DEFAULT 'medium',
  title TEXT NOT NULL,
  description TEXT NOT NULL,
  photo_urls TEXT[] NOT NULL DEFAULT '{}',
  assigned_to_user_id UUID REFERENCES public.users(id) ON DELETE SET NULL,
  assigned_vendor_id UUID REFERENCES public.vendors(id) ON DELETE SET NULL,
  status complaint_status NOT NULL DEFAULT 'submitted',
  resolution_remarks TEXT,
  resolved_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, complaint_number)
);

CREATE TABLE public.complaint_updates (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  complaint_id UUID NOT NULL REFERENCES public.complaints(id) ON DELETE CASCADE,
  updated_by_user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  old_status complaint_status,
  new_status complaint_status NOT NULL,
  comment TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.documents (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  category document_category NOT NULL,
  title TEXT NOT NULL,
  description TEXT,
  file_url TEXT NOT NULL,
  file_name TEXT NOT NULL,
  mime_type TEXT,
  file_size_bytes BIGINT,
  allowed_roles app_role[] NOT NULL DEFAULT ARRAY['resident_owner', 'resident_tenant', 'secretary', 'treasurer', 'super_admin']::app_role[],
  uploaded_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE public.notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID REFERENCES public.societies(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  event_type TEXT NOT NULL,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  data JSONB NOT NULL DEFAULT '{}'::jsonb,
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  read_at TIMESTAMPTZ,
  push_sent BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.notification_preferences (
  user_id UUID PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  announcements_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  events_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  polls_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  reminders_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================================
-- 11. EVENTS, POLLS, COMMUNITY & OPERATIONS TABLES
-- =============================================================================
CREATE TABLE public.society_events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  description TEXT,
  event_type TEXT NOT NULL DEFAULT 'community' CHECK (event_type IN ('agm', 'festival', 'meeting', 'maintenance_drive', 'community')),
  venue TEXT NOT NULL,
  starts_at TIMESTAMPTZ NOT NULL,
  ends_at TIMESTAMPTZ,
  is_agm BOOLEAN NOT NULL DEFAULT FALSE,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE public.event_rsvps (
  event_id UUID NOT NULL REFERENCES public.society_events(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  flat_id UUID REFERENCES public.flats(id) ON DELETE SET NULL,
  status TEXT NOT NULL DEFAULT 'attending' CHECK (status IN ('attending', 'attended', 'declined')),
  checked_in_at TIMESTAMPTZ,
  PRIMARY KEY (event_id, user_id)
);

CREATE TABLE public.polls (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  question TEXT NOT NULL,
  description TEXT,
  allow_multiple BOOLEAN NOT NULL DEFAULT FALSE,
  closes_at TIMESTAMPTZ NOT NULL,
  is_closed BOOLEAN NOT NULL DEFAULT FALSE,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.poll_options (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  poll_id UUID NOT NULL REFERENCES public.polls(id) ON DELETE CASCADE,
  option_text TEXT NOT NULL
);

CREATE TABLE public.poll_votes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  poll_id UUID NOT NULL REFERENCES public.polls(id) ON DELETE CASCADE,
  option_id UUID NOT NULL REFERENCES public.poll_options(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  flat_id UUID REFERENCES public.flats(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (poll_id, user_id, option_id)
);

CREATE TABLE public.water_tankers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  vendor_id UUID REFERENCES public.vendors(id) ON DELETE SET NULL,
  delivery_date TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  capacity_liters INTEGER NOT NULL CHECK (capacity_liters > 0),
  vehicle_number TEXT,
  challan_number TEXT,
  cost NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (cost >= 0),
  recorded_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.society_assets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  asset_code TEXT NOT NULL,
  name TEXT NOT NULL,
  category TEXT NOT NULL,
  location TEXT,
  purchase_date DATE,
  purchase_value NUMERIC(14,2) DEFAULT 0,
  amc_vendor_id UUID REFERENCES public.vendors(id) ON DELETE SET NULL,
  next_service_date DATE,
  condition_status TEXT NOT NULL DEFAULT 'good' CHECK (condition_status IN ('good', 'needs_service', 'faulty', 'retired')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, asset_code)
);

CREATE TABLE public.annual_budgets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  financial_year TEXT NOT NULL, -- e.g. '2026-27'
  ledger_account_id UUID NOT NULL REFERENCES public.ledger_accounts(id) ON DELETE RESTRICT,
  budgeted_amount NUMERIC(14,2) NOT NULL CHECK (budgeted_amount >= 0),
  notes TEXT,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (society_id, financial_year, ledger_account_id)
);

CREATE TABLE public.lost_found_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  reported_by_user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  item_type TEXT NOT NULL CHECK (item_type IN ('lost', 'found')),
  title TEXT NOT NULL,
  description TEXT NOT NULL,
  location TEXT,
  photo_url TEXT,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'claimed', 'closed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.emergency_contacts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  label TEXT NOT NULL,
  category TEXT NOT NULL,
  phone TEXT NOT NULL,
  is_24x7 BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.sos_alerts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  flat_id UUID REFERENCES public.flats(id) ON DELETE SET NULL,
  triggered_by_user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  alert_type TEXT NOT NULL CHECK (alert_type IN ('medical', 'fire', 'security', 'lift_trapped', 'other')),
  message TEXT,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'acknowledged', 'resolved')),
  acknowledged_by UUID REFERENCES public.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  resolved_at TIMESTAMPTZ
);

CREATE TABLE public.user_feedback (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID REFERENCES public.societies(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  rating INTEGER CHECK (rating BETWEEN 1 AND 5),
  category TEXT NOT NULL DEFAULT 'general',
  message TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================================
-- 12. AUDIT LOGS, BULK IMPORT JOBS & SYSTEM SETTINGS
-- =============================================================================
CREATE TABLE public.audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID REFERENCES public.societies(id) ON DELETE SET NULL,
  actor_user_id UUID REFERENCES public.users(id) ON DELETE SET NULL,
  actor_email TEXT,
  action TEXT NOT NULL,
  table_name TEXT NOT NULL,
  record_id UUID,
  old_data JSONB,
  new_data JSONB,
  ip_address TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.import_jobs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID NOT NULL REFERENCES public.societies(id) ON DELETE CASCADE,
  uploaded_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  entity_type import_entity_type NOT NULL,
  file_name TEXT NOT NULL,
  file_format TEXT NOT NULL CHECK (file_format IN ('xlsx', 'xls', 'csv')),
  column_mapping JSONB NOT NULL DEFAULT '{}'::jsonb,
  total_rows INTEGER NOT NULL DEFAULT 0,
  valid_rows INTEGER NOT NULL DEFAULT 0,
  error_rows INTEGER NOT NULL DEFAULT 0,
  imported_rows INTEGER NOT NULL DEFAULT 0,
  status import_job_status NOT NULL DEFAULT 'pending',
  error_summary TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  completed_at TIMESTAMPTZ
);

CREATE TABLE public.import_errors (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  import_job_id UUID NOT NULL REFERENCES public.import_jobs(id) ON DELETE CASCADE,
  row_number INTEGER NOT NULL,
  raw_row JSONB NOT NULL,
  field_name TEXT,
  error_message TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.system_settings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  society_id UUID REFERENCES public.societies(id) ON DELETE CASCADE,
  setting_key TEXT NOT NULL,
  setting_value JSONB NOT NULL,
  is_public BOOLEAN NOT NULL DEFAULT FALSE,
  updated_by UUID REFERENCES public.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX uq_system_settings_scope
  ON public.system_settings (COALESCE(society_id, '00000000-0000-0000-0000-000000000000'::uuid), setting_key);

-- =============================================================================
-- PERFORMANCE INDEXES
-- =============================================================================
CREATE INDEX idx_flats_society ON public.flats(society_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_user_roles_user ON public.user_roles(user_id) WHERE is_active = TRUE;
CREATE INDEX idx_user_roles_society ON public.user_roles(society_id, role) WHERE is_active = TRUE;
CREATE INDEX idx_owner_details_flat ON public.owner_details(flat_id) WHERE is_active = TRUE;
CREATE INDEX idx_owner_details_user ON public.owner_details(user_id) WHERE is_active = TRUE;
CREATE INDEX idx_tenancy_records_flat ON public.tenancy_records(flat_id, status);
CREATE INDEX idx_family_members_flat ON public.family_members(flat_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_bills_society_status ON public.maintenance_bills(society_id, status, billing_month);
CREATE INDEX idx_bills_flat ON public.maintenance_bills(flat_id, billing_month);
CREATE INDEX idx_payments_society_date ON public.payments(society_id, payment_date DESC);
CREATE INDEX idx_payments_flat ON public.payments(flat_id, payment_status);
CREATE INDEX idx_journal_lines_entry ON public.journal_entry_lines(journal_entry_id);
CREATE INDEX idx_journal_lines_account ON public.journal_entry_lines(ledger_account_id);
CREATE INDEX idx_visitors_society_date ON public.visitors(society_id, expected_date, status);
CREATE INDEX idx_visitors_flat ON public.visitors(flat_id, expected_date DESC);
CREATE INDEX idx_attendance_user_date ON public.attendance(user_id, attendance_date DESC);
CREATE INDEX idx_complaints_society_status ON public.complaints(society_id, status);
CREATE INDEX idx_complaints_flat ON public.complaints(flat_id);
CREATE INDEX idx_notifications_user_unread ON public.notifications(user_id, is_read, created_at DESC);
CREATE INDEX idx_audit_logs_society_created ON public.audit_logs(society_id, created_at DESC);

-- =============================================================================
-- APPLY UPDATED_AT TRIGGERS
-- =============================================================================
DO $$
DECLARE
  t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'societies','buildings','wings','flats','users','admin_allowlist','user_roles',
    'owner_details','tenant_details','tenancy_records','family_members',
    'parking_slots','parking_allocations','employees','attendance','ledger_accounts',
    'journal_entries','vendors','expenses','income_entries','maintenance_heads',
    'maintenance_bills','payments','rent_records','visitors','announcements',
    'complaints','documents','society_events','polls','society_assets',
    'annual_budgets','lost_found_items','system_settings'
  ]
  LOOP
    EXECUTE format(
      'CREATE TRIGGER trg_%I_updated_at BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.set_updated_at()',
      t, t
    );
  END LOOP;
END;
$$;
