import { apiFetch } from "@/lib/api";

export type Venue = { venue: string; address: string; city: string; lat: number | null; lng: number | null };
export type KnownVenue = { group: string; name: string; address?: string | null; city?: string | null; lat: number; lng: number };

export const LIEGE = { lat: 50.6412, lng: 5.5718 };

/** Même liste que dans l'application. */
export const loadVenues = (structure: string) =>
  apiFetch<{ items: KnownVenue[] }>(`/venues?structure=${encodeURIComponent(structure)}`).then((data) => data.items ?? []);

type PhotonFeature = { geometry: { coordinates: [number, number] }; properties: { name?: string; street?: string; housenumber?: string; postcode?: string; city?: string; osm_key?: string } };

function toVenue({ geometry, properties: p }: PhotonFeature): Venue {
  const [lng, lat] = geometry.coordinates;
  const street = [p.street ?? (p.osm_key === "highway" ? p.name : undefined), p.housenumber].filter(Boolean).join(" ");
  return {
    venue: p.osm_key === "highway" || p.osm_key === "place" ? "" : p.name ?? "",
    address: [street, [p.postcode, p.city].filter(Boolean).join(" ")].filter(Boolean).join(", "),
    city: p.city ?? "", lat, lng,
  };
}

async function photon(path: string, signal?: AbortSignal): Promise<Venue[]> {
  const response = await fetch(`https://photon.komoot.io/${path}`, { signal });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return ((await response.json()) as { features?: PhotonFeature[] }).features?.map(toVenue) ?? [];
}

/** Recherche d'adresses (données OpenStreetMap), en privilégiant les environs de Liège. */
export const searchAddress = (query: string, signal?: AbortSignal) =>
  photon(`api/?q=${encodeURIComponent(query)}&limit=5&lang=fr&lat=${LIEGE.lat}&lon=${LIEGE.lng}`, signal);

export const addressAt = async (lat: number, lng: number): Promise<Venue | null> => (await photon(`reverse?lat=${lat}&lon=${lng}&lang=fr`))[0] ?? null;
