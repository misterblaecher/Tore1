import { render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { afterEach, describe, expect, it, vi } from "vitest";
import { UpcomingEvents } from "@/components/forum/UpcomingEvents";
import { parseApiDate, toLocalInput } from "@/lib/api-date";
import { forumEventPath } from "@/lib/app-links";

describe("Lien Forum / application", () => {
  afterEach(() => vi.restoreAllMocks());

  it("lit les dates sans fuseau de l’API comme de l’UTC", () => {
    expect(parseApiDate("2030-07-01T20:00:00").toISOString()).toBe("2030-07-01T20:00:00.000Z");
    expect(parseApiDate("2030-07-01T22:00:00+02:00").toISOString()).toBe("2030-07-01T20:00:00.000Z");
    expect(parseApiDate("2030-07-01").toISOString()).toBe("2030-07-01T00:00:00.000Z");
  });

  it("ne décale pas l’heure quand on enregistre sans rien changer", () => {
    expect(new Date(toLocalInput("2030-07-01T20:00:00")).toISOString()).toBe("2030-07-01T20:00:00.000Z");
  });

  it("produit le même slug que l’API", () => {
    expect(forumEventPath({ id: 7, name: "Été à l’Émulation !" })).toBe("/forum/events/ete-a-l-emulation-7");
    expect(forumEventPath({ id: 8, name: "🎉" })).toBe("/forum/events/event-8");
  });

  it("affiche les soirées créées dans l’application", async () => {
    vi.spyOn(global, "fetch").mockResolvedValue(new Response(JSON.stringify([
      { id: 42, name: "Soirée app", starts_at: "2030-07-01T20:00:00", venue: "Le Carré", host: { name: "Thomas" } },
    ]), { status: 200, headers: { "Content-Type": "application/json" } }));
    render(<MemoryRouter><UpcomingEvents /></MemoryRouter>);
    expect(await screen.findByRole("link", { name: /Soirée app/ })).toHaveAttribute("href", "/forum/events/soiree-app-42");
  });
});
