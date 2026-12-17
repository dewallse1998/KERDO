import {
  classifyMidtransPaymentStatus,
  isExactIdrAmount,
  merchantMatches,
  verifyMidtransSignature,
} from "./security.ts";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)]
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

function optionalText(value: unknown): string | null {
  return typeof value === "string" || typeof value === "number"
    ? String(value)
    : null;
}

export type WebhookDependencies = {
  getEnv: (name: string) => string | undefined;
  createAdmin: (url: string, serviceKey: string) => any;
};

function defaultSupabaseSecret(dependencies: WebhookDependencies): string | undefined {
  const bundle = dependencies.getEnv("SUPABASE_SECRET_KEYS");
  if (bundle) {
    try {
      const keys = JSON.parse(bundle) as Record<string, unknown>;
      const key = keys.default;
      if (typeof key === "string" && key.length > 0) return key;
    } catch {
      // Ignore a malformed key bundle and try the direct/legacy compatibility names.
    }
  }
  return dependencies.getEnv("SUPABASE_SECRET_KEY") ??
    dependencies.getEnv("SUPABASE_SERVICE_ROLE_KEY");
}

export async function handleMidtransWebhook(
  request: Request,
  dependencies: WebhookDependencies,
): Promise<Response> {
  if (request.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const url = dependencies.getEnv("SUPABASE_URL");
  const serviceKey = defaultSupabaseSecret(dependencies);
  const serverKey = dependencies.getEnv("MIDTRANS_SERVER_KEY");
  // Midtrans now separates API authorization from notification-signature verification.
  // Existing merchants retain a fallback while migrating to the separate key.
  const signatureKey = dependencies.getEnv("MIDTRANS_SIGNATURE_KEY") ?? serverKey;
  const merchantId = dependencies.getEnv("MIDTRANS_MERCHANT_ID") || undefined;
  const production = dependencies.getEnv("MIDTRANS_IS_PRODUCTION") === "true";
  if (!url || !serviceKey || !serverKey || !signatureKey || (production && !merchantId)) {
    return json({ error: "webhook_not_configured" }, 503);
  }

  const raw = await request.text();
  if (raw.length > 65_536) return json({ error: "notification_too_large" }, 413);

  let event: Record<string, unknown>;
  try {
    const parsed: unknown = JSON.parse(raw);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return json({ error: "invalid_json" }, 400);
    }
    event = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  if (!(await verifyMidtransSignature(event, signatureKey))) {
    return json({ error: "invalid_signature" }, 401);
  }
  if (!merchantMatches(event, merchantId, production)) {
    return json({ error: "merchant_mismatch" }, 403);
  }

  const orderId = String(event.order_id);
  const grossAmount = String(event.gross_amount);
  const transactionStatus = optionalText(event.transaction_status);
  if (!transactionStatus) return json({ error: "invalid_notification" }, 400);

  const admin = dependencies.createAdmin(url, serviceKey);
  const { data: intent, error } = await admin.from("kerdo_payment_intents")
    .select("provider_order_id,amount_idr,status")
    .eq("provider_order_id", orderId)
    .maybeSingle();
  if (error || !intent) return json({ error: "payment_reference_not_found" }, 404);
  if (!isExactIdrAmount(grossAmount, intent.amount_idr)) {
    return json({ error: "amount_mismatch" }, 400);
  }

  const fingerprint = await sha256Hex(raw);
  const providerTransactionId = optionalText(event.transaction_id);

  if (transactionStatus === "refund" || transactionStatus === "partial_refund") {
    const { error: reviewError } = await admin.rpc("kerdo_record_midtrans_refund_review", {
      p_order_id: orderId,
      p_event_fingerprint: fingerprint,
      p_transaction_status: transactionStatus,
      p_provider_transaction_id: providerTransactionId,
      p_gross_amount: grossAmount,
      p_provider_refund_amount: optionalText(event.refund_amount),
    });
    if (reviewError) return json({ error: "refund_review_recording_failed" }, 500);
    return json({ status: "refund_received_needs_reconciliation" });
  }

  const nextStatus = classifyMidtransPaymentStatus(
    transactionStatus,
    optionalText(event.fraud_status) ?? "",
  );
  const { error: applyError } = await admin.rpc("kerdo_apply_midtrans_notification", {
    p_order_id: orderId,
    p_event_fingerprint: fingerprint,
    p_next_status: nextStatus,
    p_provider_transaction_id: providerTransactionId,
  });
  if (applyError) return json({ error: "notification_processing_failed" }, 500);

  return json({ status: "ok" });
}
