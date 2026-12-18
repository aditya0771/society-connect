import { serve } from 'https://deno.land/std@0.224.0/http/server.ts';
import { authenticateRequest, corsHeaders, jsonResponse } from '../_shared/supabaseClient.ts';

serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const { user, adminClient } = await authenticateRequest(req);
    const { society_id, bill_id, gateway } = await req.json();

    if (!society_id || !bill_id) {
      return jsonResponse({ error: 'society_id and bill_id are required' }, 400);
    }

    const selectedGateway = gateway ?? 'razorpay';
    const razorpayKeyId = Deno.env.get('RAZORPAY_KEY_ID');
    const razorpaySecret = Deno.env.get('RAZORPAY_KEY_SECRET');

    if (selectedGateway === 'razorpay' && (!razorpayKeyId || !razorpaySecret)) {
      return jsonResponse(
        {
          code: 'GATEWAY_NOT_CONFIGURED',
          message: 'Online payment gateway requires Razorpay/Cashfree credentials configured in Supabase Edge Function secrets. Record Cash/Cheque offline via Treasurer instead.',
        },
        503,
      );
    }

    const { data: bill, error: billErr } = await adminClient
      .from('maintenance_bills')
      .select('id, flat_id, balance_amount, bill_number, status')
      .eq('id', bill_id)
      .eq('society_id', society_id)
      .single();

    if (billErr || !bill) {
      return jsonResponse({ error: 'Maintenance bill not found' }, 404);
    }

    if (bill.status === 'paid' || bill.status === 'cancelled' || Number(bill.balance_amount) <= 0) {
      return jsonResponse({ error: 'Bill has no payable balance' }, 400);
    }

    const amountPaise = Math.round(Number(bill.balance_amount) * 100);
    const basicAuth = btoa(`${razorpayKeyId}:${razorpaySecret}`);

    const orderRes = await fetch('https://api.razorpay.com/v1/orders', {
      method: 'POST',
      headers: {
        Authorization: `Basic ${basicAuth}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        amount: amountPaise,
        currency: 'INR',
        receipt: bill.bill_number,
        notes: { society_id, bill_id, user_id: user.id },
      }),
    });

    if (!orderRes.ok) {
      const errBody = await orderRes.text();
      return jsonResponse({ error: 'Gateway order creation failed', details: errBody }, 502);
    }

    const orderData = await orderRes.json();
    const payNo = `PAY-${Date.now()}`;

    const { data: payment, error: payErr } = await adminClient
      .from('payments')
      .insert({
        society_id,
        flat_id: bill.flat_id,
        paid_by_user_id: user.id,
        payment_number: payNo,
        amount: bill.balance_amount,
        payment_method: 'upi',
        payment_status: 'initiated',
        gateway_name: selectedGateway,
        gateway_order_id: orderData.id,
      })
      .select()
      .single();

    if (payErr) throw payErr;

    await adminClient.from('payment_allocations').insert({
      society_id,
      payment_id: payment.id,
      bill_id: bill.id,
      allocated_amount: bill.balance_amount,
    });

    return jsonResponse({
      payment_id: payment.id,
      gateway: selectedGateway,
      order_id: orderData.id,
      amount_paise: amountPaise,
      currency: 'INR',
      key_id: razorpayKeyId,
    });
  } catch (err) {
    return jsonResponse({ error: err instanceof Error ? err.message : 'Order creation error' }, 500);
  }
});
