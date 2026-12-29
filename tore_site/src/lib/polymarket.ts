import { ApiError } from "@/lib/api";
import { parseApiDate } from "@/lib/api-date";

/** Mêmes données et mêmes mots que le Polymarket de l'application. */
export type Market = {
  id: number; question: string; status: string; type: string;
  yesPct: number; volumeTickets: number; resolvesAt?: string | null;
  eventId?: number | null; eventName?: string | null;
};
export type Trade = { trade_id: number; side: string; amount_cents: number; created_at?: string | null };
export type MarketDetail = Market & {
  rules?: string | null; outcome?: "YES" | "NO" | "VOID" | null;
  poolYes: number; poolNo: number; participants: number; closesAt?: string | null;
  history: { at?: string | null; yesPct: number }[];
  position: { yesShares: number; noShares: number; totalShares: number; payoutYes: number; payoutNo: number };
  participationEnabled: boolean; isFinal: boolean;
  disputeUntil?: string | null; disputesCount: number; disputedByMe: boolean; canDispute: boolean;
  autoRule?: { label: string; threshold: number; observed?: number | null } | null;
};
export type MarketResponse = { market: MarketDetail; detail: { event_id?: number | null }; my_history: Trade[] };
export type MarketSettings = { staffCanPlay: boolean; canManage: boolean; isEnded?: boolean; metrics: { key: string; label: string }[] };
export type Suggestion = { key: string; category: string; template: string; threshold: number; editable: boolean; current: number; closesAt: string; closesLabel: string; alreadyOpen: boolean };
export type SuggestionList = { event: { startsAt: string; endsAt: string }; maxPerRequest: number; items: Suggestion[] };
export type Position = { market_id: number; question: string; side_totals: { yes: number; no: number }; status: string; resolved_outcome?: string | null };

export const marketPath = (id: number) => `/forum/polymarket/${id}`;
export const manageMarketsPath = (eventId: number) => `/forum/polymarket?vue=gestion&soiree=${eventId}`;
export const percent = (share: number) => Math.round(Math.min(1, Math.max(0, share)) * 100);
export const sideLabel = (side?: string | null) => ({ YES: "OUI", NO: "NON", VOID: "Annulé" })[(side ?? "").toUpperCase()] ?? "—";
export const credits = (value: number) => `${value.toLocaleString("fr-BE")} crédit${value > 1 ? "s" : ""}`;
export const marketDate = (value?: string | null) => value
  ? new Intl.DateTimeFormat("fr-BE", { dateStyle: "medium", timeStyle: "short" }).format(parseApiDate(value)) : "À confirmer";
export const isClosed = (value?: string | null) => Boolean(value && parseApiDate(value) <= new Date());

/** Pot commun partagé entre les gagnants ; l'estimation change à chaque Pick. */
export function estimatedReward(market: Pick<MarketDetail, "poolYes" | "poolNo">, side: "yes" | "no", stake: number) {
  if (!(stake > 0)) return 0;
  const pool = (side === "yes" ? market.poolYes : market.poolNo) + stake;
  return Math.round((stake * (market.poolYes + market.poolNo + stake)) / pool);
}

const REASONS: Record<string, string> = {
  insufficient_balance: "Votre solde de crédits est insuffisant.",
  resolver_cannot_pick: "Vous tranchez ce marché : vous ne pouvez pas y participer.",
  staff_play_off: "L’équipe de cette soirée ne peut pas participer.",
  feature_disabled: "Les Picks avec crédits ne sont pas encore ouverts.",
  already_resolved: "Ce marché est déjà clôturé.",
  rate_limited: "Patientez deux minutes avant de créer un autre marché.",
  threshold_reached: "Un des seuils est déjà atteint. Augmentez-le.",
  suggestion_unavailable: "Un des votes n’est plus disponible. La liste vient d’être mise à jour.",
  module_off: "Le Polymarket n’est pas activé pour cette soirée.",
  event_paused: "La soirée est en pause : réessayez à la reprise.",
  event_ended: "La soirée est terminée.",
  event_frozen: "La soirée est bloquée par l’équipe TORÈ.",
  forbidden: "Votre rôle ne permet pas cette action.",
};

export function marketError(error: unknown) {
  if (!(error instanceof ApiError)) return "La connexion a échoué. Réessayez dans un instant.";
  let reason = "";
  try { reason = String((JSON.parse(error.message) as { reason?: string }).reason ?? ""); } catch { /* message simple */ }
  if (REASONS[reason]) return REASONS[reason];
  if (error.status === 401) return "Reconnectez-vous pour continuer.";
  if (error.status === 403) return REASONS.forbidden;
  if (error.status === 404) return "Ce marché est introuvable.";
  if (error.status === 409) return "Ce marché n’accepte plus de Picks.";
  if (error.status === 429) return "Trop de demandes. Patientez un instant.";
  return "L’action n’a pas abouti. Réessayez dans un instant.";
}
