import { serve } from 'https://deno.land/std@0.224.0/http/server.ts';
import { authenticateRequest, corsHeaders, jsonResponse } from '../_shared/supabaseClient.ts';

serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const { user, adminClient } = await authenticateRequest(req);
    const { target_user_id, society_id, role, action } = await req.json();

    if (!target_user_id || !role || !['grant', 'revoke'].includes(action)) {
      return jsonResponse({ error: 'target_user_id, role, and action (grant|revoke) required' }, 400);
    }

    const { data: callerRoles } = await adminClient
      .from('user_roles')
      .select('role, society_id')
      .eq('user_id', user.id)
      .eq('is_active', true);

    const isSuperAdmin = (callerRoles ?? []).some((r) => r.role === 'super_admin');
    const isSecretaryOfSociety = (callerRoles ?? []).some(
      (r) => r.role === 'secretary' && r.society_id === society_id,
    );

    if (role === 'super_admin') {
      if (!isSuperAdmin) {
        return jsonResponse({ error: 'Only an allowlisted Super Admin can manage super_admin roles' }, 403);
      }
      const { data: targetAuth } = await adminClient.auth.admin.getUserById(target_user_id);
      const email = targetAuth.user?.email?.toLowerCase() ?? '';
      const { data: allow } = await adminClient
        .from('admin_allowlist')
        .select('id')
        .ilike('email', email)
        .eq('is_active', true)
        .maybeSingle();

      if (!allow) {
        return jsonResponse({ error: 'Target email is not in admin_allowlist' }, 403);
      }
    } else if (!isSuperAdmin && !isSecretaryOfSociety) {
      return jsonResponse({ error: 'Forbidden' }, 403);
    }

    if (action === 'grant') {
      const { error } = await adminClient.from('user_roles').upsert({
        user_id: target_user_id,
        society_id: role === 'super_admin' ? null : society_id,
        role,
        is_active: true,
        granted_by: user.id,
        revoked_at: null,
      });
      if (error) throw error;
    } else {
      const query = adminClient
        .from('user_roles')
        .update({ is_active: false, revoked_at: new Date().toISOString() })
        .eq('user_id', target_user_id)
        .eq('role', role);

      if (role !== 'super_admin' && society_id) {
        query.eq('society_id', society_id);
      }
      const { error } = await query;
      if (error) throw error;
    }

    return jsonResponse({ ok: true, action, role, target_user_id });
  } catch (err) {
    return jsonResponse({ error: err instanceof Error ? err.message : 'Role update failed' }, 500);
  }
});
