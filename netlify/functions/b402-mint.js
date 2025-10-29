/**
 * Netlify Function: b402-mint (production-ish)
 * - POST with { qty } -> returns HTTP 402 + challenge
 * - POST with { proof: {...} } -> forward to FACILITATOR_URL and return its result
 */
const FACILITATOR_URL = process.env.FACILITATOR_URL || "https://facilitator.b402.ai";
const MERCHANT_ID     = process.env.MERCHANT_ID || "B402HAJIMI";
const ASSET           = process.env.ASSET || "0x82Ec31D69b3c289E541b50E30681FD1ACAd24444";
const PRICE_PER_NFT   = BigInt(process.env.PRICE_PER_NFT || "44000000000000000000"); // 44e18
const CHAIN           = process.env.CHAIN || "BNB";
const EXPIRY_SEC      = parseInt(process.env.EXPIRY_SEC || "600", 10);

exports.handler = async (event) => {
  try {
    if (event.httpMethod !== "POST") {
      return { statusCode: 405, body: "Method not allowed" };
    }
    const body = event.body ? JSON.parse(event.body) : {};
    if (body.proof) {
      const resp = await fetch(FACILITATOR_URL, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body.proof)
      });
      const txt = await resp.text();
      if (!resp.ok) return { statusCode: resp.status, body: txt || "Facilitator error" };
      return { statusCode: 200, headers: { "Content-Type": "application/json" }, body: txt };
    }
    const qty = Math.max(1, Math.min(20, parseInt(body.qty || "1", 10)));
    const amount = (PRICE_PER_NFT * BigInt(qty)).toString();
    const now = Math.floor(Date.now() / 1000);
    const challenge = { protocol:"b402", chain:CHAIN, asset:ASSET, amount, memo:`Mint ${qty} B402HAJIMI NFT`, merchant:MERCHANT_ID, nonce:now, expiry:now+EXPIRY_SEC };
    return { statusCode: 402, headers: { "Content-Type": "application/json" }, body: JSON.stringify(challenge) };
  } catch (e) { return { statusCode: 500, body: e.message || "error" }; }
};
