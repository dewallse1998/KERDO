import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

type OpenIntent = {
  payment_intent_id: string;
  provider_order_id: string;
  amount_idr: number;
  checkout_url: string | null;
  status: "creating" | "pending";
  created_at: string;
};

function validCheckoutUrl(value: unknown, production: boolean): value is string {
  if (typeof value !== "string") return false;
  try {
    const parsed = new URL(value);
    const expectedHost = production
      ? "app.midtrans.com"
      : "app.sandbox.midtrans.com";
    return parsed.protocol === "https:" && parsed.hostname === expectedHost;
  } catch {
    return false;
  }
}

type OpenIntentQueryClient = {
  from: (table: string) => {
    select: (columns: string) => {
      eq: (column: string, value: string) => {
        in: (column: string, values: string[]) => {
          maybeSingle: () => Promise<{ data: unknown; error: unknown }>;
        };
      };
    };
  };
};

async function findOpenIntent(
  admin: unknown,
  bookingId: string,
): Promise<{ data: OpenIntent | null; error: unknown }> {
  const client = admin as OpenIntentQueryClient;
  const { data, error } = await client.from("kerdo_payment_intents")
    .select("payment_intent_id,provider_order_id,amount_idr,checkout_url,status,created_at")
    .eq("booking_id", bookingId)
    .in("status", ["creating", "pending"])
    .maybeSingle();
  return { data: data as OpenIntent | null, error };
}

