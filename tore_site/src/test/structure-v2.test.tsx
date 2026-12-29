import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import AccountingLedger, { parseEuros } from "@/components/AccountingLedger";
import EventComparison from "@/components/EventComparison";
import StructurePerks from "@/components/StructurePerks";
import { ReportButton, StructureReports } from "@/components/StructureReports";
import { apiFetch, ApiError } from "@/lib/api";

vi.mock("@/lib/api", async (original) => ({ ...(await original<typeof import("@/lib/api")>()), apiFetch: vi.fn() }));
const api = vi.mocked(apiFetch);
const bodyOf = (method: string) => JSON.parse(String(api.mock.calls.find(([, init]) => init?.method === method)?.[1]?.body));

beforeEach(() => { api.mockReset(); localStorage.clear(); });

describe("Avantages", () => {
  it("publie un avantage et explique un code déjà utilisé", async () => {
    api.mockImplementation(async (path, init) => {
      if (path.endsWith("/redeem")) throw new ApiError("used", 409);
      return init?.method === "POST" ? { id: 1 } : { items: [] };
    });
    render(<StructurePerks slug="cercle" />);
    fireEvent.change(await screen.findByLabelText("Titre"), { target: { value: "Entrée prioritaire" } });
    fireEvent.click(screen.getByText("Publier dans l’app"));
    await waitFor(() => expect(bodyOf("POST")).toMatchObject({ title: "Entrée prioritaire", minLevel: 1, stock: null }));
    fireEvent.change(screen.getByLabelText("Code montré par la personne"), { target: { value: "abcd1234" } });
    fireEvent.click(screen.getByText("Valider"));
    expect(await screen.findByText("Ce code a déjà servi.")).toBeInTheDocument();
  });
});

describe("Signalements", () => {
  it("traite un signalement ouvert", async () => {
    vi.spyOn(window, "prompt").mockReturnValue("Photo retirée");
    api.mockResolvedValue({ items: [{ id: 4, targetType: "PHOTO", targetId: 9, reason: "PRIVACY", status: "OPEN", createdAt: "2026-12-20T10:00:00" }] });
    render(<StructureReports slug="cercle" />);
    fireEvent.click(await screen.findByText("Traité"));
    await waitFor(() => expect(bodyOf("PATCH")).toEqual({ status: "RESOLVED", note: "Photo retirée" }));
  });

  it("demande de se connecter quand le serveur refuse", async () => {
    api.mockRejectedValue(new ApiError("no", 401));
    render(<ReportButton slug="cercle" targetType="STRUCTURE" targetId={3} />);
    fireEvent.click(screen.getByText("Signaler"));
    fireEvent.click(screen.getByText("Envoyer"));
    expect(await screen.findByText("Connectez-vous pour signaler.")).toBeInTheDocument();
  });
});

describe("Stats et comptabilité", () => {
  it("cache les montants aux rôles sans accès finance", async () => {
    api.mockResolvedValue({ canReadFinance: false, items: [{ id: 1, name: "Bal", startsAt: "2026-12-01T20:00:00", participants: 40, entries: 55, orders: 12, revenueCents: null, costsCents: null, resultCents: null }] });
    render(<EventComparison slug="cercle" />);
    expect(await screen.findByText("Bal")).toBeInTheDocument();
    expect(screen.getByText("55")).toBeInTheDocument();
    // Inscrits et entrées sont deux chiffres distincts, jamais fondus en un seul.
    expect(screen.getByText("40")).toBeInTheDocument();
    expect(screen.queryByText("Recettes")).not.toBeInTheDocument();
  });

  it("lit les montants à la belge sans deviner", () => {
    expect(parseEuros("12,50")).toBe(1250);
    expect(parseEuros("1 200")).toBe(120000);
    expect(parseEuros("1.200,00")).toBeNull();
    expect(parseEuros("-5")).toBeNull();
  });

  it("n’envoie jamais un montant invalide", async () => {
    api.mockResolvedValue({ budgets: [], entries: [] });
    render(<AccountingLedger slug="cercle" />);
    fireEvent.change(await screen.findByLabelText("Catégorie"), { target: { value: "Sono" } });
    fireEvent.change(screen.getByLabelText("Montant en euros"), { target: { value: "douze" } });
    fireEvent.click(screen.getByText("Ajouter"));
    expect(await screen.findByText(/Montant invalide/)).toBeInTheDocument();
    expect(api.mock.calls.some(([, init]) => init?.method === "POST")).toBe(false);
  });
});
