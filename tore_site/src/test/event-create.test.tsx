import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter, Route, Routes, useLocation } from "react-router-dom";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import ForumEventCreatePage from "@/pages/ForumEventCreate";
import { duration, timeChoices } from "@/lib/date-choices";
import { draftFromEvent, eventDates } from "@/lib/event-page";

function Where() { const { pathname, state } = useLocation(); return <p data-testid="where">{pathname} {String((state as { justPublished?: boolean } | null)?.justPublished)}</p>; }
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
let calls: { method: string; url: string; body: Record<string, unknown> }[] = [];
let publishStatus = 200;

function openWizard() {
  render(<MemoryRouter initialEntries={["/forum/structures/gdl/events/new"]}><Routes><Route path="/forum/structures/:slug/events/new" element={<ForumEventCreatePage />} /><Route path="*" element={<Where />} /></Routes></MemoryRouter>);
  fireEvent.click(screen.getByRole("button", { name: "Modèle Bal ou gala" }));
  expect(screen.getByLabelText("Nom de la soirée")).toHaveValue("Bal annuel");
  fireEvent.change(screen.getByLabelText("Nom de la soirée"), { target: { value: "Bal d’été" } });
  fireEvent.click(screen.getByRole("button", { name: "Demain" }));
}

// Leaflet a besoin d’une vraie mise en page : la carte est testée dans le navigateur.
vi.mock("@/components/forum/VenueMap", () => ({ default: () => null }));

describe("création d’une soirée", () => {
  beforeEach(() => {
    calls = []; publishStatus = 200; vi.stubGlobal("scrollTo", vi.fn());
    vi.spyOn(global, "fetch").mockImplementation(async (input, init) => {
      const url = String(input); const method = init?.method ?? "GET";
      if (url.includes("/venues")) return json({ items: [] });
      if (url.includes("/lifecycle")) return json({ lifecycle: "ACTIVE", published: true });
      const body = JSON.parse(String(init?.body ?? "{}")); calls.push({ method, url, body });
      if (body.publication_status === "PUBLISHED" && publishStatus !== 200) return json({ detail: "Publication impossible : test." }, publishStatus);
      return json({ id: 3, name: "Bal d’été" }, method === "POST" ? 201 : 200);
    });
  });
  afterEach(() => { cleanup(); vi.restoreAllMocks(); vi.unstubAllGlobals(); });

  it("place la fin au lendemain quand elle est plus tôt que le début", () => {
    const { start, end } = eventDates("2099-07-10", "21:00", "03:00");
    expect(end.getTime() - start.getTime()).toBe(6 * 3_600_000);
    expect(eventDates("2099-07-10", "14:00", "18:00").end.getDate()).toBe(10);
  });

  it("relit une soirée enregistrée sans changer ses dates", () => {
    const { start, end } = eventDates("2099-07-10", "21:00", "03:00");
    const base = { name: "Bal", entryPriceCents: 0, modulesOn: {}, startsAt: start.toISOString() };
    expect(draftFromEvent({ ...base, endsAt: end.toISOString() }).endDate).toBe("");
    expect(draftFromEvent({ ...base, endsAt: new Date("2099-07-12T03:00").toISOString() }).endDate).toBe("2099-07-12");
  });

  it("choisit le jour dans le calendrier et affiche la durée", async () => {
    openWizard();
    fireEvent.click(screen.getByRole("button", { name: /^Date :/ }));
    const days = await screen.findAllByRole("gridcell");
    fireEvent.click(days.filter((day) => day.textContent === "15")[0]);
    expect(screen.getByRole("button", { name: /^Date : .*15/ })).toBeInTheDocument();
    expect(screen.getByLabelText("Fin")).toHaveDisplayValue("03:00 (7 h)");
  });

  it("garde une heure déjà enregistrée et part de l’heure de début", () => {
    expect(timeChoices("21:10")).toContain("21:10");
    const ends = timeChoices("03:00", "21:00");
    expect([ends[0], ends.at(-1), ends.includes("21:00")]).toEqual(["21:15", "20:45", false]);
    expect(duration("21:00", "03:30")).toBe("6 h 30");
  });

  it("publie puis ouvre la page publique de la soirée", async () => {
    openWizard();
    fireEvent.click(screen.getByRole("button", { name: "Publier la soirée" }));
    await waitFor(() => expect(screen.getByTestId("where")).toHaveTextContent("/forum/events/bal-d-ete-3 true"));
    expect(calls[0].body).toMatchObject({ name: "Bal d’été", theme: "bal", publication_status: "DRAFT" });
  });

  it("ne crée pas une seconde soirée si la publication est refusée puis relancée", async () => {
    publishStatus = 409; openWizard();
    fireEvent.click(screen.getByRole("button", { name: "Publier la soirée" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("gardée en brouillon");
    publishStatus = 200;
    fireEvent.click(screen.getByRole("button", { name: "Publier la soirée" }));
    await screen.findByTestId("where");
    expect(calls.filter((call) => call.method === "POST")).toHaveLength(1);
  });
});
