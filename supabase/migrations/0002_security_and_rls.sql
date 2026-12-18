-- =============================================================================
-- SocietyConnect - 0002 Security, Super Admin Allowlist & Row Level Security
-- =============================================================================

-- 1. Seed Trusted Super Admin Allowlist (Fixed email from security spec)
INSERT INTO public.admin_allowlist (email, is_active, notes)
VALUES ('naik.aditya531@gmail.com', TRUE, 'Primary Super Admin')
ON CONFLICT (email) DO UPDATE SET is_active = TRUE;

-- 2. Security Definer Authorization Helpers (never trust client metadata)
CREATE OR REPLACE FUNCTION public.auth_is_super_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.user_roles ur
    JOIN auth.users au ON au.id = ur.user_id
    JOIN public.admin_allowlist aa ON LOWER(aa.email) = LOWER(au.email)
    WHERE ur.user_id = auth.uid()
      AND ur.role = 'super_admin'
      AND ur.is_active = TRUE
      AND aa.is_active = TRUE
      AND au.email_confirmed_at IS NOT NULL
  );
$$;

CREATE OR REPLACE FUNCTION public.auth_has_society_role(
  p_society_id UUID,
  p_roles app_role[]
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.auth_is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.user_roles ur
    WHERE ur.user_id = auth.uid()
      AND ur.society_id = p_society_id
      AND ur.role = ANY(p_roles)
      AND ur.is_active = TRUE
  );
$$;

CREATE OR REPLACE FUNCTION public.auth_belongs_to_society(p_society_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.auth_is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.user_roles ur
    WHERE ur.user_id = auth.uid()
      AND ur.society_id = p_society_id
      AND ur.is_active = TRUE
  );
$$;

CREATE OR REPLACE FUNCTION public.auth_user_flat_ids()
RETURNS SETOF UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT od.flat_id
  FROM public.owner_details od
  WHERE od.user_id = auth.uid()
    AND od.is_active = TRUE
    AND od.deleted_at IS NULL
  UNION
  SELECT tr.flat_id
  FROM public.tenancy_records tr
  JOIN public.tenant_details td ON td.id = tr.tenant_id
  WHERE td.user_id = auth.uid()
    AND tr.status = 'active'
    AND tr.deleted_at IS NULL
    AND td.is_active = TRUE;
$$;

CREATE OR REPLACE FUNCTION public.auth_is_flat_owner(p_flat_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.owner_details od
    WHERE od.flat_id = p_flat_id
      AND od.user_id = auth.uid()
      AND od.is_active = TRUE
      AND od.deleted_at IS NULL
  );
$$;

CREATE OR REPLACE FUNCTION public.auth_is_flat_tenant(p_flat_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.tenancy_records tr
    JOIN public.tenant_details td ON td.id = tr.tenant_id
    WHERE tr.flat_id = p_flat_id
      AND td.user_id = auth.uid()
      AND tr.status = 'active'
      AND tr.deleted_at IS NULL
      AND td.is_active = TRUE
  );
$$;

CREATE OR REPLACE FUNCTION public.auth_tenant_can_pay_flat(p_flat_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.tenancy_records tr
    JOIN public.tenant_details td ON td.id = tr.tenant_id
    JOIN public.societies s ON s.id = tr.society_id
    WHERE tr.flat_id = p_flat_id
      AND td.user_id = auth.uid()
      AND tr.status = 'active'
      AND tr.deleted_at IS NULL
      AND (tr.can_pay_maintenance = TRUE OR s.tenant_can_pay_maintenance_default = TRUE)
  );
$$;

-- 3. Auth User Sync & Allowlisted Super Admin Auto-Assignment
CREATE OR REPLACE FUNCTION public.handle_new_or_verified_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_full_name TEXT;
  v_is_allowlisted BOOLEAN;
