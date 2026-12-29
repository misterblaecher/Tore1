import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router-dom";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import ForumMarketPage from "@/pages/ForumMarket";
import ForumPolymarketPage from "@/pages/ForumPolymarket";
import { MarketManager } from "@/components/forum/MarketManager";
import { ReadyMarkets } from "@/components/forum/ReadyMarkets";
import { EventMarketsCard } from "@/components/forum/EventMarketsCard";
import { apiFetch, ApiError } from "@/lib/api";
import { estimatedReward } from "@/lib/polymarket";

vi.mock("@/lib/api", async (original) => ({ ...(await original<typeof import("@/lib/api")>()), apiFetch: vi.fn() }));

const row = { id: 7, question: "Plus de 200 entrées ?", status: "live", type: "objective", yesPct: 0.6, volumeTickets: 50, resolvesAt: "2099-01-01T20:00:00", eventId: 3, eventName: "Bal" };
const market = { ...row, rules: "OUI dès 200 entrées.", poolYes: 30, poolNo: 20, participants: 4, closesAt: row.resolvesAt, history: [{ yesPct: 0.5 }, { yesPct: 0.6 }], position: { yesShares: 0, noShares: 0, totalShares: 0, payoutYes: 0, payoutNo: 0 }, participationEnabled: true, isFinal: false, disputesCount: 0, disputedByMe: false, canDispute: false };

function mockApi(overrides: object = {}, canManage = false) {
  vi.mocked(apiFetch).mockImplementation(async (path: string, init?: RequestInit) => {
    if (init?.method) return {};
    if (path.startsWith("/polymarket/markets/")) return { market: { ...market, ...overrides }, detail: { event_id: 3 }, my_history: [] };
    if (path.endsWith("/settings")) return { canManage, staffCanPlay: true, metrics: [] };
    if (path === "/wallet/me") return { balance_tickets: 20 };
    return { items: [row] };
  });
}
const openMarket = () => render(<MemoryRouter initialEntries={["/forum/polymarket/7"]}><Routes><Route path="/forum/polymarket/:marketId" element={<ForumMarketPage />} /></Routes></MemoryRouter>);
const writes = () => vi.mocked(apiFetch).mock.calls.filter(([, init]) => init?.method);

