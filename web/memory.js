// What this browser remembers: a name, and the game it created or joined last.
const read = (key) => { try { return JSON.parse(localStorage.getItem(key)); } catch { return null; } };
const write = (key, v) => { try { localStorage.setItem(key, JSON.stringify(v)); } catch { /* private browsing */ } };
export const savedName = () => read("sneak-name") ?? "";
export const saveName = (name) => write("sneak-name", name);
export const savedOptions = () => read("sneak-options");
export const saveOptions = (options) => write("sneak-options", options);
// Notes belong to one building of one game; any other starts with an empty sheet.
export const savedNotes = (building) => { const n = read("sneak-notes"); return n?.building === building ? n : null; };
export const saveNotes = (building, notes) => write("sneak-notes", { ...notes, building });
export const savedGame = () => read("sneak-game");
export const saveGame = (game) => write("sneak-game", game);