BEGIN
  v_full_name := COALESCE(
    NEW.raw_user_meta_data ->> 'full_name',
    SPLIT_PART(COALESCE(NEW.email, NEW.phone, 'User'), '@', 1)
  );

  INSERT INTO public.users (id, full_name, email, phone)
  VALUES (NEW.id, v_full_name, NEW.email, NEW.phone)
  ON CONFLICT (id) DO UPDATE
    SET email = COALESCE(EXCLUDED.email, public.users.email),
        phone = COALESCE(EXCLUDED.phone, public.users.phone),
        updated_at = NOW();

  INSERT INTO public.notification_preferences (user_id)
  VALUES (NEW.id)
  ON CONFLICT (user_id) DO NOTHING;

  IF NEW.email IS NOT NULL AND NEW.email_confirmed_at IS NOT NULL THEN
    SELECT EXISTS (
      SELECT 1 FROM public.admin_allowlist
      WHERE LOWER(email) = LOWER(NEW.email) AND is_active = TRUE
    ) INTO v_is_allowlisted;

    IF v_is_allowlisted THEN
      INSERT INTO public.user_roles (user_id, society_id, role, is_active, granted_by)
      VALUES (NEW.id, NULL, 'super_admin', TRUE, NEW.id)
      ON CONFLICT DO NOTHING;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created_or_verified ON auth.users;
CREATE TRIGGER on_auth_user_created_or_verified
  AFTER INSERT OR UPDATE OF email, email_confirmed_at, phone ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_or_verified_auth_user();

-- 4. Prevent Privilege Escalation on user_roles
CREATE OR REPLACE FUNCTION public.guard_user_roles_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_target_email TEXT;
BEGIN
  -- Allow trusted trigger/service_role operations when auth.uid() IS NULL
  IF auth.uid() IS NULL THEN
    RETURN NEW;
  END IF;

  IF NEW.role = 'super_admin' THEN
    IF NOT public.auth_is_super_admin() THEN
      RAISE EXCEPTION 'Only an authorized Super Admin can assign super_admin role';
    END IF;

    SELECT email INTO v_target_email FROM auth.users WHERE id = NEW.user_id;
    IF NOT EXISTS (
      SELECT 1 FROM public.admin_allowlist
      WHERE LOWER(email) = LOWER(COALESCE(v_target_email, '')) AND is_active = TRUE
    ) THEN
      RAISE EXCEPTION 'Target user email is not in admin_allowlist';
    END IF;
  ELSE
    IF NOT (
      public.auth_is_super_admin() OR
      public.auth_has_society_role(NEW.society_id, ARRAY['secretary']::app_role[])
    ) THEN
      RAISE EXCEPTION 'Unauthorized role modification attempt';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_guard_user_roles_mutation
  BEFORE INSERT OR UPDATE ON public.user_roles
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_user_roles_mutation();

-- =============================================================================
-- 5. ENABLE & FORCE ROW LEVEL SECURITY ON EVERY TABLE
-- =============================================================================
DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'societies','buildings','wings','flats','users','admin_allowlist','user_roles',
    'owner_details','tenant_details','tenancy_records','family_members',
    'parking_slots','parking_allocations','employees','attendance','ledger_accounts',
    'journal_entries','journal_entry_lines','vendors','expenses','income_entries',
    'maintenance_heads','maintenance_bills','maintenance_bill_items','payments',
    'payment_allocations','receipts','payment_webhooks','rent_records','rent_receipts',
    'visitors','visitor_approvals','announcements','announcement_reads','complaints',
    'complaint_updates','documents','notifications','notification_preferences',
    'society_events','event_rsvps','polls','poll_options','poll_votes',
    'water_tankers','society_assets','annual_budgets','lost_found_items',
    'emergency_contacts','sos_alerts','user_feedback','audit_logs','import_jobs',
    'import_errors','system_settings'
  ]
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tbl);
    EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY', tbl);
  END LOOP;
END;
$$;

-- =============================================================================
-- 6. TABLE POLICIES
-- =============================================================================

-- SOCIETIES
CREATE POLICY societies_select ON public.societies FOR SELECT
  USING (public.auth_belongs_to_society(id));
CREATE POLICY societies_insert ON public.societies FOR INSERT
  WITH CHECK (public.auth_is_super_admin());
CREATE POLICY societies_update ON public.societies FOR UPDATE
  USING (public.auth_has_society_role(id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(id, ARRAY['secretary']::app_role[]));
CREATE POLICY societies_delete ON public.societies FOR DELETE
  USING (public.auth_is_super_admin());

-- BUILDINGS & WINGS
CREATE POLICY buildings_select ON public.buildings FOR SELECT
  USING (public.auth_belongs_to_society(society_id));
CREATE POLICY buildings_write ON public.buildings FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

CREATE POLICY wings_select ON public.wings FOR SELECT
  USING (public.auth_belongs_to_society(society_id));
CREATE POLICY wings_write ON public.wings FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

-- FLATS (Guard can see flat_number for visitor gate routing via RPC/view or limited select,
-- but strict isolation prevents guard from querying private resident/financial tables)
CREATE POLICY flats_select ON public.flats FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer', 'security_guard']::app_role[])
    OR id IN (SELECT public.auth_user_flat_ids())
  );
