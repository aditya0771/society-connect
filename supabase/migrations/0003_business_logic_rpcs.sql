-- =============================================================================
-- SocietyConnect - 0003 Business Logic, Audit Triggers & Transactional RPCs
-- =============================================================================

-- 1. Generic Audit Logger Trigger
CREATE OR REPLACE FUNCTION public.log_audit_event()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_society_id UUID;
  v_record_id UUID;
  v_actor_email TEXT;
  v_old JSONB;
  v_new JSONB;
BEGIN
  IF TG_OP IN ('UPDATE', 'DELETE') THEN
    v_old := to_jsonb(OLD);
    v_record_id := (v_old ->> 'id')::uuid;
    v_society_id := NULLIF(v_old ->> 'society_id', '')::uuid;
  END IF;

  IF TG_OP IN ('INSERT', 'UPDATE') THEN
    v_new := to_jsonb(NEW);
    v_record_id := COALESCE(v_record_id, (v_new ->> 'id')::uuid);
    v_society_id := COALESCE(v_society_id, NULLIF(v_new ->> 'society_id', '')::uuid);
  END IF;

  SELECT email INTO v_actor_email FROM auth.users WHERE id = auth.uid();

  INSERT INTO public.audit_logs (
    society_id, actor_user_id, actor_email, action, table_name, record_id, old_data, new_data
  ) VALUES (
    v_society_id, auth.uid(), v_actor_email, TG_OP, TG_TABLE_NAME, v_record_id, v_old, v_new
  );

  RETURN COALESCE(NEW, OLD);
END;
$$;

DO $$
DECLARE
  t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'societies','flats','user_roles','owner_details','tenant_details',
    'tenancy_records','parking_allocations','maintenance_bills','payments',
    'receipts','rent_records','rent_receipts','expenses','income_entries',
    'journal_entries','announcements','complaints','documents','import_jobs'
  ]
  LOOP
    EXECUTE format(
      'CREATE TRIGGER trg_%I_audit AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.log_audit_event()',
      t, t
    );
  END LOOP;
END;
$$;

-- 2. Block Silent Deletion of Financial Records
CREATE OR REPLACE FUNCTION public.prevent_financial_delete()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  RAISE EXCEPTION 'Financial records in % cannot be deleted. Create a reversal or adjustment transaction instead.', TG_TABLE_NAME;
END;
$$;

DO $$
DECLARE
  ft TEXT;
BEGIN
  FOREACH ft IN ARRAY ARRAY[
    'payments','payment_allocations','receipts','rent_records','rent_receipts',
    'expenses','income_entries','journal_entries','journal_entry_lines'
  ]
  LOOP
    EXECUTE format(
      'CREATE TRIGGER trg_%I_no_delete BEFORE DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.prevent_financial_delete()',
      ft, ft
    );
  END LOOP;
END;
$$;

-- 3. Guard Attendance Immutability Once Shift Completed / Locked
CREATE OR REPLACE FUNCTION public.lock_guard_attendance()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF OLD.is_locked = TRUE AND NOT public.auth_is_super_admin() THEN
    RAISE EXCEPTION 'Attendance record is locked and cannot be modified.';
  END IF;
  IF NEW.shift_end_at IS NOT NULL AND OLD.shift_end_at IS NULL THEN
    NEW.status := 'completed';
    NEW.is_locked := TRUE;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_lock_guard_attendance
  BEFORE UPDATE ON public.attendance
  FOR EACH ROW
  EXECUTE FUNCTION public.lock_guard_attendance();

-- 4. Double-Entry Balance Verification Constraint Trigger
CREATE OR REPLACE FUNCTION public.verify_journal_entry_balanced()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_debit NUMERIC(14,2);
  v_credit NUMERIC(14,2);
  v_count INTEGER;
BEGIN
  SELECT COALESCE(SUM(debit), 0), COALESCE(SUM(credit), 0), COUNT(*)
  INTO v_debit, v_credit, v_count
  FROM public.journal_entry_lines
  WHERE journal_entry_id = COALESCE(NEW.journal_entry_id, OLD.journal_entry_id);

  IF v_count > 0 AND v_debit <> v_credit THEN
    RAISE EXCEPTION 'Unbalanced journal entry: total debits (%) != total credits (%)', v_debit, v_credit;
  END IF;
  RETURN NULL;
END;
$$;

