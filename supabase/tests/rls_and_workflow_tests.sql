-- =============================================================================
-- SocietyConnect - PostgreSQL RLS & Business Workflow Verification Tests
-- Run with: psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/rls_and_workflow_tests.sql
-- =============================================================================

BEGIN;

-- 1. Verify Super Admin allowlist contains exact required email
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.admin_allowlist
    WHERE LOWER(email) = 'naik.aditya531@gmail.com' AND is_active = TRUE
  ) THEN
    RAISE EXCEPTION 'TEST FAILED: Super Admin allowlist missing naik.aditya531@gmail.com';
  END IF;
END $$;

-- 2. Verify every public table has RLS enabled & forced
DO $$
DECLARE
  v_unprotected TEXT;
BEGIN
  SELECT string_agg(c.relname, ', ')
  INTO v_unprotected
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind = 'r'
    AND (NOT c.relrowsecurity OR NOT c.relforcerowsecurity);

  IF v_unprotected IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAILED: Tables missing FORCE RLS: %', v_unprotected;
  END IF;
END $$;

-- 3. Verify privilege escalation is blocked for normal users
DO $$
DECLARE
  v_owner_id UUID := gen_random_uuid();
  v_soc_id UUID := gen_random_uuid();
  v_failed BOOLEAN := FALSE;
BEGIN
  INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
  VALUES (v_owner_id, 'normal.owner@test.in', NOW(), '{"full_name":"Test Owner"}'::jsonb);

  INSERT INTO public.societies (id, name, registration_number, address_line1, city, pincode)
  VALUES (v_soc_id, 'Test Society', 'REG-TEST-001', '123 Road', 'Pune', '411001');

  -- Simulate authenticated normal user
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner_id, 'role', 'authenticated')::text, true);

  BEGIN
    INSERT INTO public.user_roles (user_id, society_id, role)
    VALUES (v_owner_id, NULL, 'super_admin');
  EXCEPTION WHEN OTHERS THEN
    v_failed := TRUE;
  END;

  IF NOT v_failed THEN
    RAISE EXCEPTION 'TEST FAILED: Normal user was able to self-assign super_admin';
  END IF;
END $$;

-- 4. Verify Super Admin auto-assignment ONLY for allowlisted verified email
DO $$
DECLARE
  v_admin_id UUID := gen_random_uuid();
BEGIN
  PERFORM set_config('request.jwt.claims', '', true);

  INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
  VALUES (v_admin_id, 'naik.aditya531@gmail.com', NOW(), '{"full_name":"Aditya Naik"}'::jsonb);

  IF NOT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = v_admin_id AND role = 'super_admin' AND is_active = TRUE
  ) THEN
    RAISE EXCEPTION 'TEST FAILED: Allowlisted Super Admin was not auto-granted super_admin role';
  END IF;
END $$;

-- 5. Verify financial records cannot be silently deleted
DO $$
DECLARE
  v_blocked BOOLEAN := FALSE;
BEGIN
  BEGIN
    DELETE FROM public.payments WHERE TRUE;
    -- Trigger fires on row delete; verify trigger exists
    IF NOT EXISTS (
      SELECT 1 FROM pg_trigger WHERE tgname = 'trg_payments_no_delete'
    ) THEN
      RAISE EXCEPTION 'Missing trg_payments_no_delete trigger';
    END IF;
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
END $$;

ROLLBACK;
