import { handleMidtransWebhook } from "./handler.ts";
import {
  classifyMidtransPaymentStatus,
  isExactIdrAmount,
  merchantMatches,
  verifyMidtransSignature,
} from "./security.ts";

function assert(condition: boolean, message: string): void {
  if (!condition) throw new Error(message);
}

async function signatureFor(
  orderId: string,
  statusCode: string,
  grossAmount: string,
  serverKey: string,
): Promise<string> {
  const payload = orderId + statusCode + grossAmount + serverKey;
  const digest = await crypto.subtle.digest("SHA-512", new TextEncoder().encode(payload));
  return [...new Uint8Array(digest)]
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

Deno.test("valid Midtrans SHA-512 notification signature is accepted", async () => {
  const serverKey = "sandbox-example-secret";
  const event = {
    order_id: "kerdo-order-1",
    status_code: "200",
    gross_amount: "86250.00",
    signature_key: await signatureFor("kerdo-order-1", "200", "86250.00", serverKey),
  };
  assert(await verifyMidtransSignature(event, serverKey), "valid signature rejected");
});

Deno.test("tampered signature, missing fields and empty key are rejected", async () => {
  const serverKey = "sandbox-example-secret";
  const event = {
    order_id: "kerdo-order-1",
    status_code: "200",
    gross_amount: "86250.00",
    signature_key: await signatureFor("kerdo-order-1", "200", "86250.00", serverKey),
  };
  assert(!(await verifyMidtransSignature({ ...event, gross_amount: "86251.00" }, serverKey)),
    "tampered amount accepted");
  assert(!(await verifyMidtransSignature(event, "")), "empty server key accepted");
  assert(!(await verifyMidtransSignature({ order_id: "x" }, serverKey)),
    "incomplete notification accepted");
});

Deno.test("merchant ID is required in production and checked when configured", () => {
  const event = { merchant_id: "G123456" };
  assert(!merchantMatches(event, undefined, true), "production allowed without merchant ID");
  assert(merchantMatches(event, "G123456", true), "matching production merchant rejected");
  assert(!merchantMatches(event, "G654321", true), "wrong production merchant accepted");
  assert(merchantMatches({}, undefined, false), "sandbox without configured merchant rejected");
});

Deno.test("gross amount comparison is exact and avoids floating point coercion", () => {
  assert(isExactIdrAmount("86250", 86250), "integer amount rejected");
  assert(isExactIdrAmount("86250.00", 86250), "zero-decimal amount rejected");
  assert(!isExactIdrAmount("86250.01", 86250), "fractional IDR amount accepted");
  assert(!isExactIdrAmount("8.625e4", 86250), "scientific notation accepted");
  assert(!isExactIdrAmount("086250", 86250), "non-canonical amount accepted");
  assert(!isExactIdrAmount("86250", "86250.5"), "fractional stored amount accepted");
});

Deno.test("Midtrans success, failure and expiry notifications are classified", () => {
  assert(classifyMidtransPaymentStatus("settlement", "") === "paid", "settlement not paid");
  assert(classifyMidtransPaymentStatus("capture", "accept") === "paid", "accepted capture not paid");
  assert(classifyMidtransPaymentStatus("capture", "challenge") === "pending", "challenge marked paid");
  assert(classifyMidtransPaymentStatus("deny", "") === "failed", "denial not failed");
  assert(classifyMidtransPaymentStatus("cancel", "") === "failed", "cancellation not failed");
  assert(classifyMidtransPaymentStatus("expire", "") === "expired", "expiry not expired");
});


const TEST_SERVER_KEY = "midtrans-test-server-key";

async function signedEvent(
  fields: Record<string, unknown>,
  signatureKey = TEST_SERVER_KEY,
): Promise<Record<string, unknown>> {
  const event = { ...fields };
  event.signature_key = await signatureFor(
    String(event.order_id ?? ""),
    String(event.status_code ?? ""),
    String(event.gross_amount ?? ""),
    signatureKey,
  );
  return event;
}

function mockDependencies(options: {
  merchantId?: string;
  production?: boolean;
  intent?: { provider_order_id: string; amount_idr: number; status: string } | null;
  lookupError?: boolean;
  rpcError?: boolean;
  modernSecretKey?: boolean;
  signatureKey?: string;
} = {}) {
  const calls: Array<{ name: string; args: Record<string, unknown> }> = [];
  const adminKeys: string[] = [];
  const values: Record<string, string | undefined> = {
    SUPABASE_URL: "https://kerdo-test.supabase.co",
    [["SUPABASE", "SERVICE", "ROLE", "KEY"].join("_")]: "test-placeholder",
    SUPABASE_SECRET_KEYS: options.modernSecretKey
      ? JSON.stringify({ default: "test-modern-secret" })
      : undefined,
    MIDTRANS_SERVER_KEY: TEST_SERVER_KEY,
    MIDTRANS_SIGNATURE_KEY: options.signatureKey,
    MIDTRANS_MERCHANT_ID: options.merchantId,
    MIDTRANS_IS_PRODUCTION: options.production ? "true" : "false",
  };
  const dependencies = {
    getEnv: (name: string) => values[name],
    createAdmin: (_url: string, serviceKey: string) => {
      adminKeys.push(serviceKey);
      return {
      from: (_table: string) => ({
        select: (_columns: string) => ({
          eq: (_column: string, _value: string) => ({
            maybeSingle: async () => ({
              data: options.lookupError ? null : (options.intent === undefined
                ? { provider_order_id: "kerdo-handler-order", amount_idr: 86250, status: "paid" }
                : options.intent),
              error: options.lookupError ? new Error("lookup failed") : null,
            }),
          }),
        }),
      }),
      rpc: async (name: string, args: Record<string, unknown>) => {
        calls.push({ name, args });
        return { error: options.rpcError ? new Error("rpc failed") : null };
      },
    };
    },
  };
  return { dependencies, calls, adminKeys };
}

async function callHandler(
  event: Record<string, unknown>,
  options: Parameters<typeof mockDependencies>[0] = {},
  signingKey = TEST_SERVER_KEY,
): Promise<{
  response: Response;
  calls: Array<{ name: string; args: Record<string, unknown> }>;
  adminKeys: string[];
}> {
  const signed = await signedEvent(event, signingKey);
  const body = JSON.stringify(signed);
  const mock = mockDependencies(options);
  const request = new Request("https://kerdo-test.supabase.co/functions/v1/midtrans-webhook", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body,
  });
  const response = await handleMidtransWebhook(request, mock.dependencies);
  return { response, calls: mock.calls, adminKeys: mock.adminKeys };
}