CREATE CONSTRAINT TRIGGER trg_verify_journal_balanced
  AFTER INSERT OR UPDATE OR DELETE ON public.journal_entry_lines
  DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW
  EXECUTE FUNCTION public.verify_journal_entry_balanced();

-- 5. Default Chart of Accounts & Maintenance Heads Provisioner for a New Society
CREATE OR REPLACE FUNCTION public.provision_society_defaults(p_society_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.ledger_accounts (society_id, code, name, account_type, is_system_account)
  VALUES
    (p_society_id, '1001', 'Cash in Hand', 'asset', TRUE),
    (p_society_id, '1002', 'Society Bank Account', 'asset', TRUE),
    (p_society_id, '1100', 'Maintenance Receivable', 'asset', TRUE),
    (p_society_id, '2001', 'Sinking Fund Reserve', 'liability', TRUE),
    (p_society_id, '2002', 'Repair & Maintenance Reserve', 'liability', TRUE),
    (p_society_id, '4001', 'Monthly Maintenance Income', 'income', TRUE),
    (p_society_id, '4002', 'Parking Charges Income', 'income', TRUE),
    (p_society_id, '4003', 'Late Fee & Penalty Income', 'income', TRUE),
    (p_society_id, '4004', 'Interest & Other Income', 'income', TRUE),
    (p_society_id, '5001', 'Electricity Expense', 'expense', TRUE),
    (p_society_id, '5002', 'Water & Tanker Expense', 'expense', TRUE),
    (p_society_id, '5003', 'Security & Guarding Expense', 'expense', TRUE),
    (p_society_id, '5004', 'Housekeeping Expense', 'expense', TRUE),
    (p_society_id, '5005', 'Repairs & Lift Maintenance', 'expense', TRUE),
    (p_society_id, '5006', 'Staff Salary Expense', 'expense', TRUE)
  ON CONFLICT (society_id, code) DO NOTHING;

  INSERT INTO public.maintenance_heads (society_id, code, name, calculation_type, default_amount, is_recurring)
  VALUES
    (p_society_id, 'BASE', 'General Maintenance', 'fixed', 2500.00, TRUE),
    (p_society_id, 'WATER', 'Water Charges', 'fixed', 400.00, TRUE),
    (p_society_id, 'SINKING', 'Sinking Fund', 'fixed', 300.00, TRUE),
    (p_society_id, 'REPAIR', 'Repair & Upkeep Fund', 'fixed', 300.00, TRUE)
  ON CONFLICT (society_id, code) DO NOTHING;
END;
$$;

CREATE OR REPLACE FUNCTION public.on_society_created_defaults()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.provision_society_defaults(NEW.id);
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_society_defaults
  AFTER INSERT ON public.societies
  FOR EACH ROW
  EXECUTE FUNCTION public.on_society_created_defaults();

-- 6. Bulk Monthly Maintenance Bill Generation RPC
CREATE OR REPLACE FUNCTION public.generate_society_maintenance_bills(
  p_society_id UUID,
  p_billing_month DATE,
  p_due_date DATE,
  p_include_parking BOOLEAN DEFAULT TRUE
)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_month DATE := date_trunc('month', p_billing_month)::date;
  v_flat RECORD;
  v_head RECORD;
  v_bill_id UUID;
  v_bill_no TEXT;
  v_subtotal NUMERIC(14,2);
  v_parking_total NUMERIC(12,2);
  v_created_count INTEGER := 0;
BEGIN
  IF NOT public.auth_has_society_role(p_society_id, ARRAY['secretary', 'treasurer']::app_role[]) THEN
    RAISE EXCEPTION 'Unauthorized: Only Secretary or Treasurer can generate bills';
  END IF;

  FOR v_flat IN
    SELECT id, flat_number, COALESCE(super_builtup_sqft, carpet_area_sqft, 1000) AS area_sqft
    FROM public.flats
    WHERE society_id = p_society_id AND is_active = TRUE AND deleted_at IS NULL
  LOOP
    IF EXISTS (
      SELECT 1 FROM public.maintenance_bills
      WHERE society_id = p_society_id AND flat_id = v_flat.id AND billing_month = v_month
    ) THEN
      CONTINUE;
    END IF;

    v_bill_no := 'BILL-' || TO_CHAR(v_month, 'YYYYMM') || '-' || REGEXP_REPLACE(v_flat.flat_number, '[^A-Za-z0-9]', '', 'g');
    v_subtotal := 0;

    INSERT INTO public.maintenance_bills (
      society_id, flat_id, bill_number, billing_month, due_date, status, created_by
    ) VALUES (
      p_society_id, v_flat.id, v_bill_no, v_month, p_due_date, 'pending', auth.uid()
    ) RETURNING id INTO v_bill_id;

    FOR v_head IN
      SELECT id, name, calculation_type, default_amount
      FROM public.maintenance_heads
      WHERE society_id = p_society_id AND is_active = TRUE AND is_recurring = TRUE
    LOOP
      DECLARE
        v_item_amt NUMERIC(12,2);
      BEGIN
        v_item_amt := CASE
          WHEN v_head.calculation_type = 'per_sqft' THEN ROUND(v_head.default_amount * v_flat.area_sqft, 2)
          ELSE v_head.default_amount
        END;

        IF v_item_amt > 0 THEN
          INSERT INTO public.maintenance_bill_items (society_id, bill_id, head_id, item_name, amount)
          VALUES (p_society_id, v_bill_id, v_head.id, v_head.name, v_item_amt);
          v_subtotal := v_subtotal + v_item_amt;
        END IF;
      END;
    END LOOP;

    IF p_include_parking THEN
      SELECT COALESCE(SUM(ps.monthly_charge), 0)
      INTO v_parking_total
      FROM public.parking_allocations pa
      JOIN public.parking_slots ps ON ps.id = pa.parking_slot_id
      WHERE pa.flat_id = v_flat.id AND pa.is_active = TRUE AND pa.deleted_at IS NULL;

      IF v_parking_total > 0 THEN
        INSERT INTO public.maintenance_bill_items (society_id, bill_id, item_name, amount)
        VALUES (p_society_id, v_bill_id, 'Parking Charges', v_parking_total);
        v_subtotal := v_subtotal + v_parking_total;
      END IF;
    END IF;

    UPDATE public.maintenance_bills
    SET subtotal_amount = v_subtotal,
        total_amount = v_subtotal
    WHERE id = v_bill_id;

    v_created_count := v_created_count + 1;
  END LOOP;

  RETURN v_created_count;
END;
$$;

-- 7. Record Offline Payment (Cash/Cheque) + Receipt + Balanced Journal Entry
CREATE OR REPLACE FUNCTION public.record_offline_maintenance_payment(
  p_society_id UUID,
  p_bill_id UUID,
  p_amount NUMERIC,
  p_method payment_method,
  p_reference TEXT DEFAULT NULL,
  p_cheque_number TEXT DEFAULT NULL,
  p_cheque_date DATE DEFAULT NULL,
  p_bank_name TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_bill RECORD;
  v_flat RECORD;
  v_member_name TEXT;
  v_payment_id UUID;
  v_receipt_id UUID;
  v_journal_id UUID;
  v_debit_acct UUID;
  v_credit_acct UUID;
  v_pay_no TEXT;
  v_rcpt_no TEXT;
  v_je_no TEXT;
  v_new_paid NUMERIC(14,2);
BEGIN
  IF NOT public.auth_has_society_role(p_society_id, ARRAY['treasurer', 'secretary']::app_role[]) THEN
    RAISE EXCEPTION 'Only Treasurer or authorized Secretary can record offline payments';
  END IF;

  IF p_method NOT IN ('cash', 'cheque', 'upi', 'net_banking', 'bank_transfer') THEN
    RAISE EXCEPTION 'Invalid payment method';
  END IF;

  SELECT * INTO v_bill FROM public.maintenance_bills
  WHERE id = p_bill_id AND society_id = p_society_id FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Maintenance bill not found';
  END IF;
  IF v_bill.status = 'cancelled' THEN
    RAISE EXCEPTION 'Cannot record payment against a cancelled bill';
  END IF;
  IF p_amount <= 0 OR p_amount > v_bill.balance_amount THEN
    RAISE EXCEPTION 'Payment amount (%) must be > 0 and <= balance (%)', p_amount, v_bill.balance_amount;
  END IF;

  SELECT f.flat_number,
         COALESCE(
           (SELECT u.full_name FROM public.owner_details od JOIN public.users u ON u.id = od.user_id
            WHERE od.flat_id = f.id AND od.is_active = TRUE ORDER BY od.is_primary_owner DESC LIMIT 1),
           'Resident'
         ) AS owner_name
  INTO v_flat
  FROM public.flats f WHERE f.id = v_bill.flat_id;

  v_member_name := v_flat.owner_name;
  v_pay_no := 'PAY-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Kolkata', 'YYYYMMDDHH24MISS') || '-' || SUBSTRING(gen_random_uuid()::text, 1, 4);
  v_rcpt_no := 'RCPT-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Kolkata', 'YYYYMMDD') || '-' || UPPER(SUBSTRING(gen_random_uuid()::text, 1, 6));
  v_je_no := 'JE-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Kolkata', 'YYYYMMDDHH24MISS') || '-' || SUBSTRING(gen_random_uuid()::text, 1, 4);

  SELECT id INTO v_debit_acct FROM public.ledger_accounts
  WHERE society_id = p_society_id AND code = CASE WHEN p_method = 'cash' THEN '1001' ELSE '1002' END;

  SELECT id INTO v_credit_acct FROM public.ledger_accounts
  WHERE society_id = p_society_id AND code = '4001';

  INSERT INTO public.journal_entries (
    society_id, entry_number, reference_type, narration, created_by
  ) VALUES (
    p_society_id, v_je_no, 'maintenance_payment',
    'Maintenance collection for Flat ' || v_flat.flat_number || ' (' || v_bill.bill_number || ')',
    auth.uid()
  ) RETURNING id INTO v_journal_id;

  INSERT INTO public.journal_entry_lines (society_id, journal_entry_id, ledger_account_id, debit, credit, description)
  VALUES
    (p_society_id, v_journal_id, v_debit_acct, p_amount, 0, 'Collection via ' || p_method::text),
    (p_society_id, v_journal_id, v_credit_acct, 0, p_amount, 'Maintenance bill ' || v_bill.bill_number);

  INSERT INTO public.payments (
    society_id, flat_id, paid_by_user_id, recorded_by_user_id, payment_number,
    amount, payment_method, payment_status, transaction_reference,
    cheque_number, cheque_date, bank_name, journal_entry_id, notes
  ) VALUES (
    p_society_id, v_bill.flat_id, auth.uid(), auth.uid(), v_pay_no,
    p_amount, p_method,
    CASE WHEN p_method = 'cheque' THEN 'pending_verification'::payment_status ELSE 'captured'::payment_status END,
    p_reference, p_cheque_number, p_cheque_date, p_bank_name, v_journal_id, p_notes
  ) RETURNING id INTO v_payment_id;

  INSERT INTO public.payment_allocations (society_id, payment_id, bill_id, allocated_amount)
  VALUES (p_society_id, v_payment_id, v_bill.id, p_amount);

  v_new_paid := v_bill.paid_amount + p_amount;
  UPDATE public.maintenance_bills
  SET paid_amount = v_new_paid,
      status = CASE
        WHEN v_new_paid >= total_amount THEN 'paid'::bill_status
        ELSE 'partially_paid'::bill_status
      END
  WHERE id = v_bill.id;

  INSERT INTO public.receipts (
    society_id, payment_id, flat_id, receipt_number, member_name, flat_number,
    billing_month, payment_date, payment_amount, payment_method, transaction_reference
  ) VALUES (
    p_society_id, v_payment_id, v_bill.flat_id, v_rcpt_no, v_member_name, v_flat.flat_number,
    TO_CHAR(v_bill.billing_month, 'Mon YYYY'), NOW(), p_amount, p_method, COALESCE(p_reference, p_cheque_number, v_pay_no)
  ) RETURNING id INTO v_receipt_id;

  RETURN v_receipt_id;
