import { TrendingUp } from "lucide-react";
import { MarketList } from "@/components/forum/MarketList";
import { useLiveResource } from "@/hooks/use-live-resource";
import { Market } from "@/lib/polymarket";

/** Marchés d'une soirée publique ; rien ne s'affiche si le module est coupé ou vide. */
export function EventMarketsCard({ eventId }: { eventId: number }) {
  const { data } = useLiveResource<{ items: Market[] }>(`/events/${eventId}/polymarket`);
  if (!data?.items?.length) return null;
  return <section className="forum-card" style={{ marginTop: 14 }} aria-label="Polymarket de la soirée">
    <div className="forum-section-title"><div><span className="forum-eyebrow">OUI ou NON ?</span><h2>Polymarket</h2></div><TrendingUp size={20} /></div>
    <MarketList items={data.items} />
  </section>;
}