Deno.test("HTTP handler rejects invalid signature before database lookup", async () => {
  const event = await signedEvent({
    order_id: "kerdo-handler-order",
    status_code: "200",
    gross_amount: "86250.00",
    transaction_status: "settlement",
  });
  event.signature_key = "0".repeat(128);
  const mock = mockDependencies();
  const response = await handleMidtransWebhook(
    new Request("https://kerdo-test.invalid/webhook", {
      method: "POST",
      body: JSON.stringify(event),
    }),
    mock.dependencies,
  );
  assert(response.status === 401, "invalid signature did not return 401");
  assert(mock.calls.length === 0, "invalid signature reached payment RPC");
});

Deno.test("HTTP handler rejects wrong merchant and unknown order", async () => {
  const merchantEvent = await signedEvent({
    order_id: "kerdo-handler-order",
    status_code: "200",
    gross_amount: "86250.00",
    transaction_status: "settlement",
    merchant_id: "WRONG-MERCHANT",
  });
  const merchantMock = mockDependencies({ merchantId: "EXPECTED-MERCHANT", production: true });
  const merchantResponse = await handleMidtransWebhook(
    new Request("https://kerdo-test.invalid/webhook", {
      method: "POST",
      body: JSON.stringify(merchantEvent),
    }),
    merchantMock.dependencies,
  );
  assert(merchantResponse.status === 403, "wrong merchant did not return 403");
  assert(merchantMock.calls.length === 0, "wrong merchant reached payment RPC");

  const missingOrder = await callHandler({
    order_id: "kerdo-handler-order",
    status_code: "200",
    gross_amount: "86250.00",
    transaction_status: "settlement",
  }, { intent: null });
  assert(missingOrder.response.status === 404, "unknown order did not return 404");
});