END;
$$;

-- 8. Record Reversal Journal Entry (Treasurer Only - replaces silent delete)
CREATE OR REPLACE FUNCTION public.reverse_journal_entry(
  p_society_id UUID,
  p_original_entry_id UUID,
  p_reason TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_rev_id UUID;
  v_je_no TEXT;
BEGIN
  IF NOT public.auth_has_society_role(p_society_id, ARRAY['treasurer']::app_role[]) THEN
    RAISE EXCEPTION 'Only Treasurer can post reversal entries';
  END IF;

  IF EXISTS (SELECT 1 FROM public.journal_entries WHERE reverses_entry_id = p_original_entry_id) THEN
    RAISE EXCEPTION 'Journal entry has already been reversed';
  END IF;

  v_je_no := 'REV-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Kolkata', 'YYYYMMDDHH24MISS') || '-' || SUBSTRING(gen_random_uuid()::text, 1, 4);

  INSERT INTO public.journal_entries (
    society_id, entry_number, reference_type, reference_id, narration, reverses_entry_id, created_by
  ) VALUES (
    p_society_id, v_je_no, 'reversal', p_original_entry_id, 'Reversal: ' || p_reason, p_original_entry_id, auth.uid()
  ) RETURNING id INTO v_rev_id;

  INSERT INTO public.journal_entry_lines (society_id, journal_entry_id, ledger_account_id, debit, credit, description)
  SELECT society_id, v_rev_id, ledger_account_id, credit, debit, 'Reversal line: ' || COALESCE(description, '')
  FROM public.journal_entry_lines
  WHERE journal_entry_id = p_original_entry_id;

  RETURN v_rev_id;