describe("Polymarket du Forum", () => {
  beforeEach(() => { vi.resetAllMocks(); sessionStorage.clear(); });
  afterEach(cleanup);

  it("lists public markets without an account", async () => {
    mockApi();
    render(<MemoryRouter><ForumPolymarketPage /></MemoryRouter>);
    expect(await screen.findByRole("link", { name: /Plus de 200 entrées/ })).toHaveAttribute("href", "/forum/polymarket/7");
    expect(screen.getByRole("link", { name: /Se connecter/ })).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Gérer" })).not.toBeInTheDocument();
  });

  it("asks for confirmation and sends one idempotent Pick", async () => {
    mockApi(); openMarket();
    fireEvent.change(await screen.findByLabelText(/Crédits à engager/), { target: { value: "10" } });
    fireEvent.click(screen.getByRole("button", { name: "Pick OUI" }));
    expect(writes()).toHaveLength(0);
    fireEvent.click(screen.getByRole("button", { name: "Confirmer OUI" }));
    await screen.findByText("Votre Pick est enregistré.");
    expect(writes()).toHaveLength(1);
    const [path, init] = writes()[0];
    expect(path).toBe("/polymarket/markets/7/buy");
    expect(JSON.parse(String(init?.body))).toEqual({ side: "yes", amountTickets: 10 });
    expect((init?.headers as Record<string, string>)["Idempotency-Key"]).toBeTruthy();
  });

  it("offers no new market once the event is over, and says why", async () => {
    vi.mocked(apiFetch).mockImplementation(async (path: string) => {
      if (path.endsWith("/event-manager")) return { items: [{ id: 3, name: "Bal" }] };
      if (path.endsWith("/settings")) return { canManage: true, isEnded: true, staffCanPlay: true, metrics: [] };
      return { items: [row] };
    });
    render(<MemoryRouter><MarketManager slug="cercle" eventId={3} onSelect={() => undefined} /></MemoryRouter>);
    expect(await screen.findByRole("heading", { name: "Soirée terminée" })).toBeInTheDocument();
    expect(screen.queryByText("Nouveaux votes")).not.toBeInTheDocument();
    expect(vi.mocked(apiFetch).mock.calls.some(([path]) => path.endsWith("/suggestions"))).toBe(false);
  });

  it("blocks a Pick above the balance", async () => {
    mockApi(); openMarket();
    fireEvent.change(await screen.findByLabelText(/Crédits à engager/), { target: { value: "21" } });
    await screen.findByText("Votre solde est de 20 crédits.");
    expect(screen.getByRole("button", { name: "Pick OUI" })).toBeDisabled();
  });

  it("hides Picks when the server keeps them closed", async () => {
    mockApi({ participationEnabled: false }); openMarket();
    await screen.findByText("Les Picks avec crédits ne sont pas encore ouverts.");
    expect(screen.queryByRole("button", { name: "Pick OUI" })).not.toBeInTheDocument();
  });

  it("only offers the result form to organizers", async () => {
    mockApi(); openMarket();
    await screen.findByRole("button", { name: "Pick OUI" });
    expect(screen.queryByText("Clôturer le marché")).not.toBeInTheDocument();
    cleanup(); mockApi({}, true); openMarket();
    fireEvent.change(await screen.findByLabelText("Résultat"), { target: { value: "NO" } });
    fireEvent.change(screen.getByLabelText("Raison"), { target: { value: "Compteur à 150" } });
    fireEvent.click(screen.getByRole("button", { name: "Valider le résultat" }));
    await waitFor(() => expect(writes()[0]?.[0]).toBe("/events/3/polymarket/7/resolve"));
  });

  it("opens several ready votes in one request", async () => {
    mockApi();
    const item = { category: "Affluence", current: 5, closesAt: "2099-01-01T20:00:00", closesLabel: "à minuit", alreadyOpen: false, editable: true };
    const data = { event: { startsAt: "2099-01-01T18:00:00", endsAt: "2099-01-02T02:00:00" }, maxPerRequest: 10, items: [
      { ...item, key: "a", template: "Au moins {n} entrées ?", threshold: 100 },
      { ...item, key: "b", template: "Complet ({n}) ?", threshold: 200, editable: false },
      { ...item, key: "c", template: "Déjà là {n} ?", threshold: 10, alreadyOpen: true },
    ] };
    render(<ReadyMarkets path="/events/3/polymarket" data={data} onOpened={() => undefined} />);
    expect(screen.getByRole("checkbox", { name: /Déjà là/ })).toBeDisabled();
    fireEvent.click(screen.getByRole("checkbox", { name: /Au moins/ })); fireEvent.click(screen.getByRole("checkbox", { name: /Complet/ }));
    fireEvent.change(screen.getByRole("spinbutton"), { target: { value: "5" } });
    expect(screen.getByRole("button", { name: "Ouvrir 2 votes" })).toBeDisabled();
    fireEvent.change(screen.getByRole("spinbutton"), { target: { value: "80" } });
    fireEvent.click(screen.getByRole("button", { name: "Ouvrir 2 votes" }));
    await screen.findByText("2 votes sont ouverts.");
    expect(writes()).toHaveLength(1);
    expect(JSON.parse(String(writes()[0][1]?.body))).toEqual({ items: [{ key: "a", threshold: 80 }, { key: "b", threshold: 200 }] });
  });

  it("shows nothing on an event whose module is off", async () => {
    vi.mocked(apiFetch).mockRejectedValue(new ApiError('{"reason":"module_off"}', 403));
    const { container } = render(<MemoryRouter><EventMarketsCard eventId={3} /></MemoryRouter>);
    await waitFor(() => expect(apiFetch).toHaveBeenCalled());
    expect(container).toBeEmptyDOMElement();
  });

  it("shares the common pool like the application", () => {
    expect(estimatedReward({ poolYes: 30, poolNo: 20 }, "yes", 10)).toBe(15);
    expect(estimatedReward({ poolYes: 0, poolNo: 0 }, "no", 10)).toBe(10);
  });
});