CREATE POLICY flats_write ON public.flats FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

-- USERS
CREATE POLICY users_select ON public.users FOR SELECT
  USING (
    id = auth.uid()
    OR public.auth_is_super_admin()
    OR EXISTS (
      SELECT 1 FROM public.user_roles ur_target
      WHERE ur_target.user_id = users.id
        AND ur_target.is_active = TRUE
        AND public.auth_has_society_role(ur_target.society_id, ARRAY['secretary', 'treasurer']::app_role[])
    )
  );
CREATE POLICY users_update ON public.users FOR UPDATE
  USING (id = auth.uid() OR public.auth_is_super_admin())
  WITH CHECK (id = auth.uid() OR public.auth_is_super_admin());

-- ADMIN ALLOWLIST (Super Admin only)
CREATE POLICY admin_allowlist_all ON public.admin_allowlist FOR ALL
  USING (public.auth_is_super_admin())
  WITH CHECK (public.auth_is_super_admin());

-- USER ROLES
CREATE POLICY user_roles_select ON public.user_roles FOR SELECT
  USING (
    user_id = auth.uid()
    OR public.auth_is_super_admin()
    OR (society_id IS NOT NULL AND public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  );
CREATE POLICY user_roles_write ON public.user_roles FOR ALL
  USING (
    public.auth_is_super_admin()
    OR (society_id IS NOT NULL AND role <> 'super_admin' AND public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  )
  WITH CHECK (
    public.auth_is_super_admin()
    OR (society_id IS NOT NULL AND role <> 'super_admin' AND public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  );

-- OWNER DETAILS (Guards strictly excluded!)
CREATE POLICY owner_details_select ON public.owner_details FOR SELECT
  USING (
    user_id = auth.uid()
    OR public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
  );
CREATE POLICY owner_details_write ON public.owner_details FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

-- TENANT DETAILS & TENANCY RECORDS (Guards strictly excluded!)
CREATE POLICY tenant_details_select ON public.tenant_details FOR SELECT
  USING (
    user_id = auth.uid()
    OR public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR EXISTS (
      SELECT 1 FROM public.tenancy_records tr
      WHERE tr.tenant_id = tenant_details.id AND public.auth_is_flat_owner(tr.flat_id)
    )
  );
CREATE POLICY tenant_details_write ON public.tenant_details FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

CREATE POLICY tenancy_records_select ON public.tenancy_records FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR public.auth_is_flat_owner(flat_id)
    OR public.auth_is_flat_tenant(flat_id)
  );
CREATE POLICY tenancy_records_write ON public.tenancy_records FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

-- FAMILY MEMBERS (Owner manages own flat's family; Secretary manages society)
CREATE POLICY family_members_select ON public.family_members FOR SELECT
  USING (
    primary_user_id = auth.uid()
    OR public.auth_is_flat_owner(flat_id)
    OR public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[])
  );
CREATE POLICY family_members_insert ON public.family_members FOR INSERT
  WITH CHECK (
    public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[])
    OR (public.auth_is_flat_owner(flat_id) AND primary_user_id = auth.uid())
  );
CREATE POLICY family_members_update ON public.family_members FOR UPDATE
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[])
    OR (public.auth_is_flat_owner(flat_id) AND primary_user_id = auth.uid())
  )
  WITH CHECK (
    public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[])
    OR (public.auth_is_flat_owner(flat_id) AND primary_user_id = auth.uid())
  );
CREATE POLICY family_members_delete ON public.family_members FOR DELETE
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[])
    OR (public.auth_is_flat_owner(flat_id) AND primary_user_id = auth.uid())
  );

-- PARKING SLOTS & ALLOCATIONS
CREATE POLICY parking_slots_select ON public.parking_slots FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer', 'resident_owner', 'resident_tenant']::app_role[]));
CREATE POLICY parking_slots_write ON public.parking_slots FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

