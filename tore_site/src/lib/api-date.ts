/**
 * L'API stocke tout en UTC mais renvoie souvent la date sans suffixe
 * (« 2026-12-23T21:00:00 »), que le navigateur lirait comme une heure locale.
 * Même règle que `parseApiDate` dans l'application Flutter.
 */
export function parseApiDate(value: string): Date {
  const naive = /[T ]\d{2}:\d{2}/.test(value) && !/(z|[+-]\d{2}:?\d{2})$/i.test(value);
  return new Date(naive ? `${value}Z` : value);
}

/** Valeur d'un champ `datetime-local`, dans l'heure locale du navigateur. */
export function toLocalInput(value?: string | null): string {
  if (!value) return "";
  const date = parseApiDate(value);
  if (Number.isNaN(date.getTime())) return "";
  return new Date(date.getTime() - date.getTimezoneOffset() * 60_000).toISOString().slice(0, 16);
}