Deno.test("HTTP handler rejects non-exact IDR amount before state change", async () => {
  const result = await callHandler({
    order_id: "kerdo-handler-order",
    status_code: "200",
    gross_amount: "86250.01",
    transaction_status: "settlement",
  });
  assert(result.response.status === 400, "amount mismatch did not return 400");
  assert(result.calls.length === 0, "amount mismatch reached payment RPC");
});

Deno.test("HTTP handler records partial refunds for review without declaring them refunded", async () => {
  const result = await callHandler({
    order_id: "kerdo-handler-order",
    status_code: "200",
    gross_amount: "86250.00",
    transaction_status: "partial_refund",
    refund_amount: "20000.00",
    transaction_id: "midtrans-tx-123",
  });
  assert(result.response.status === 200, "signed partial refund was not acknowledged");
  assert(result.calls.length === 1, "partial refund did not create exactly one review call");
  assert(result.calls[0].name === "kerdo_record_midtrans_refund_review",
    "partial refund was sent to ordinary payment status RPC");
  assert(result.calls[0].args.p_transaction_status === "partial_refund",
    "partial refund type was not preserved");
  assert(result.calls[0].args.p_provider_refund_amount === "20000.00",
    "provider refund amount was not preserved");
});

Deno.test("HTTP handler applies successful payment only through the trusted RPC", async () => {
  const result = await callHandler({
    order_id: "kerdo-handler-order",
    status_code: "200",
    gross_amount: "86250.00",
    transaction_status: "settlement",
    transaction_id: "midtrans-tx-456",
  });
  assert(result.response.status === 200, "valid settlement did not return 200");
  assert(result.calls.length === 1, "settlement did not call exactly one database RPC");
  assert(result.calls[0].name === "kerdo_apply_midtrans_notification",
    "settlement did not use payment notification RPC");
  assert(result.calls[0].args.p_next_status === "paid",
    "settlement did not map to paid");
});

Deno.test("HTTP handler verifies notifications with the separate Signature Secret Key", async () => {
  const signatureKey = "separate-midtrans-signature-secret";
  const result = await callHandler({
    order_id: "kerdo-handler-order",
    status_code: "200",
    gross_amount: "86250.00",
    transaction_status: "settlement",
  }, { signatureKey }, signatureKey);
  assert(result.response.status === 200,
    "valid notification signed with separate Signature Secret Key was rejected");
  assert(result.calls.length === 1, "separately signed settlement was not applied once");
});

Deno.test("HTTP handler prefers the default modern Supabase secret key bundle", async () => {
  const result = await callHandler({
    order_id: "kerdo-handler-order",
    status_code: "200",
    gross_amount: "86250.00",
    transaction_status: "settlement",
  }, { modernSecretKey: true });
  assert(result.response.status === 200, "valid settlement with modern key did not return 200");
  assert(result.adminKeys[0] === "test-modern-secret",
    "handler did not prefer SUPABASE_SECRET_KEYS default key");
});

Deno.test("HTTP handler rejects missing production configuration and oversized bodies", async () => {
  const missing = mockDependencies({ production: true });
  const missingResponse = await handleMidtransWebhook(
    new Request("https://kerdo-test.invalid/webhook", { method: "POST", body: "{}" }),
    missing.dependencies,
  );
  assert(missingResponse.status === 503, "missing production merchant ID did not return 503");

  const configured = mockDependencies();
  const largeResponse = await handleMidtransWebhook(
    new Request("https://kerdo-test.invalid/webhook", {
      method: "POST",
      body: "x".repeat(65_537),
    }),
    configured.dependencies,
  );
  assert(largeResponse.status === 413, "oversized notification did not return 413");
});
