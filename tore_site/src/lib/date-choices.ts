const two = (value: number) => String(value).padStart(2, "0");

export const dayValue = (date: Date) => `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())}`;
export const parseDay = (value: string) => new Date(`${value}T00:00`);
export const localInput = (date: Date) => `${dayValue(date)}T${two(date.getHours())}:${two(date.getMinutes())}`;
export function addDays(date: Date, days: number) {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate() + days);
}

const minutes = (time: string) => { const [hours, rest] = time.split(":").map(Number); return hours * 60 + rest; };
const DAY = 24 * 60;

/** Quarts d'heure dans l'ordre utile, en gardant une heure déjà enregistrée (21:10). */
export function timeChoices(value: string, from?: string) {
  const start = from ? minutes(from) : 0;
  const all = new Set(Array.from({ length: 96 }, (_, index) => index * 15));
  if (value) all.add(minutes(value));
  if (from) all.delete(start);
  return [...all].sort((a, b) => (a - start + DAY) % DAY - (b - start + DAY) % DAY).map((total) => `${two(Math.floor(total / 60))}:${two(total % 60)}`);
}

export function duration(from: string, to: string) {
  const total = (minutes(to) - minutes(from) + DAY) % DAY;
  const hours = Math.floor(total / 60); const rest = total % 60;
  return !hours ? `${rest} min` : rest ? `${hours} h ${two(rest)}` : `${hours} h`;
}
