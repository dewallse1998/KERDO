import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (request.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const serverKey = Deno.env.get("MIDTRANS_SERVER_KEY");
  const production = Deno.env.get("MIDTRANS_IS_PRODUCTION") === "true";
  const merchantId = Deno.env.get("MIDTRANS_MERCHANT_ID");
  if (!url || !anonKey || !serviceKey || !serverKey || (production && !merchantId)) return json({ error: "payment_not_configured" }, 503);

  const bearer = request.headers.get("Authorization") ?? "";
  const token = bearer.replace(/^Bearer\s+/i, "");
  if (!token || token === bearer) return json({ error: "unauthorized" }, 401);

  const authClient = createClient(url, anonKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: authData, error: authError } = await authClient.auth.getUser(token);
  if (authError || !authData.user) return json({ error: "unauthorized" }, 401);

  let body: { booking_id?: string };
  try { body = await request.json(); } catch { return json({ error: "invalid_json" }, 400); }
  if (!body.booking_id || typeof body.booking_id !== "string") return json({ error: "booking_id_required" }, 400);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: booking, error: bookingError } = await admin.from("kerdo_bookings")
    .select("booking_id,customer_user_id,customer_total_idr,payment_status,status")
    .eq("booking_id", body.booking_id).maybeSingle();
  if (bookingError || !booking) return json({ error: "booking_not_found" }, 404);
  if (booking.customer_user_id !== authData.user.id) return json({ error: "forbidden" }, 403);
  if (booking.payment_status === "paid") return json({ error: "already_paid" }, 409);
  if (booking.status !== "accepted") return json({ error: "booking_not_accepted" }, 409);

  const { data: existing } = await admin.from("kerdo_payment_intents")
    .select("payment_intent_id,provider_order_id,amount_idr,checkout_url,status")
    .eq("booking_id", booking.booking_id).eq("status", "pending").maybeSingle();
  if (existing?.status === "pending") {
    await admin.from("kerdo_bookings").update({ payment_status: "pending" }).eq("booking_id", booking.booking_id);
    return json({ payment_intent_id: existing.payment_intent_id, checkout_url: existing.checkout_url, amount_idr: existing.amount_idr });
  }
  if (existing && existing.status !== "pending") return json({ error: "payment_attempt_already_final" }, 409);

  const amount = Number(booking.customer_total_idr);
  if (!Number.isSafeInteger(amount) || amount <= 0) return json({ error: "invalid_booking_amount" }, 500);
  const orderId = `kerdo-${crypto.randomUUID()}`;
  const endpoint = production
    ? "https://app.midtrans.com/snap/v1/transactions"
    : "https://app.sandbox.midtrans.com/snap/v1/transactions";
  const credentials = btoa(`${serverKey}:`);
  const midtransResponse = await fetch(endpoint, {
    method: "POST",
    headers: { "Authorization": `Basic ${credentials}`, "Content-Type": "application/json", "Accept": "application/json" },
    body: JSON.stringify({
      transaction_details: { order_id: orderId, gross_amount: amount },
      customer_details: { email: authData.user.email ?? undefined },
      item_details: [{ id: booking.booking_id, price: amount, quantity: 1, name: "Layanan Kerdo" }],
    }),
  });
  const gateway = await midtransResponse.json().catch(() => ({}));
  if (!midtransResponse.ok || typeof gateway.redirect_url !== "string") {
    return json({ error: "gateway_rejected_request" }, 502);
  }

  const { data: intent, error: insertError } = await admin.from("kerdo_payment_intents").insert({
    booking_id: booking.booking_id,
    customer_user_id: authData.user.id,
    provider: "midtrans",
    provider_order_id: orderId,
    amount_idr: amount,
    checkout_url: gateway.redirect_url,
    status: "pending",
  }).select("payment_intent_id,amount_idr,checkout_url").single();

  if (insertError || !intent) {
    const { data: concurrentIntent } = await admin.from("kerdo_payment_intents")
      .select("payment_intent_id,amount_idr,checkout_url,status")
      .eq("booking_id", booking.booking_id).eq("status", "pending").maybeSingle();
    if (concurrentIntent?.status === "pending") {
      return json({ payment_intent_id: concurrentIntent.payment_intent_id, amount_idr: concurrentIntent.amount_idr, checkout_url: concurrentIntent.checkout_url });
    }
    return json({ error: "payment_intent_persist_failed" }, 500);
  }
  const { error: bookingUpdateError } = await admin.from("kerdo_bookings")
    .update({ payment_status: "pending" }).eq("booking_id", booking.booking_id);
  if (bookingUpdateError) return json({ error: "payment_state_sync_failed" }, 500);
  return json(intent);
});
