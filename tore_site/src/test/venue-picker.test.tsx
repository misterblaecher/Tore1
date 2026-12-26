import { useState } from "react";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { VenuePicker } from "@/components/forum/VenuePicker";
import type { Venue } from "@/lib/venues";

vi.mock("@/components/forum/VenueMap", () => ({ default: ({ onPick }: { onPick: (at: { lat: number; lng: number }) => void }) => <button onClick={() => onPick({ lat: 50.6, lng: 5.5 })}>poser</button> }));

let last: Venue;
let photonDown = false;
function Host() {
  const [value, setValue] = useState<Venue>({ venue: "", address: "", city: "Liège", lat: null, lng: null });
  last = value;
  return <VenuePicker structure="gdl" value={value} onChange={(changes) => setValue((current) => ({ ...current, ...changes }))} />;
}
const json = (body: unknown) => new Response(JSON.stringify(body), { status: 200, headers: { "Content-Type": "application/json" } });
const house = { geometry: { coordinates: [5.5697, 50.6411] }, properties: { osm_key: "place", street: "Rue d'Amay", housenumber: "4", postcode: "4000", city: "Liège" } };

describe("choix du lieu", () => {
  beforeEach(() => {
    photonDown = false;
    vi.spyOn(global, "fetch").mockImplementation(async (input) => {
      const url = String(input);
      if (url.includes("/venues")) return json({ items: [{ group: "Soirées", name: "Le Carré", address: null, city: "Liège", lat: 50.641269, lng: 5.568888 }] });
      if (photonDown) throw new TypeError("réseau");
      return json({ features: [house] });
    });
    render(<Host />);
  });
  afterEach(() => { cleanup(); vi.restoreAllMocks(); });

  it("reprend la position d’un lieu connu", async () => {
    await screen.findByRole("option", { name: "Le Carré" });
    fireEvent.change(screen.getByLabelText("Lieu connu"), { target: { value: "0" } });
    expect(last).toMatchObject({ venue: "Le Carré", lat: 50.641269, lng: 5.568888 });
  });

  it("trouve une adresse et garde le nom déjà écrit", async () => {
    fireEvent.change(screen.getByLabelText("Nom du lieu"), { target: { value: "Embuscade" } });
    fireEvent.change(screen.getByLabelText(/chercher une adresse/), { target: { value: "rue d'amay 4" } });
    fireEvent.click(await screen.findByRole("button", { name: /Rue d'Amay 4, 4000 Liège/ }));
    expect(last).toEqual({ venue: "Embuscade", address: "Rue d'Amay 4, 4000 Liège", city: "Liège", lat: 50.6411, lng: 5.5697 });
  });

  it("place un point sur la carte même si la recherche d’adresse est en panne", async () => {
    photonDown = true;
    fireEvent.click(await screen.findByRole("button", { name: "poser" }));
    await waitFor(() => expect(last).toMatchObject({ lat: 50.6, lng: 5.5, address: "" }));
  });
});