CREATE POLICY parking_allocations_select ON public.parking_allocations FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR flat_id IN (SELECT public.auth_user_flat_ids())
  );
CREATE POLICY parking_allocations_write ON public.parking_allocations FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

-- EMPLOYEES & GUARD ATTENDANCE
CREATE POLICY employees_select ON public.employees FOR SELECT
  USING (
    user_id = auth.uid()
    OR public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
  );
CREATE POLICY employees_write ON public.employees FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

-- Guards can insert own attendance and view own attendance; CANNOT modify locked/submitted rows
CREATE POLICY attendance_select ON public.attendance FOR SELECT
  USING (
    user_id = auth.uid()
    OR public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[])
  );
CREATE POLICY attendance_insert ON public.attendance FOR INSERT
  WITH CHECK (
    (user_id = auth.uid() AND public.auth_has_society_role(society_id, ARRAY['security_guard']::app_role[]))
    OR public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[])
  );
CREATE POLICY attendance_update ON public.attendance FOR UPDATE
  USING (
    public.auth_is_super_admin()
    OR (user_id = auth.uid() AND is_locked = FALSE AND status = 'on_duty')
  )
  WITH CHECK (
    public.auth_is_super_admin()
    OR (user_id = auth.uid() AND status IN ('on_duty', 'completed'))
  );

-- ACCOUNTING & LEDGER (Treasurer & Super Admin write; Secretary read; Residents/Guards ZERO access)
CREATE POLICY ledger_accounts_select ON public.ledger_accounts FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['treasurer', 'secretary']::app_role[]));
CREATE POLICY ledger_accounts_write ON public.ledger_accounts FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]));

CREATE POLICY journal_entries_select ON public.journal_entries FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['treasurer', 'secretary']::app_role[]));
CREATE POLICY journal_entries_insert ON public.journal_entries FOR INSERT
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]));

CREATE POLICY journal_entry_lines_select ON public.journal_entry_lines FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['treasurer', 'secretary']::app_role[]));
CREATE POLICY journal_entry_lines_insert ON public.journal_entry_lines FOR INSERT
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]));

CREATE POLICY vendors_select ON public.vendors FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]));
CREATE POLICY vendors_write ON public.vendors FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]));

CREATE POLICY expenses_select ON public.expenses FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['treasurer', 'secretary']::app_role[]));
CREATE POLICY expenses_insert ON public.expenses FOR INSERT
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]));
CREATE POLICY expenses_update ON public.expenses FOR UPDATE
  USING (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]));

CREATE POLICY income_entries_select ON public.income_entries FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['treasurer', 'secretary']::app_role[]));
CREATE POLICY income_entries_insert ON public.income_entries FOR INSERT
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]));
CREATE POLICY income_entries_update ON public.income_entries FOR UPDATE
  USING (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]));

-- MAINTENANCE HEADS, BILLS & ITEMS
CREATE POLICY maintenance_heads_select ON public.maintenance_heads FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer', 'resident_owner', 'resident_tenant']::app_role[]));
CREATE POLICY maintenance_heads_write ON public.maintenance_heads FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]));

CREATE POLICY maintenance_bills_select ON public.maintenance_bills FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR flat_id IN (SELECT public.auth_user_flat_ids())
  );
CREATE POLICY maintenance_bills_write ON public.maintenance_bills FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]));

CREATE POLICY maintenance_bill_items_select ON public.maintenance_bill_items FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR EXISTS (
      SELECT 1 FROM public.maintenance_bills b
      WHERE b.id = maintenance_bill_items.bill_id
        AND b.flat_id IN (SELECT public.auth_user_flat_ids())
    )
  );
CREATE POLICY maintenance_bill_items_write ON public.maintenance_bill_items FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]));

-- PAYMENTS, ALLOCATIONS, RECEIPTS, WEBHOOKS
CREATE POLICY payments_select ON public.payments FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR flat_id IN (SELECT public.auth_user_flat_ids())
  );
-- Residents can initiate online payment (status='initiated'); only Treasurer/authorized Secretary can record captured offline payments
CREATE POLICY payments_insert ON public.payments FOR INSERT
  WITH CHECK (
    public.auth_has_society_role(society_id, ARRAY['treasurer', 'secretary']::app_role[])
    OR (
      paid_by_user_id = auth.uid()
      AND payment_status = 'initiated'
      AND (public.auth_is_flat_owner(flat_id) OR public.auth_tenant_can_pay_flat(flat_id))
    )
  );
