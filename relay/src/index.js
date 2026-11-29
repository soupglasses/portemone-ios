// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

// Signs a Live Activity push with the APNs key and passes it on to Apple. Logs only how each push
// went.

// Apple refuses a provider token that is replaced within 20 minutes or older than an hour.
const tokenLifetime = 30 * 60;
// An app from TestFlight or the App Store is reached through the first, and one that is signed for
// development through the second. Each answers 400 to a token of the other.
const hosts = ["api.push.apple.com", "api.sandbox.push.apple.com"];
// The only push that is passed on starts an empty Live Activity under a random name, as anything
// else could say which card it is for.
const start = {
  aps: {
    timestamp: Number.isInteger,
    event: "start",
    "content-state": {},
    "attributes-type": "CardActivity",
    attributes: { cardID: (name) => /^[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}$/.test(name) },
    alert: { title: { "loc-key": "Your card is ready" }, body: { "loc-key": "Tap to show it" } },
  },
};
let provider;

export default {
  async fetch(request, env) {
    if (request.method !== "POST") return new Response(null, { status: 405 });
    const { token, topic, payload } = await request.json().catch(() => ({}));
    if (
      !/^[0-9a-f]+$/.test(token) ||
      // xtool signs the app under a longer name that ends in its own.
      !/^([A-Za-z0-9-]+\.)*dev\.finnes\.portemone$/.test(topic) ||
      !matches(payload, start)
    ) {
      console.log({ status: 400, reason: "Refused" });
      return new Response(null, { status: 400 });
    }
    let host, response;
    for (host of hosts) {
      response = await fetch(`https://${host}/3/device/${token}`, {
        method: "POST",
        headers: {
          authorization: `bearer ${await providerToken(env)}`,
          "apns-push-type": "liveactivity",
          "apns-topic": `${topic}.push-type.liveactivity`,
          "apns-priority": "10",
          // A card that arrives late is for a store already left.
          "apns-expiration": "0",
        },
        body: JSON.stringify(payload),
      });
      if (response.status !== 400) break;
    }
    const body = await response.text();
    console.log({ status: response.status, reason: reason(body), host });
    return new Response(body, { status: response.status });
  },
};

function matches(value, shape) {
  if (typeof shape === "function") return shape(value);
  if (typeof shape !== "object") return value === shape;
  return (
    typeof value === "object" &&
    value !== null &&
    !Array.isArray(value) &&
    Object.keys(value).length === Object.keys(shape).length &&
    Object.entries(shape).every(([key, part]) => matches(value[key], part))
  );
}

function reason(body) {
  try {
    return JSON.parse(body).reason;
  } catch {
    return undefined;
  }
}

async function providerToken(env) {
  const now = Math.floor(Date.now() / 1000);
  if (provider && now - provider.issuedAt < tokenLifetime) return provider.token;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.fromBase64(env.APNS_KEY.replace(/-----[^-]+-----|\s/g, "")),
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"],
  );
  const unsigned = [
    { alg: "ES256", kid: env.APNS_KEY_ID },
    { iss: env.APNS_TEAM_ID, iat: now },
  ]
    .map((part) => base64URL(new TextEncoder().encode(JSON.stringify(part))))
    .join(".");
  const signature = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    new TextEncoder().encode(unsigned),
  );
  provider = { token: `${unsigned}.${base64URL(new Uint8Array(signature))}`, issuedAt: now };
  return provider.token;
}

function base64URL(bytes) {
  return bytes.toBase64({ alphabet: "base64url", omitPadding: true });
}
