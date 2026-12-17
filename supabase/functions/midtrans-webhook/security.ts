export type MidtransPaymentStatus = "pending" | "paid" | "failed" | "expired";

function text(value: unknown): string {
  return typeof value === "string" || typeof value === "number"
    ? String(value)
    : "";
}

async function sha512Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-512",
    new TextEncoder().encode(value),
  );
  return [...new Uint8Array(digest)]
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

export async function verifyMidtransSignature(
  event: Record<string, unknown>,
  serverKey: string,
): Promise<boolean> {
  if (!serverKey) return false;
  const orderId = text(event.order_id);
  const statusCode = text(event.status_code);
  const grossAmount = text(event.gross_amount);
  const supplied = text(event.signature_key).toLowerCase();
  if (!orderId || !statusCode || !grossAmount || !/^[a-f0-9]{128}$/.test(supplied)) {
    return false;
  }

  const expected = await sha512Hex(orderId + statusCode + grossAmount + serverKey);
  if (expected.length !== supplied.length) return false;
  let difference = 0;
  for (let index = 0; index < expected.length; index++) {
    difference |= expected.charCodeAt(index) ^ supplied.charCodeAt(index);
  }
  return difference === 0;
}

export function merchantMatches(
  event: Record<string, unknown>,
  configuredMerchantId: string | undefined,
  production: boolean,
): boolean {
  if (production && !configuredMerchantId) return false;
  if (!configuredMerchantId) return !production;
  return text(event.merchant_id) === configuredMerchantId;
}

export function isExactIdrAmount(
  notificationGrossAmount: unknown,
  storedAmountIdr: unknown,
): boolean {
  const gross = text(notificationGrossAmount);
  const stored = text(storedAmountIdr);
  if (!/^(0|[1-9][0-9]*)(?:\.0+)?$/.test(gross)) return false;
  if (!/^[1-9][0-9]*$/.test(stored)) return false;
  try {
    const grossInteger = BigInt(gross.split(".")[0]);
    const storedInteger = BigInt(stored);
    return grossInteger > 0n && grossInteger === storedInteger;
  } catch {
    return false;
  }
}

export function classifyMidtransPaymentStatus(
  transactionStatus: string,
  fraudStatus: string,
): MidtransPaymentStatus {
  if (
    transactionStatus === "settlement" ||
    (transactionStatus === "capture" && fraudStatus === "accept")
  ) return "paid";
  if (transactionStatus === "deny" || transactionStatus === "cancel") return "failed";
  if (transactionStatus === "expire") return "expired";
  return "pending";
}
