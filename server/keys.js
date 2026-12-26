// Keys, limits and names. Each game has separate keys, so knowing one
// doesn't grant another role:
//   code       6 digits, typed on the headset
//   gameId     long random id in the phones' QR link; the papers only
//   resumeKey  given to the headset, to reclaim its place after a dropped connection
//   hostKey    kept by the creator's browser, to let a headset in and to start

export const LIMITS = {
  maxPhones: 16, maxFrameBytes: 16 * 1024, maxKnocks: 4, refusedMs: 30_000,
  idleMs: 2 * 60 * 60 * 1000, maxGames: 200,
};
export const PROTOCOL = 4; // also in quest/scripts/server_link.gd
export const PING = '{"t":"ping"}';
export const PONG = '{"t":"pong"}';
export const TOKEN_RE = /^[A-Za-z0-9_-]{22}$/;
export const CODE_RE = /^\d{6}$/;
export const CREATES = { max: 20, windowMs: 10 * 60_000, lockMs: 10 * 60_000 }; // on the internet server
export const CODE_GUESSES = { max: 5, windowMs: 60_000, lockMs: 5 * 60_000 };

// An unbiased random integer from 0 to max - 1.
export function secureInt(max) {
  const limit = Math.floor(2 ** 32 / max) * max;
  const buf = new Uint32Array(1);
  do crypto.getRandomValues(buf); while (buf[0] >= limit);
  return buf[0] % max;
}

export function makeCode(isTaken) {
  for (;;) {
    const code = String(secureInt(1_000_000)).padStart(6, "0");
    if (!isTaken(code)) return code;
  }
}

export const makeToken = () => btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(16)))).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");

export const isLocked = (rec, now = Date.now()) => !!rec && now < rec.until;

// Counts events per address in a time window, then blocks the address for a while.
export function countEvent(rec, rule, now = Date.now()) {
  const next = !rec || now - rec.first > rule.windowMs ? { count: 0, first: now, until: 0 } : { ...rec };
  next.count += 1;
  if (next.count >= rule.max) next.until = now + rule.lockMs;
  return next;
}

export const cleanName = (name) => String(name ?? "").replace(/[^\p{L}\p{N} _.-]/gu, "").trim().slice(0, 20) || "Guest";
