import { serve } from 'https://deno.land/std@0.224.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.47.0';

async function verifyHmacSha256(secret: string, body: string, signature: string): Promise<boolean> {
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sigBuf = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(body));
  const expectedHex = Array.from(new Uint8Array(sigBuf))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
  return expectedHex.toLowerCase() === signature.toLowerCase();
}

serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return new Response('Method Not Allowed', { status: 405 });
  }

  const webhookSecret = Deno.env.get('RAZORPAY_WEBHOOK_SECRET');
  if (!webhookSecret) {
    return new Response(JSON.stringify({ error: 'Webhook secret not configured' }), { status: 503 });
  }

  const rawBody = await req.text();
  const signature = req.headers.get('x-razorpay-signature') ?? '';
  const verified = await verifyHmacSha256(webhookSecret, rawBody, signature);

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const adminClient = createClient(supabaseUrl, serviceKey);

  const payload = JSON.parse(rawBody);
  const eventId = payload.event_id ?? payload.payload?.payment?.entity?.id ?? crypto.randomUUID();
  const eventType = payload.event ?? 'unknown';

  const { error: whErr } = await adminClient.from('payment_webhooks').insert({
    gateway_name: 'razorpay',
    event_id: eventId,
    event_type: eventType,
    signature_verified: verified,
    payload,
    processed: false,
  });

  if (whErr) {
    // Duplicate webhook delivery -> idempotent 200
    return new Response(JSON.stringify({ status: 'duplicate_or_ignored' }), { status: 200 });
  }

  if (!verified) {
    return new Response(JSON.stringify({ error: 'Invalid webhook signature' }), { status: 401 });
  }

  if (eventType === 'payment.captured') {
    const entity = payload.payload.payment.entity;
    const orderId = entity.order_id;
    const gatewayPaymentId = entity.id;

    const { data: payment } = await adminClient
      .from('payments')
      .select('id, society_id, flat_id, amount, payment_method')
      .eq('gateway_order_id', orderId)
      .single();

    if (payment) {
      await adminClient
        .from('payments')
        .update({
          payment_status: 'captured',
          gateway_payment_id: gatewayPaymentId,
          transaction_reference: gatewayPaymentId,
        })
        .eq('id', payment.id);

      const { data: allocs } = await adminClient
        .from('payment_allocations')
        .select('bill_id, allocated_amount')
        .eq('payment_id', payment.id);

      for (const alloc of allocs ?? []) {
        const { data: bill } = await adminClient
          .from('maintenance_bills')
          .select('id, paid_amount, total_amount, billing_month')
          .eq('id', alloc.bill_id)
          .single();

        if (bill) {
          const newPaid = Number(bill.paid_amount) + Number(alloc.allocated_amount);
          await adminClient
            .from('maintenance_bills')
            .update({
              paid_amount: newPaid,
              status: newPaid >= Number(bill.total_amount) ? 'paid' : 'partially_paid',
            })
            .eq('id', bill.id);
        }
      }

      await adminClient
        .from('payment_webhooks')
        .update({ processed: true, processed_at: new Date().toISOString() })
        .eq('gateway_name', 'razorpay')
        .eq('event_id', eventId);
    }
  }

  return new Response(JSON.stringify({ ok: true }), { status: 200 });
});
