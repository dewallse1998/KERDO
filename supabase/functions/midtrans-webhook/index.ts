import { createClient } from "npm:@supabase/supabase-js@2";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

async function sha512Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-512", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}
async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}
function constantTimeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") return json({ error: "method_not_allowed" }, 405);
  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const serverKey = Deno.env.get("MIDTRANS_SERVER_KEY");
  const merchantId = Deno.env.get("MIDTRANS_MERCHANT_ID");
  const production = Deno.env.get("MIDTRANS_IS_PRODUCTION") === "true";
  if (!url || !serviceKey || !serverKey || (production && !merchantId)) return json({ error: "webhook_not_configured" }, 503);

  const raw = await request.text();
  let event: Record<string, unknown>;
  try { event = JSON.parse(raw); } catch { return json({ error: "invalid_json" }, 400); }
  const orderId = String(event.order_id ?? "");
  const statusCode = String(event.status_code ?? "");
  const grossAmount = String(event.gross_amount ?? "");
  const signature = String(event.signature_key ?? "");
  if (!orderId || !statusCode || !grossAmount || !signature) return json({ error: "invalid_notification" }, 400);

  const expected = await sha512Hex(orderId + statusCode + grossAmount + serverKey);
  if (!constantTimeEqual(expected, signature.toLowerCase())) return json({ error: "invalid_signature" }, 401);
  if (merchantId && event.merchant_id !== merchantId) return json({ error: "merchant_mismatch" }, 403);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: intent, error } = await admin.from("kerdo_payment_intents")
    .select("provider_order_id,amount_idr,status").eq("provider_order_id", orderId).maybeSingle();
  if (error || !intent) return json({ error: "payment_reference_not_found" }, 404);
  if (Number(grossAmount) !== Number(intent.amount_idr)) return json({ error: "amount_mismatch" }, 400);

  const transactionStatus = String(event.transaction_status ?? "");
  const fraudStatus = String(event.fraud_status ?? "");
  let nextStatus = "pending";
  if (transactionStatus === "settlement" || (transactionStatus === "capture" && fraudStatus === "accept")) nextStatus = "paid";
  else if (transactionStatus === "deny" || transactionStatus === "cancel") nextStatus = "failed";
  else if (transactionStatus === "expire") nextStatus = "expired";
  else if (transactionStatus === "refund" || transactionStatus === "partial_refund") nextStatus = "refunded";

  const fingerprint = await sha256Hex(raw);
  const { error: applyError } = await admin.rpc("kerdo_apply_midtrans_notification", {
    p_order_id: orderId,
    p_event_fingerprint: fingerprint,
    p_next_status: nextStatus,
    p_provider_transaction_id: event.transaction_id ? String(event.transaction_id) : null,
  });
  if (applyError) return json({ error: "notification_processing_failed" }, 500);
  return json({ status: "ok" });
});
