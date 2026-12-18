import { serve } from 'https://deno.land/std@0.224.0/http/server.ts';
import { authenticateRequest, corsHeaders, jsonResponse } from '../_shared/supabaseClient.ts';

type EntityType =
  | 'owners'
  | 'tenants'
  | 'secretaries'
  | 'treasurers'
  | 'security_guards'
  | 'flats'
  | 'parking'
  | 'maintenance';

interface ImportPayload {
  society_id: string;
  entity_type: EntityType;
  file_name: string;
  file_format: 'xlsx' | 'xls' | 'csv';
  column_mapping: Record<string, string>;
  rows: Array<Record<string, unknown>>;
  dry_run?: boolean;
}

const INDIAN_MOBILE_RE = /^(?:\+91|91|0)?([6-9]\d{9})$/;
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function normalizeMobile(raw: unknown): string | null {
  const val = String(raw ?? '').trim().replace(/[\s-]/g, '');
  const m = val.match(INDIAN_MOBILE_RE);
  return m ? `+91${m[1]}` : null;
}

serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const { user, adminClient } = await authenticateRequest(req);
    const body = (await req.json()) as ImportPayload;

    if (!body.society_id || !body.entity_type || !Array.isArray(body.rows)) {
      return jsonResponse({ error: 'society_id, entity_type and rows are required' }, 400);
    }

    // Verify caller is Super Admin or Secretary of this society
    const { data: roles } = await adminClient
      .from('user_roles')
      .select('role, society_id')
      .eq('user_id', user.id)
      .eq('is_active', true);

    const authorized = (roles ?? []).some(
      (r) => r.role === 'super_admin' || (r.role === 'secretary' && r.society_id === body.society_id),
    );
    if (!authorized) {
      return jsonResponse({ error: 'Forbidden: Secretary or Super Admin role required' }, 403);
    }

    const errors: Array<{ row_number: number; field_name: string; error_message: string; raw_row: Record<string, unknown> }> = [];
    const seenKeys = new Set<string>();
    const seenPhones = new Set<string>();
    const seenEmails = new Set<string>();
    const validRows: Array<Record<string, unknown>> = [];

    body.rows.forEach((rawRow, idx) => {
      const rowNum = idx + 1;
      const mapped: Record<string, unknown> = {};
      for (const [targetField, sourceCol] of Object.entries(body.column_mapping ?? {})) {
        mapped[targetField] = rawRow[sourceCol] ?? rawRow[targetField];
      }

      if (body.entity_type === 'flats') {
        const flatNo = String(mapped.flat_number ?? '').trim();
        const buildingCode = String(mapped.building_code ?? 'T1').trim();
        if (!flatNo) {
          errors.push({ row_number: rowNum, field_name: 'flat_number', error_message: 'Flat number is mandatory', raw_row: rawRow });
          return;
        }
        const dupKey = `${buildingCode}:${flatNo}`.toUpperCase();
        if (seenKeys.has(dupKey)) {
          errors.push({ row_number: rowNum, field_name: 'flat_number', error_message: `Duplicate flat ${flatNo} in upload`, raw_row: rawRow });
          return;
        }
        seenKeys.add(dupKey);
        validRows.push({ ...mapped, flat_number: flatNo, building_code: buildingCode });
      } else if (body.entity_type === 'parking') {
        const slot = String(mapped.slot_number ?? '').trim();
        const vType = String(mapped.vehicle_type ?? 'four_wheeler').trim().toLowerCase();
        if (!slot) {
          errors.push({ row_number: rowNum, field_name: 'slot_number', error_message: 'Parking slot number is mandatory', raw_row: rawRow });
          return;
        }
        if (!['two_wheeler', 'four_wheeler', 'visitor', 'ev_charging'].includes(vType)) {
          errors.push({ row_number: rowNum, field_name: 'vehicle_type', error_message: `Invalid vehicle_type: ${vType}`, raw_row: rawRow });
          return;
        }
        if (seenKeys.has(slot.toUpperCase())) {
          errors.push({ row_number: rowNum, field_name: 'slot_number', error_message: `Duplicate slot ${slot}`, raw_row: rawRow });
          return;
        }
        seenKeys.add(slot.toUpperCase());
        validRows.push({ ...mapped, slot_number: slot, vehicle_type: vType });
      } else if (body.entity_type === 'maintenance') {
        const flatNo = String(mapped.flat_number ?? '').trim();
        const amount = Number(mapped.amount ?? 0);
        if (!flatNo || Number.isNaN(amount) || amount <= 0) {
          errors.push({ row_number: rowNum, field_name: 'amount', error_message: 'Valid flat_number and positive amount are required', raw_row: rawRow });
          return;
        }
        validRows.push({ ...mapped, flat_number: flatNo, amount });
      } else {
        // Member roles: owners, tenants, secretaries, treasurers, security_guards
        const fullName = String(mapped.full_name ?? '').trim();
        const email = String(mapped.email ?? '').trim().toLowerCase();
        const mobile = normalizeMobile(mapped.phone);
        if (!fullName) {
          errors.push({ row_number: rowNum, field_name: 'full_name', error_message: 'Full name is mandatory', raw_row: rawRow });
          return;
        }
        if (!mobile) {
          errors.push({ row_number: rowNum, field_name: 'phone', error_message: 'Invalid Indian mobile number (10 digits starting 6-9)', raw_row: rawRow });
          return;
        }
        if (email && !EMAIL_RE.test(email)) {
          errors.push({ row_number: rowNum, field_name: 'email', error_message: 'Invalid email address format', raw_row: rawRow });
          return;
        }
        if (seenPhones.has(mobile)) {
          errors.push({ row_number: rowNum, field_name: 'phone', error_message: 'Duplicate member mobile number in file', raw_row: rawRow });
          return;
        }
        if (email && seenEmails.has(email)) {
          errors.push({ row_number: rowNum, field_name: 'email', error_message: 'Duplicate member email in file', raw_row: rawRow });
          return;
        }
        seenPhones.add(mobile);
        if (email) seenEmails.add(email);
        validRows.push({ ...mapped, full_name: fullName, email: email || null, phone: mobile });
      }
    });

    const jobStatus = body.dry_run
      ? (errors.length > 0 ? 'validated_with_errors' : 'ready')
      : (errors.length > 0 ? 'validated_with_errors' : 'completed');

    const { data: job, error: jobErr } = await adminClient
      .from('import_jobs')
      .insert({
        society_id: body.society_id,
        uploaded_by: user.id,
        entity_type: body.entity_type,
        file_name: body.file_name,
        file_format: body.file_format,
        column_mapping: body.column_mapping ?? {},
        total_rows: body.rows.length,
        valid_rows: validRows.length,
        error_rows: errors.length,
        imported_rows: 0,
        status: jobStatus,
      })
      .select()
      .single();

    if (jobErr) throw jobErr;

    if (errors.length > 0) {
      await adminClient.from('import_errors').insert(
        errors.map((e) => ({
          import_job_id: job.id,
          row_number: e.row_number,
          raw_row: e.raw_row,
          field_name: e.field_name,
          error_message: e.error_message,
        })),
      );
    }

    // Never import unvalidated or error-containing batches into production
    if (body.dry_run || errors.length > 0) {
      return jsonResponse({
        job_id: job.id,
        status: jobStatus,
        total_rows: body.rows.length,
        valid_rows: validRows.length,
        error_rows: errors.length,
        imported_rows: 0,
        errors,
      });
    }

    // Perform safe entity import
    let importedCount = 0;
    if (body.entity_type === 'flats') {
      const { data: buildings } = await adminClient
        .from('buildings')
        .select('id, code')
        .eq('society_id', body.society_id);
      const bMap = new Map((buildings ?? []).map((b) => [b.code.toUpperCase(), b.id]));
      const defaultBuildingId = buildings?.[0]?.id;

      for (const row of validRows) {
        const bId = bMap.get(String(row.building_code).toUpperCase()) ?? defaultBuildingId;
        if (!bId) throw new Error('No building found for society');
        const { error: insErr } = await adminClient.from('flats').upsert({
          society_id: body.society_id,
          building_id: bId,
          flat_number: row.flat_number,
          floor_number: Number(row.floor_number ?? 0),
          bhk_type: String(row.bhk_type ?? '2BHK'),
          carpet_area_sqft: row.carpet_area_sqft ? Number(row.carpet_area_sqft) : null,
        }, { onConflict: 'society_id,building_id,wing_id,flat_number' });
        if (insErr) throw insErr;
        importedCount++;
      }
    } else if (body.entity_type === 'parking') {
      for (const row of validRows) {
        const { error: insErr } = await adminClient.from('parking_slots').upsert({
          society_id: body.society_id,
          slot_number: row.slot_number,
          vehicle_type: row.vehicle_type,
          floor_or_zone: String(row.floor_or_zone ?? 'Ground'),
          monthly_charge: Number(row.monthly_charge ?? 0),
          is_visitor_slot: row.vehicle_type === 'visitor',
        }, { onConflict: 'society_id,slot_number' });
        if (insErr) throw insErr;
        importedCount++;
      }
    } else {
      // Member records: invite/create auth user or attach role safely
      const roleMap: Record<string, string> = {
        owners: 'resident_owner',
        tenants: 'resident_tenant',
        secretaries: 'secretary',
        treasurers: 'treasurer',
        security_guards: 'security_guard',
      };
      const targetRole = roleMap[body.entity_type];

      for (const row of validRows) {
        const { data: existingUser } = await adminClient
          .from('users')
          .select('id')
          .or(`phone.eq.${row.phone}${row.email ? `,email.eq.${row.email}` : ''}`)
          .maybeSingle();

        let targetUserId = existingUser?.id;
        if (!targetUserId && row.email) {
          const { data: createdAuth, error: authErr } = await adminClient.auth.admin.createUser({
            email: String(row.email),
            phone: String(row.phone),
            email_confirm: false,
            user_metadata: { full_name: row.full_name },
          });
          if (authErr) throw authErr;
          targetUserId = createdAuth.user.id;
        }

        if (targetUserId && targetRole) {
          await adminClient.from('user_roles').upsert({
            user_id: targetUserId,
            society_id: body.society_id,
            role: targetRole,
            is_active: true,
            granted_by: user.id,
          });
          importedCount++;
        }
      }
    }

    await adminClient
      .from('import_jobs')
      .update({
        imported_rows: importedCount,
        status: 'completed',
        completed_at: new Date().toISOString(),
      })
      .eq('id', job.id);

    return jsonResponse({
      job_id: job.id,
      status: 'completed',
      total_rows: body.rows.length,
      valid_rows: validRows.length,
      error_rows: 0,
      imported_rows: importedCount,
      errors: [],
    });
  } catch (err) {
    return jsonResponse({ error: err instanceof Error ? err.message : 'Import failed' }, 500);
  }
});
