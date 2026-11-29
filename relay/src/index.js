// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

// Signs a Live Activity push with the APNs key and passes it on to Apple. Keeps nothing.

// Apple refuses a provider token that is replaced within 20 minutes or older than an hour.
const tokenLifetime = 30 * 60;
// An app from TestFlight or the App Store is reached through the first, and one that is signed for
// development through the second. Each answers 400 to a token of the other.
const hosts = ["api.push.apple.com", "api.sandbox.push.apple.com"];
let provider;

export default {
  async fetch(request, env) {
    if (request.method !== "POST") return new Response(null, { status: 405 });
    const { token, topic, payload } = await request.json().catch(() => ({}));
    if (
      !/^[0-9a-f]+$/.test(token) ||
      // xtool signs the app under a longer name that ends in its own.
      !/^([A-Za-z0-9-]+\.)*dev\.finnes\.portemone$/.test(topic) ||
      typeof payload !== "object"
    ) {
      return new Response(null, { status: 400 });
    }
    let response;
    for (const host of hosts) {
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
    return new Response(response.body, { status: response.status });
  },
};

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