function defaultSupabaseKey(bundleName: string, directName: string, legacyName: string): string | undefined {
  const bundle = Deno.env.get(bundleName);
  if (bundle) {
    try {
      const keys = JSON.parse(bundle) as Record<string, unknown>;
      const key = keys.default;
      if (typeof key === "string" && key.length > 0) return key;
    } catch {
      // Ignore a malformed key bundle and try the direct/legacy compatibility names.
    }
  }
  return Deno.env.get(directName) ?? Deno.env.get(legacyName);
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (request.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const publishableKey = defaultSupabaseKey(
    "SUPABASE_PUBLISHABLE_KEYS",
    "SUPABASE_PUBLISHABLE_KEY",
    "SUPABASE_ANON_KEY",
  );
  const serviceKey = defaultSupabaseKey(
    "SUPABASE_SECRET_KEYS",
    "SUPABASE_SECRET_KEY",
    "SUPABASE_SERVICE_ROLE_KEY",
  );
  const serverKey = Deno.env.get("MIDTRANS_SERVER_KEY");
  const production = Deno.env.get("MIDTRANS_IS_PRODUCTION") === "true";
  const merchantId = Deno.env.get("MIDTRANS_MERCHANT_ID");
  if (!url || !publishableKey || !serviceKey || !serverKey || (production && !merchantId)) {
    return json({ error: "payment_not_configured" }, 503);
  }

  const bearer = request.headers.get("Authorization") ?? "";
  const token = bearer.replace(/^Bearer\s+/i, "");
  if (!token || token === bearer) return json({ error: "unauthorized" }, 401);

  const authClient = createClient(url, publishableKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await authClient.auth.getUser(token);
  if (authError || !authData.user) return json({ error: "unauthorized" }, 401);

  let body: { booking_id?: string };
  try {
    body = await request.json();
  } catch {
    return json({ error: "invalid_json" }, 400);
  }
  if (!body.booking_id || typeof body.booking_id !== "string") {
    return json({ error: "booking_id_required" }, 400);
  }

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: booking, error: bookingError } = await admin.from("kerdo_bookings")
    .select("booking_id,customer_user_id,customer_total_idr,payment_status,status")
    .eq("booking_id", body.booking_id)
    .maybeSingle();
  if (bookingError || !booking) return json({ error: "booking_not_found" }, 404);
  if (booking.customer_user_id !== authData.user.id) return json({ error: "forbidden" }, 403);
  if (booking.payment_status === "paid") return json({ error: "already_paid" }, 409);
  if (booking.payment_status === "refund_pending" || booking.payment_status === "refunded") {
    return json({ error: "payment_refund_requires_reconciliation" }, 409);
  }
  if (booking.status !== "accepted") return json({ error: "booking_not_accepted" }, 409);

  let open = await findOpenIntent(admin, booking.booking_id);
  if (open.error) return json({ error: "payment_attempt_lookup_failed" }, 500);

  if (open.data?.status === "pending") {
    if (!validCheckoutUrl(open.data.checkout_url, production)) {
      return json({ error: "checkout_link_not_ready" }, 409);
    }
    return json({
      payment_intent_id: open.data.payment_intent_id,
      checkout_url: open.data.checkout_url,
      amount_idr: open.data.amount_idr,
    });
  }

  if (open.data?.status === "creating") {
    // A previous request may have reached Midtrans even if its HTTP response was
    // lost. Never release this reservation automatically: doing so could create
    // a second payable Snap order. Reconcile the original order before retrying.
    const ageMs = Date.now() - new Date(open.data.created_at).getTime();
    return json({
      error: ageMs > 90_000 ? "checkout_result_requires_reconciliation" : "checkout_initializing",
      retry_after_seconds: 15,
    }, 409);
  }

  const amount = Number(booking.customer_total_idr);
  if (!Number.isSafeInteger(amount) || amount <= 0) {
    return json({ error: "invalid_booking_amount" }, 500);
  }

  const orderId = `kerdo-${crypto.randomUUID()}`;
  const { data: reservation, error: reservationError } = await admin
    .from("kerdo_payment_intents")
    .insert({
      booking_id: booking.booking_id,
      customer_user_id: authData.user.id,
      provider: "midtrans",
      provider_order_id: orderId,
      amount_idr: amount,
      checkout_url: null,
      status: "creating",
    })
    .select("payment_intent_id")
    .single();

  if (reservationError || !reservation) {
    const concurrent = await findOpenIntent(admin, booking.booking_id);
    if (!concurrent.error && concurrent.data?.status === "pending" &&
        validCheckoutUrl(concurrent.data.checkout_url, production)) {
      return json({
        payment_intent_id: concurrent.data.payment_intent_id,
        checkout_url: concurrent.data.checkout_url,
        amount_idr: concurrent.data.amount_idr,
      });
    }
    if (!concurrent.error && concurrent.data?.status === "creating") {
      return json({ error: "checkout_initializing", retry_after_seconds: 5 }, 409);
    }
    return json({ error: "payment_attempt_reservation_failed" }, 500);
  }

  const setFailure = async () => {
    await admin.rpc("kerdo_fail_payment_checkout", {
      p_payment_intent_id: reservation.payment_intent_id,
    });
  };

  const bookingPaymentUpdate = await admin.from("kerdo_bookings")
    .update({ payment_status: "pending" })
    .eq("booking_id", booking.booking_id)
    .in("payment_status", ["unpaid", "failed", "expired"]);
  if (bookingPaymentUpdate.error) {
    await setFailure();
    return json({ error: "payment_state_reservation_failed" }, 500);
  }

  const endpoint = production
    ? "https://app.midtrans.com/snap/v1/transactions"
    : "https://app.sandbox.midtrans.com/snap/v1/transactions";
  const credentials = btoa(`${serverKey}:`);

  let midtransResponse: Response;
  try {
    midtransResponse = await fetch(endpoint, {
      method: "POST",
      headers: {
        "Authorization": `Basic ${credentials}`,
        "Content-Type": "application/json",
        "Accept": "application/json",
      },
      body: JSON.stringify({
        transaction_details: { order_id: orderId, gross_amount: amount },
        customer_details: { email: authData.user.email ?? undefined },
        item_details: [{
          id: booking.booking_id,
          price: amount,
          quantity: 1,
          name: "Layanan Kerdo",
        }],
      }),
      signal: AbortSignal.timeout(15_000),
    });
  } catch {
    // The request outcome is ambiguous: Midtrans may have created the Snap order
    // before the connection timed out. Keep the reservation locked for manual
    // status reconciliation rather than creating a duplicate transaction.
    return json({ error: "gateway_result_unknown_reconciliation_required" }, 409);
  }

  const gateway = await midtransResponse.json().catch(() => ({}));
  if (!midtransResponse.ok) {
    if (midtransResponse.status >= 400 && midtransResponse.status < 500) {
      await setFailure();
      return json({ error: "gateway_rejected_request" }, 502);
    }
    return json({ error: "gateway_result_unknown_reconciliation_required" }, 409);
  }
  if (!validCheckoutUrl(gateway.redirect_url, production)) {
    return json({ error: "gateway_result_unknown_reconciliation_required" }, 409);
  }

  const { data: intent, error: finalizeError } = await admin.from("kerdo_payment_intents")
    .update({
      checkout_url: gateway.redirect_url,
      status: "pending",
      updated_at: new Date().toISOString(),
    })
    .eq("payment_intent_id", reservation.payment_intent_id)
    .eq("status", "creating")
    .select("payment_intent_id,amount_idr,checkout_url,status")
    .maybeSingle();

  if (finalizeError) return json({ error: "payment_intent_finalize_failed" }, 500);
  if (!intent) {
    const latest = await admin.from("kerdo_payment_intents")
      .select("status")
      .eq("payment_intent_id", reservation.payment_intent_id)
      .maybeSingle();
    if (latest.data?.status === "paid") return json({ error: "already_paid" }, 409);
    if (latest.data?.status === "refund_pending" || latest.data?.status === "refunded") {
      return json({ error: "payment_refund_requires_reconciliation" }, 409);
    }
    return json({ error: "payment_attempt_state_changed" }, 409);
  }

  return json({
    payment_intent_id: intent.payment_intent_id,
    amount_idr: intent.amount_idr,
    checkout_url: intent.checkout_url,
  });
});