END;
$$;

-- 9. Separate Rent Payment & Rent Receipt Generation RPC
CREATE OR REPLACE FUNCTION public.record_rent_payment_and_receipt(
  p_society_id UUID,
  p_tenancy_id UUID,
  p_period_start DATE,
  p_period_end DATE,
  p_rent_amount NUMERIC,
  p_payment_date DATE,
  p_method payment_method,
  p_reference TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_tenancy RECORD;
  v_landlord_name TEXT;
  v_tenant_name TEXT;
  v_flat_number TEXT;
  v_society_addr TEXT;
  v_rent_record_id UUID;
  v_rent_receipt_id UUID;
  v_rcpt_no TEXT;
BEGIN
  SELECT tr.*, td.user_id AS tenant_user_id, od.user_id AS owner_user_id
  INTO v_tenancy
  FROM public.tenancy_records tr
  JOIN public.tenant_details td ON td.id = tr.tenant_id
  JOIN public.owner_details od ON od.id = tr.owner_id
  WHERE tr.id = p_tenancy_id AND tr.society_id = p_society_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tenancy record not found';
  END IF;

  IF NOT (
    public.auth_has_society_role(p_society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR public.auth_is_flat_owner(v_tenancy.flat_id)
  ) THEN
    RAISE EXCEPTION 'Unauthorized to record rent payment';
  END IF;

  SELECT full_name INTO v_landlord_name FROM public.users WHERE id = v_tenancy.owner_user_id;
  SELECT full_name INTO v_tenant_name FROM public.users WHERE id = v_tenancy.tenant_user_id;
  SELECT flat_number INTO v_flat_number FROM public.flats WHERE id = v_tenancy.flat_id;
  SELECT name || ', ' || address_line1 || ', ' || city || ' - ' || pincode INTO v_society_addr
  FROM public.societies WHERE id = p_society_id;

  INSERT INTO public.rent_records (
    society_id, tenancy_id, flat_id, tenant_user_id, landlord_name,
    property_address, rent_period_start, rent_period_end, rent_amount,
    payment_date, payment_method, transaction_reference, recorded_by
  ) VALUES (
    p_society_id, p_tenancy_id, v_tenancy.flat_id, v_tenancy.tenant_user_id, v_landlord_name,
    v_society_addr || ' (Flat ' || v_flat_number || ')', p_period_start, p_period_end, p_rent_amount,
    p_payment_date, p_method, p_reference, auth.uid()
  ) RETURNING id INTO v_rent_record_id;

  v_rcpt_no := 'RENT-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Kolkata', 'YYYYMMDD') || '-' || UPPER(SUBSTRING(gen_random_uuid()::text, 1, 6));

  INSERT INTO public.rent_receipts (
    society_id, rent_record_id, tenant_user_id, receipt_number, landlord_name,
    tenant_name, property_address, flat_number, rent_period, rent_amount,
    payment_date, payment_method
  ) VALUES (
    p_society_id, v_rent_record_id, v_tenancy.tenant_user_id, v_rcpt_no, v_landlord_name,
    v_tenant_name, v_society_addr, v_flat_number,
    TO_CHAR(p_period_start, 'DD Mon YYYY') || ' to ' || TO_CHAR(p_period_end, 'DD Mon YYYY'),
    p_rent_amount, p_payment_date, p_method
  ) RETURNING id INTO v_rent_receipt_id;

  RETURN v_rent_receipt_id;
END;
$$;

-- 10. Visitor Approval RPC (Owner/Tenant/Secretary)
CREATE OR REPLACE FUNCTION public.respond_visitor_approval(
  p_visitor_id UUID,
  p_decision TEXT,
  p_remarks TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_visitor RECORD;
BEGIN
  IF p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Invalid visitor decision';
  END IF;

  SELECT * INTO v_visitor FROM public.visitors WHERE id = p_visitor_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Visitor not found';
  END IF;

  IF NOT (
    v_visitor.flat_id IN (SELECT public.auth_user_flat_ids())
    OR public.auth_has_society_role(v_visitor.society_id, ARRAY['secretary']::app_role[])
  ) THEN
    RAISE EXCEPTION 'Unauthorized to approve/reject visitor for this flat';
  END IF;

  INSERT INTO public.visitor_approvals (society_id, visitor_id, flat_id, responded_by_user_id, decision, remarks)
  VALUES (v_visitor.society_id, v_visitor.id, v_visitor.flat_id, auth.uid(), p_decision, p_remarks);

  UPDATE public.visitors
  SET status = p_decision::visitor_approval_status
  WHERE id = v_visitor.id;
END;
$$;

-- 11. Secretary & Treasurer Dashboard KPI RPCs
CREATE OR REPLACE FUNCTION public.get_secretary_dashboard_stats(p_society_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_res JSONB;
BEGIN
  IF NOT public.auth_has_society_role(p_society_id, ARRAY['secretary', 'treasurer']::app_role[]) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;

  SELECT jsonb_build_object(
    'total_flats', (SELECT COUNT(*) FROM public.flats WHERE society_id = p_society_id AND deleted_at IS NULL),
    'vacant_flats', (SELECT COUNT(*) FROM public.flats WHERE society_id = p_society_id AND occupancy_status = 'vacant' AND deleted_at IS NULL),
    'occupied_flats', (SELECT COUNT(*) FROM public.flats WHERE society_id = p_society_id AND occupancy_status <> 'vacant' AND deleted_at IS NULL),
    'total_owners', (SELECT COUNT(*) FROM public.owner_details WHERE society_id = p_society_id AND is_active = TRUE AND deleted_at IS NULL),
    'total_tenants', (SELECT COUNT(*) FROM public.tenancy_records WHERE society_id = p_society_id AND status = 'active' AND deleted_at IS NULL),
    'total_family_members', (SELECT COUNT(*) FROM public.family_members WHERE society_id = p_society_id AND is_active = TRUE AND deleted_at IS NULL),
    'total_parking_spaces', (SELECT COUNT(*) FROM public.parking_slots WHERE society_id = p_society_id AND is_active = TRUE AND deleted_at IS NULL),
    'total_security_guards', (SELECT COUNT(*) FROM public.user_roles WHERE society_id = p_society_id AND role = 'security_guard' AND is_active = TRUE),
    'total_monthly_maintenance', (SELECT COALESCE(SUM(total_amount), 0) FROM public.maintenance_bills WHERE society_id = p_society_id AND billing_month = date_trunc('month', NOW() AT TIME ZONE 'Asia/Kolkata')::date AND status <> 'cancelled'),
    'maintenance_collected', (SELECT COALESCE(SUM(paid_amount), 0) FROM public.maintenance_bills WHERE society_id = p_society_id AND status <> 'cancelled'),
    'maintenance_pending', (SELECT COALESCE(SUM(balance_amount), 0) FROM public.maintenance_bills WHERE society_id = p_society_id AND status IN ('pending', 'partially_paid')),
    'maintenance_overdue', (SELECT COALESCE(SUM(balance_amount), 0) FROM public.maintenance_bills WHERE society_id = p_society_id AND (status = 'overdue' OR (status IN ('pending', 'partially_paid') AND due_date < (NOW() AT TIME ZONE 'Asia/Kolkata')::date))),
    'total_expenses', (SELECT COALESCE(SUM(amount), 0) FROM public.expenses WHERE society_id = p_society_id AND status = 'posted'),
    'total_complaints', (SELECT COUNT(*) FROM public.complaints WHERE society_id = p_society_id AND status NOT IN ('resolved', 'closed')),
    'upcoming_events', (SELECT COUNT(*) FROM public.society_events WHERE society_id = p_society_id AND starts_at >= NOW() AND deleted_at IS NULL)
  ) INTO v_res;

  RETURN v_res;
END;
$$;