CREATE POLICY payments_update ON public.payments FOR UPDATE
  USING (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]));

CREATE POLICY payment_allocations_select ON public.payment_allocations FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR EXISTS (
      SELECT 1 FROM public.payments p
      WHERE p.id = payment_allocations.payment_id
        AND p.flat_id IN (SELECT public.auth_user_flat_ids())
    )
  );
CREATE POLICY payment_allocations_insert ON public.payment_allocations FOR INSERT
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['treasurer', 'secretary']::app_role[]));

CREATE POLICY receipts_select ON public.receipts FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR flat_id IN (SELECT public.auth_user_flat_ids())
  );
CREATE POLICY receipts_insert ON public.receipts FOR INSERT
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['treasurer', 'secretary']::app_role[]));

CREATE POLICY payment_webhooks_select ON public.payment_webhooks FOR SELECT
  USING (public.auth_is_super_admin());

-- RENT RECORDS & RENT RECEIPTS (Strictly Owner/Tenant/Secretary/Treasurer/SuperAdmin; Guards excluded)
CREATE POLICY rent_records_select ON public.rent_records FOR SELECT
  USING (
    tenant_user_id = auth.uid()
    OR public.auth_is_flat_owner(flat_id)
    OR public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
  );
CREATE POLICY rent_records_write ON public.rent_records FOR INSERT
  WITH CHECK (
    public.auth_is_flat_owner(flat_id)
    OR public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
  );

CREATE POLICY rent_receipts_select ON public.rent_receipts FOR SELECT
  USING (
    tenant_user_id = auth.uid()
    OR public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR EXISTS (
      SELECT 1 FROM public.rent_records rr
      WHERE rr.id = rent_receipts.rent_record_id AND public.auth_is_flat_owner(rr.flat_id)
    )
  );
CREATE POLICY rent_receipts_insert ON public.rent_receipts FOR INSERT
  WITH CHECK (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR EXISTS (
      SELECT 1 FROM public.rent_records rr
      WHERE rr.id = rent_receipts.rent_record_id AND public.auth_is_flat_owner(rr.flat_id)
    )
  );

-- VISITORS & APPROVALS
CREATE POLICY visitors_select ON public.visitors FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'security_guard']::app_role[])
    OR flat_id IN (SELECT public.auth_user_flat_ids())
  );
CREATE POLICY visitors_insert ON public.visitors FOR INSERT
  WITH CHECK (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'security_guard']::app_role[])
    OR (flat_id IN (SELECT public.auth_user_flat_ids()) AND requested_by_user_id = auth.uid())
  );
CREATE POLICY visitors_update ON public.visitors FOR UPDATE
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'security_guard']::app_role[])
    OR flat_id IN (SELECT public.auth_user_flat_ids())
  )
  WITH CHECK (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'security_guard']::app_role[])
    OR flat_id IN (SELECT public.auth_user_flat_ids())
  );

CREATE POLICY visitor_approvals_select ON public.visitor_approvals FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'security_guard']::app_role[])
    OR flat_id IN (SELECT public.auth_user_flat_ids())
  );
CREATE POLICY visitor_approvals_insert ON public.visitor_approvals FOR INSERT
  WITH CHECK (
    responded_by_user_id = auth.uid()
    AND (flat_id IN (SELECT public.auth_user_flat_ids()) OR public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  );

-- ANNOUNCEMENTS & READS
CREATE POLICY announcements_select ON public.announcements FOR SELECT
  USING (
    public.auth_belongs_to_society(society_id)
    AND (is_published = TRUE AND publish_at <= NOW() OR public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  );
CREATE POLICY announcements_write ON public.announcements FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

CREATE POLICY announcement_reads_all ON public.announcement_reads FOR ALL
  USING (user_id = auth.uid() OR public.auth_is_super_admin())
  WITH CHECK (user_id = auth.uid());

-- COMPLAINTS & UPDATES
CREATE POLICY complaints_select ON public.complaints FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[])
    OR raised_by_user_id = auth.uid()
    OR flat_id IN (SELECT public.auth_user_flat_ids())
  );
