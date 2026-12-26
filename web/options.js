// What the host can choose before a game. The page and both servers use this.

export const CHOICES = {
  floors: [1, 2, 3],
  guards: [0, 1, 2, 3, 4], // on each floor
  chances: [1, 3, 5, 0], // on each floor; 0 is no end of them
  alert: ["calm", "normal", "sharp"], // how fast guards notice someone
  limit: [0, 10, 20, 30, 45], // minutes; 0 is no limit
  patrols: [true, false], // are the guards' rounds on the blueprint?
  light: [true, false], // does a red light on the floor show where guards look?
  roam: [false, true], // do guards wander about instead of keeping to a round?
  live: [false, true], // do phones see where the guards are now?
};

// `guards` starts with the floor where the player starts.
export const USUAL = { floors: 3, guards: [1, 2, 3], chances: 3, alert: "normal", limit: 0, patrols: true, light: true, roam: false, live: false };

// Whatever a browser sends or remembers, as options that can be played.
export function cleanOptions(from) {
  const o = from && typeof from === "object" ? from : {};
  const pick = (name) => (CHOICES[name].includes(o[name]) ? o[name] : USUAL[name]);
  const floors = pick("floors");
  const guards = USUAL.guards.slice(0, floors).map((usual, i) => (CHOICES.guards.includes(o.guards?.[i]) ? o.guards[i] : usual));
  return { floors, guards, chances: pick("chances"), alert: pick("alert"), limit: pick("limit"), patrols: pick("patrols"), light: pick("light"), roam: pick("roam"), live: pick("live") };
}
