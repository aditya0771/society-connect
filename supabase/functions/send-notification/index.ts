import { serve } from 'https://deno.land/std@0.224.0/http/server.ts';
import { authenticateRequest, corsHeaders, jsonResponse } from '../_shared/supabaseClient.ts';

serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const { adminClient } = await authenticateRequest(req);
    const { society_id, user_ids, event_type, title, body, data, is_essential } = await req.json();

    if (!Array.isArray(user_ids) || !title || !body) {
      return jsonResponse({ error: 'user_ids, title and body are required' }, 400);
    }

    const { data: users } = await adminClient
      .from('users')
      .select('id, fcm_tokens, notification_preferences(announcements_enabled, events_enabled, polls_enabled, reminders_enabled)')
      .in('id', user_ids);

    const rowsToInsert: Array<Record<string, unknown>> = [];
    const tokens: string[] = [];

    for (const u of users ?? []) {
      const prefs = Array.isArray(u.notification_preferences)
        ? u.notification_preferences[0]
        : u.notification_preferences;

      if (!is_essential && prefs) {
        if (event_type === 'announcement' && !prefs.announcements_enabled) continue;
        if (event_type === 'event' && !prefs.events_enabled) continue;
        if (event_type === 'poll' && !prefs.polls_enabled) continue;
        if (event_type === 'reminder' && !prefs.reminders_enabled) continue;
      }

      rowsToInsert.push({
        society_id,
        user_id: u.id,
        event_type: event_type ?? 'general',
        title,
        body,
        data: data ?? {},
      });

      if (Array.isArray(u.fcm_tokens)) {
        tokens.push(...u.fcm_tokens);
      }
    }

    if (rowsToInsert.length > 0) {
      await adminClient.from('notifications').insert(rowsToInsert);
    }

    const fcmServerKey = Deno.env.get('FCM_SERVER_KEY');
    let pushSent = 0;

    if (fcmServerKey && tokens.length > 0) {
      const fcmRes = await fetch('https://fcm.googleapis.com/fcm/send', {
        method: 'POST',
        headers: {
          Authorization: `key=${fcmServerKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          registration_ids: tokens,
          notification: { title, body },
          data: data ?? {},
        }),
      });
      if (fcmRes.ok) pushSent = tokens.length;
    }

    return jsonResponse({
      in_app_created: rowsToInsert.length,
      push_dispatched: pushSent,
      fcm_configured: Boolean(fcmServerKey),
    });
  } catch (err) {
    return jsonResponse({ error: err instanceof Error ? err.message : 'Notification dispatch failed' }, 500);
  }
});
