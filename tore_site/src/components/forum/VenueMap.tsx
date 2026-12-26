import { useEffect, useRef } from "react";
import L from "leaflet";
import "leaflet/dist/leaflet.css";
import { LIEGE } from "@/lib/venues";

type Position = { lat: number; lng: number };
const pin = L.divIcon({ className: "forum-map__pin", iconSize: [34, 34], iconAnchor: [17, 17] });

/** Même fond de carte assombri et mêmes couleurs que la carte de l'application. */
export default function VenueMap({ position, onPick, disabled }: { position: Position | null; onPick: (position: Position) => void; disabled?: boolean }) {
  const box = useRef<HTMLDivElement>(null);
  const map = useRef<L.Map | null>(null);
  const marker = useRef<L.Marker | null>(null);
  const pick = useRef(onPick); pick.current = disabled ? () => undefined : onPick;
  const start = useRef(position);

  useEffect(() => {
    if (!box.current) return;
    const first = start.current;
    const created = L.map(box.current, { minZoom: 5, maxZoom: 18, scrollWheelZoom: false }).setView(first ?? LIEGE, first ? 16 : 14);
    created.attributionControl.setPrefix(false);
    created.zoomControl.setPosition("topright");
    L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", { maxZoom: 18, attribution: "© OpenStreetMap" }).addTo(created);
    created.on("click", (event) => pick.current({ lat: event.latlng.lat, lng: event.latlng.lng }));
    map.current = created;
    return () => { created.remove(); map.current = null; marker.current = null; };
  }, []);

  const lat = position?.lat; const lng = position?.lng;
  useEffect(() => {
    const current = map.current;
    if (!current) return;
    if (lat == null || lng == null) { marker.current?.remove(); marker.current = null; return; }
    if (marker.current) marker.current.setLatLng([lat, lng]);
    else {
      marker.current = L.marker([lat, lng], { icon: pin, draggable: true, keyboard: false, alt: "Lieu de la soirée" }).addTo(current);
      marker.current.on("dragend", () => { const at = marker.current!.getLatLng(); pick.current({ lat: at.lat, lng: at.lng }); });
    }
    if (!current.getBounds().pad(-0.1).contains([lat, lng]) || current.getZoom() < 14) current.setView([lat, lng], Math.max(current.getZoom(), 16));
  }, [lat, lng]);

  return <div ref={box} className="forum-map" role="application" aria-label="Carte : cliquez pour placer la soirée" />;
}
