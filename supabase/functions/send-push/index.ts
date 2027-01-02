import { createClient } from 'jsr:@supabase/supabase-js@2';

interface PushEventPayload {
  event_id: number;
  actor: string | null;
  actor_name?: string;
  audience: string[];
  action: 'created' | 'settled' | 'reopened';
  item_id: string | null;
  description?: string;
}

interface CachedAccessToken {
  token: string;
  expiresAtMs: number;
}

let cachedToken: CachedAccessToken | null = null;

function constantTimeEquals(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const ab = enc.encode(a);
  const bb = enc.encode(b);
  if (ab.length !== bb.length) return false;
  let diff = 0;
  for (let i = 0; i < ab.length; i++) {
    diff |= ab[i] ^ bb[i];
  }
  return diff === 0;
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes = typeof input === 'string'
    ? new TextEncoder().encode(input)
    : input;
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const normalized = pem
    .replace(/\\n/g, '\n')
    .replace(/-----BEGIN PRIVATE KEY-----/g, '')
    .replace(/-----END PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  const binary = atob(normalized);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

async function getFcmAccessToken(
  clientEmail: string,
  privateKeyPem: string,
): Promise<string> {
  const nowMs = Date.now();
  if (cachedToken && nowMs < cachedToken.expiresAtMs - 60_000) {
    return cachedToken.token;
  }

  const nowSec = Math.floor(nowMs / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claim = base64UrlEncode(
    JSON.stringify({
      iss: clientEmail,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat: nowSec,
      exp: nowSec + 3600,
    }),
  );

  const signingInput = `${header}.${claim}`;
  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToArrayBuffer(privateKeyPem),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(signingInput),
  );
  const jwt = `${signingInput}.${base64UrlEncode(new Uint8Array(signature))}`;

  const tokenResp = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });

  if (!tokenResp.ok) {
    throw new Error(`OAuth token exchange failed: ${tokenResp.status}`);
  }

  const tokenJson = (await tokenResp.json()) as {
    access_token: string;
    expires_in: number;
  };
  cachedToken = {
    token: tokenJson.access_token,
    expiresAtMs: nowMs + tokenJson.expires_in * 1000,
  };
  return cachedToken.token;
}

function buildMessageText(event: PushEventPayload): {
  title: string;
  body: string;
} {
  const actor = (event.actor_name ?? '').trim() || 'Someone';
  const desc = (event.description ?? '').trim() || 'a shared expense';
  switch (event.action) {
    case 'created':
      return {
        title: 'New split expense',
        body: `${actor} added a split: ${desc}`,
      };
    case 'settled':
      return {
        title: 'Split settled',
        body: `${actor} settled ${desc}`,
      };
    case 'reopened':
      return {
        title: 'Split reopened',
        body: `${actor} reopened ${desc}`,
      };
  }
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return new Response('Method Not Allowed', { status: 405 });
  }

  const expectedSecret = Deno.env.get('PUSH_WEBHOOK_SECRET') ?? '';
  const providedSecret = req.headers.get('x-webhook-secret') ?? '';
  if (!expectedSecret || !constantTimeEquals(providedSecret, expectedSecret)) {
    return new Response('Unauthorized', { status: 401 });
  }

  const fcmProjectId = Deno.env.get('FCM_PROJECT_ID') ?? '';
  const fcmClientEmail = Deno.env.get('FCM_CLIENT_EMAIL') ?? '';
  const fcmPrivateKey = Deno.env.get('FCM_PRIVATE_KEY') ?? '';
  if (!fcmProjectId || !fcmClientEmail || !fcmPrivateKey) {
    return new Response(
      JSON.stringify({ skipped: true, reason: 'FCM secrets not configured' }),
      { status: 200, headers: { 'Content-Type': 'application/json' } },
    );
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  if (!supabaseUrl || !serviceRoleKey) {
    return new Response('Missing Supabase environment', { status: 500 });
  }

  let payload: PushEventPayload;
  try {
    payload = (await req.json()) as PushEventPayload;
  } catch {
    return new Response('Invalid JSON', { status: 400 });
  }

  if (!Array.isArray(payload.audience) || payload.audience.length === 0) {
    return new Response(JSON.stringify({ sent: 0 }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const recipients = payload.audience.filter(
    (uid) => uid && uid !== payload.actor,
  );
  if (recipients.length === 0) {
    return new Response(JSON.stringify({ sent: 0 }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey);
  const { data: rows, error } = await supabase
    .from('device_tokens')
    .select('id, token')
    .in('user_id', recipients);

  if (error) {
    console.error('Failed to query device_tokens:', error.message);
    return new Response('Database error', { status: 500 });
  }

  if (!rows || rows.length === 0) {
    return new Response(JSON.stringify({ sent: 0 }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const accessToken = await getFcmAccessToken(fcmClientEmail, fcmPrivateKey);
  const { title, body } = buildMessageText(payload);
  const fcmUrl =
    `https://fcm.googleapis.com/v1/projects/${fcmProjectId}/messages:send`;

  const staleIds: string[] = [];
  let sent = 0;

  await Promise.all(
    rows.map(async (row: { id: string; token: string }) => {
      const resp = await fetch(fcmUrl, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${accessToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          message: {
            token: row.token,
            notification: { title, body },
            data: {
              kind: 'split',
              action: payload.action,
              item_id: payload.item_id ?? '',
            },
            android: {
              priority: 'HIGH',
              notification: {
                channel_id: 'splits_updates',
              },
            },
            apns: {
              payload: {
                aps: {
                  sound: 'default',
                },
              },
            },
          },
        }),
      });

      if (resp.ok) {
        sent++;
        return;
      }

      const errText = await resp.text();
      if (
        resp.status === 404 ||
        errText.includes('UNREGISTERED') ||
        errText.includes('INVALID_ARGUMENT')
      ) {
        staleIds.push(row.id);
      } else {
        console.error(`FCM send failed (${resp.status}):`, errText);
      }
    }),
  );

  if (staleIds.length > 0) {
    await supabase.from('device_tokens').delete().in('id', staleIds);
  }

  return new Response(
    JSON.stringify({ sent, pruned: staleIds.length }),
    { headers: { 'Content-Type': 'application/json' } },
  );
});