CREATE POLICY complaints_insert ON public.complaints FOR INSERT
  WITH CHECK (
    raised_by_user_id = auth.uid()
    AND flat_id IN (SELECT public.auth_user_flat_ids())
    AND public.auth_has_society_role(society_id, ARRAY['resident_owner', 'resident_tenant', 'secretary']::app_role[])
  );
CREATE POLICY complaints_update ON public.complaints FOR UPDATE
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[])
    OR raised_by_user_id = auth.uid()
  )
  WITH CHECK (
    public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[])
    OR raised_by_user_id = auth.uid()
  );

CREATE POLICY complaint_updates_select ON public.complaint_updates FOR SELECT
  USING (
    public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[])
    OR EXISTS (
      SELECT 1 FROM public.complaints c
      WHERE c.id = complaint_updates.complaint_id
        AND (c.raised_by_user_id = auth.uid() OR c.flat_id IN (SELECT public.auth_user_flat_ids()))
    )
  );
CREATE POLICY complaint_updates_insert ON public.complaint_updates FOR INSERT
  WITH CHECK (
    updated_by_user_id = auth.uid()
    AND (
      public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[])
      OR EXISTS (
        SELECT 1 FROM public.complaints c
        WHERE c.id = complaint_updates.complaint_id AND c.raised_by_user_id = auth.uid()
      )
    )
  );

-- DOCUMENTS (Role-based array filter)
CREATE POLICY documents_select ON public.documents FOR SELECT
  USING (
    public.auth_is_super_admin()
    OR (
      public.auth_belongs_to_society(society_id)
      AND EXISTS (
        SELECT 1 FROM public.user_roles ur
        WHERE ur.user_id = auth.uid()
          AND ur.society_id = documents.society_id
          AND ur.is_active = TRUE
          AND ur.role = ANY(documents.allowed_roles)
      )
    )
  );
CREATE POLICY documents_write ON public.documents FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]));

-- NOTIFICATIONS & PREFERENCES
CREATE POLICY notifications_select ON public.notifications FOR SELECT
  USING (user_id = auth.uid() OR public.auth_is_super_admin());
CREATE POLICY notifications_update ON public.notifications FOR UPDATE
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE POLICY notification_preferences_all ON public.notification_preferences FOR ALL
  USING (user_id = auth.uid() OR public.auth_is_super_admin())
  WITH CHECK (user_id = auth.uid());

-- EVENTS, RSVPS, POLLS, OPTIONS, VOTES
CREATE POLICY society_events_select ON public.society_events FOR SELECT
  USING (public.auth_belongs_to_society(society_id));
CREATE POLICY society_events_write ON public.society_events FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

CREATE POLICY event_rsvps_select ON public.event_rsvps FOR SELECT
  USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM public.society_events se
      WHERE se.id = event_rsvps.event_id
        AND public.auth_has_society_role(se.society_id, ARRAY['secretary']::app_role[])
    )
  );
CREATE POLICY event_rsvps_write ON public.event_rsvps FOR ALL
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE POLICY polls_select ON public.polls FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer', 'resident_owner', 'resident_tenant']::app_role[]));
CREATE POLICY polls_write ON public.polls FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

CREATE POLICY poll_options_select ON public.poll_options FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.polls p
      WHERE p.id = poll_options.poll_id AND public.auth_belongs_to_society(p.society_id)
    )
  );
CREATE POLICY poll_options_write ON public.poll_options FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.polls p
      WHERE p.id = poll_options.poll_id AND public.auth_has_society_role(p.society_id, ARRAY['secretary']::app_role[])
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.polls p
      WHERE p.id = poll_options.poll_id AND public.auth_has_society_role(p.society_id, ARRAY['secretary']::app_role[])
    )
  );

CREATE POLICY poll_votes_select ON public.poll_votes FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer', 'resident_owner', 'resident_tenant']::app_role[]));
CREATE POLICY poll_votes_insert ON public.poll_votes FOR INSERT
  WITH CHECK (
    user_id = auth.uid()
    AND public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer', 'resident_owner', 'resident_tenant']::app_role[])
  );

-- COMMUNITY & OPERATIONS TABLES
CREATE POLICY water_tankers_select ON public.water_tankers FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer', 'security_guard']::app_role[]));
CREATE POLICY water_tankers_write ON public.water_tankers FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]));

CREATE POLICY society_assets_select ON public.society_assets FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]));
CREATE POLICY society_assets_write ON public.society_assets FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]));

