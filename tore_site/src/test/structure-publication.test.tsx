import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { beforeEach, describe, expect, it, vi } from "vitest";
import StructurePublication from "@/components/StructurePublication";
import { apiFetch } from "@/lib/api";

vi.mock("@/lib/api", async (original) => ({ ...(await original<typeof import("@/lib/api")>()), apiFetch: vi.fn() }));

describe("Publication d’une structure", () => {
  let published = false;
  beforeEach(() => {
    published = false;
    vi.mocked(apiFetch).mockReset().mockImplementation(async (path) => {
      if (path.endsWith("/publish")) published = true;
      return { lifecycle: published ? "ACTIVE" : "SETUP", published };
    });
  });

  it("publie la page avec sa description et ses soirées", async () => {
    render(<MemoryRouter><StructurePublication slug="gdl" canPublish /></MemoryRouter>);
    fireEvent.click(await screen.findByRole("button", { name: "Publier la structure" }));
    expect(await screen.findByText("Votre page est publiée")).toBeInTheDocument();
    expect(apiFetch).toHaveBeenCalledWith("/forum/structures/gdl/visibility", expect.objectContaining({ body: JSON.stringify({ description: "PUBLIC", events: "PUBLIC" }) }));
    expect(apiFetch).toHaveBeenCalledWith("/forum/structures/gdl/publish", expect.objectContaining({ method: "POST" }));
  });

  it("ne propose pas de publier sans le droit", async () => {
    render(<MemoryRouter><StructurePublication slug="gdl" canPublish={false} /></MemoryRouter>);
    await waitFor(() => expect(screen.getByText("Votre page n’est pas encore publiée")).toBeInTheDocument());
    expect(screen.queryByRole("button", { name: "Publier la structure" })).not.toBeInTheDocument();
  });
});
