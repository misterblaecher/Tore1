import { Link } from "react-router-dom";
import { credits, isClosed, Market, marketDate, marketPath, percent } from "@/lib/polymarket";
import "@/styles/forum-polymarket.css";

export function MarketBar({ yesPct }: { yesPct: number }) {
  const yes = percent(yesPct);
  return <div className="forum-market__split">
    <div className="forum-market__bar" aria-hidden="true"><span style={{ width: `${yes}%` }} /></div>
    <div className="forum-market__sides"><strong>OUI {yes} %</strong><strong>NON {100 - yes} %</strong></div>
  </div>;
}

export function marketStatus(market: Pick<Market, "status" | "resolvesAt">) {
  if (market.status === "cancelled") return "Annulé";
  if (market.status !== "live") return "Résolu";
  return isClosed(market.resolvesAt) ? "En attente du résultat" : "En cours";
}

export function MarketList({ items }: { items: Market[] }) {
  return <div className="forum-market-grid">{items.map((market) => <Link className="forum-market" to={marketPath(market.id)} key={market.id}>
    <div className="forum-market__head"><span className="forum-badge">{marketStatus(market)}</span>{market.eventName ? <small>{market.eventName}</small> : null}</div>
    <h3>{market.question}</h3>
    <MarketBar yesPct={market.yesPct} />
    <small>Pot : {credits(market.volumeTickets)}{market.status === "live" && market.resolvesAt ? ` · clôture ${marketDate(market.resolvesAt)}` : ""}</small>
  </Link>)}</div>;
}
