import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import StructureAnnouncements from "@/components/StructureAnnouncements";
import { apiFetch } from "@/lib/api";

vi.mock("@/lib/api", async (original) => ({ ...(await original<typeof import("@/lib/api")>()), apiFetch: vi.fn() }));

const post = { id: 3, text: "TD vendredi", pinned: false, author_name: "Thomas", created_at: "2030-07-01T20:00:00" };

describe("Annonces partagées avec l’application", () => {
  beforeEach(() => { vi.mocked(apiFetch).mockReset().mockResolvedValue({ items: [post] }); });

  it("affiche les annonces de l’app et en publie sur la même route", async () => {
    render(<StructureAnnouncements structureId={7} canManage={false} />);
    expect(await screen.findByText("TD vendredi")).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Supprimer" })).not.toBeInTheDocument();
    fireEvent.change(screen.getByLabelText("Nouvelle annonce"), { target: { value: "Réunion lundi" } });
    fireEvent.click(screen.getByRole("button", { name: "Publier" }));
    await waitFor(() => expect(apiFetch).toHaveBeenCalledWith("/orgas/7/posts", expect.objectContaining({ method: "POST", body: JSON.stringify({ text: "Réunion lundi" }) })));
  });

  it("réserve l’épinglage et la suppression aux gestionnaires", async () => {
    render(<StructureAnnouncements structureId={7} canManage />);
    fireEvent.click(await screen.findByRole("button", { name: "Supprimer" }));
    await waitFor(() => expect(apiFetch).toHaveBeenCalledWith("/orgas/7/posts/3/delete", expect.objectContaining({ method: "POST" })));
  });
});
