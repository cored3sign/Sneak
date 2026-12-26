// How well it went. Both servers count with this, and phones and headset show it.
const PAR = 8 * 60; // seconds for a floor that give half of the points for time

// Gives { total, rank, lines: [[what, how many, points]] }.
export function score({ won, floors, left, seconds, seen, hits, captives, finds }) {
  const quick = won ? Math.round((1000 * floors * PAR) / (PAR + seconds / floors) / 10) * 10 : 0;
  const lines = [
    ["Floors left behind", left, left * 1000],
    ["Time", `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`, quick],
    ["Captives freed", captives, captives * 500],
    ["Finds", finds, finds * 150],
    ["Times seen", seen, seen * -100],
    ["Times shot", hits, hits * -250],
    ...(won && !seen && !hits ? [["Never seen", "", 500 * floors]] : []),
  ];
  const total = Math.max(0, lines.reduce((sum, [, , p]) => sum + p, 0)), each = total / floors;
  const rank = !won ? "Caught" : !seen && !hits ? "Ghost" : each >= 1900 ? "Shadow" : each >= 1400 ? "Sneak" : each >= 900 ? "Lucky" : "Bull in a china shop";
  return { total, rank, lines };
}