CREATE POLICY annual_budgets_select ON public.annual_budgets FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer', 'resident_owner']::app_role[]));
CREATE POLICY annual_budgets_write ON public.annual_budgets FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['treasurer']::app_role[]));

CREATE POLICY lost_found_select ON public.lost_found_items FOR SELECT
  USING (public.auth_belongs_to_society(society_id));
CREATE POLICY lost_found_write ON public.lost_found_items FOR ALL
  USING (reported_by_user_id = auth.uid() OR public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_belongs_to_society(society_id));

CREATE POLICY emergency_contacts_select ON public.emergency_contacts FOR SELECT
  USING (public.auth_belongs_to_society(society_id));
CREATE POLICY emergency_contacts_write ON public.emergency_contacts FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

CREATE POLICY sos_alerts_select ON public.sos_alerts FOR SELECT
  USING (
    triggered_by_user_id = auth.uid()
    OR public.auth_has_society_role(society_id, ARRAY['secretary', 'security_guard']::app_role[])
  );
CREATE POLICY sos_alerts_insert ON public.sos_alerts FOR INSERT
  WITH CHECK (triggered_by_user_id = auth.uid() AND public.auth_belongs_to_society(society_id));
CREATE POLICY sos_alerts_update ON public.sos_alerts FOR UPDATE
  USING (public.auth_has_society_role(society_id, ARRAY['secretary', 'security_guard']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary', 'security_guard']::app_role[]));

CREATE POLICY user_feedback_select ON public.user_feedback FOR SELECT
  USING (user_id = auth.uid() OR public.auth_is_super_admin());
CREATE POLICY user_feedback_insert ON public.user_feedback FOR INSERT
  WITH CHECK (user_id = auth.uid());

-- AUDIT LOGS, IMPORT JOBS, IMPORT ERRORS, SYSTEM SETTINGS
CREATE POLICY audit_logs_select ON public.audit_logs FOR SELECT
  USING (
    public.auth_is_super_admin()
    OR (society_id IS NOT NULL AND public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]))
  );

CREATE POLICY import_jobs_select ON public.import_jobs FOR SELECT
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));
CREATE POLICY import_jobs_write ON public.import_jobs FOR ALL
  USING (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  WITH CHECK (public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]));

CREATE POLICY import_errors_select ON public.import_errors FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.import_jobs ij
      WHERE ij.id = import_errors.import_job_id
        AND public.auth_has_society_role(ij.society_id, ARRAY['secretary']::app_role[])
    )
  );

CREATE POLICY system_settings_select ON public.system_settings FOR SELECT
  USING (
    is_public = TRUE
    OR public.auth_is_super_admin()
    OR (society_id IS NOT NULL AND public.auth_has_society_role(society_id, ARRAY['secretary', 'treasurer']::app_role[]))
  );
CREATE POLICY system_settings_write ON public.system_settings FOR ALL
  USING (
    public.auth_is_super_admin()
    OR (society_id IS NOT NULL AND public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  )
  WITH CHECK (
    public.auth_is_super_admin()
    OR (society_id IS NOT NULL AND public.auth_has_society_role(society_id, ARRAY['secretary']::app_role[]))
  );

-- =============================================================================
-- 7. STORAGE BUCKETS & POLICIES
-- =============================================================================
INSERT INTO storage.buckets (id, name, public)
VALUES
  ('society-avatars', 'society-avatars', FALSE),
  ('society-documents', 'society-documents', FALSE),
  ('complaint-photos', 'complaint-photos', FALSE),
  ('visitor-photos', 'visitor-photos', FALSE),
  ('guard-selfies', 'guard-selfies', FALSE),
  ('receipts', 'receipts', FALSE),
  ('announcements', 'announcements', FALSE)
ON CONFLICT (id) DO NOTHING;

CREATE POLICY storage_authenticated_read ON storage.objects FOR SELECT
  TO authenticated
  USING (
    bucket_id IN ('society-avatars', 'society-documents', 'complaint-photos', 'visitor-photos', 'guard-selfies', 'receipts', 'announcements')
  );

CREATE POLICY storage_authenticated_insert ON storage.objects FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id IN ('society-avatars', 'society-documents', 'complaint-photos', 'visitor-photos', 'guard-selfies', 'receipts', 'announcements')
  );
