-- =============================================================================
-- SocietyConnect - Development Environment Sample Seed Data ONLY
-- DO NOT run this script against production databases.
-- =============================================================================

DO $$
DECLARE
  v_soc_id UUID := '11111111-1111-1111-1111-111111111111';
  v_bld_id UUID := '22222222-2222-2222-2222-222222222222';
  v_wing_a UUID := '33333333-3333-3333-3333-333333333331';
  v_wing_b UUID := '33333333-3333-3333-3333-333333333332';
BEGIN
  INSERT INTO public.societies (
    id, name, registration_number, address_line1, city, state, pincode,
    contact_email, contact_phone, maintenance_due_day, late_fee_type, late_fee_value
  ) VALUES (
    v_soc_id,
    'Sahyadri Heights Co-operative Housing Society Ltd.',
    'MH/PUN/HSG/2021/48921',
    'Plot 42, Baner Road, Near Balewadi High Street',
    'Pune',
    'Maharashtra',
    '411045',
    'office@sahyadriheights.in',
    '+919820000001',
    10,
    'fixed',
    150.00
  ) ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.buildings (id, society_id, name, code, total_floors)
  VALUES (v_bld_id, v_soc_id, 'Tower One', 'T1', 12)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.wings (id, society_id, building_id, name, code)
  VALUES
    (v_wing_a, v_soc_id, v_bld_id, 'Wing A', 'A'),
    (v_wing_b, v_soc_id, v_bld_id, 'Wing B', 'B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.flats (society_id, building_id, wing_id, flat_number, floor_number, bhk_type, carpet_area_sqft, occupancy_status)
  VALUES
    (v_soc_id, v_bld_id, v_wing_a, 'A-101', 1, '2BHK', 920, 'owner_occupied'),
    (v_soc_id, v_bld_id, v_wing_a, 'A-102', 1, '2BHK', 920, 'tenant_occupied'),
    (v_soc_id, v_bld_id, v_wing_a, 'A-201', 2, '3BHK', 1280, 'vacant'),
    (v_soc_id, v_bld_id, v_wing_b, 'B-101', 1, '3BHK', 1310, 'owner_occupied')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.parking_slots (society_id, building_id, slot_number, vehicle_type, floor_or_zone, monthly_charge, is_visitor_slot)
  VALUES
    (v_soc_id, v_bld_id, 'P-4W-01', 'four_wheeler', 'Basement 1', 500, FALSE),
    (v_soc_id, v_bld_id, 'P-2W-01', 'two_wheeler', 'Stilt', 150, FALSE),
    (v_soc_id, v_bld_id, 'P-VIS-01', 'visitor', 'Surface Gate', 0, TRUE)
  ON CONFLICT DO NOTHING;

  INSERT INTO public.emergency_contacts (society_id, label, category, phone, is_24x7)
  VALUES
    (v_soc_id, 'Main Gate Security Desk', 'Security', '+919820000099', TRUE),
    (v_soc_id, 'Lift Emergency Helpline', 'Lift', '1800-22-4545', TRUE),
    (v_soc_id, 'Local Police Station (Baner)', 'Police', '100', TRUE),
    (v_soc_id, 'Fire Brigade', 'Fire', '101', TRUE),
    (v_soc_id, 'Ambulance', 'Medical', '108', TRUE)
  ON CONFLICT DO NOTHING;
END;
$$;
