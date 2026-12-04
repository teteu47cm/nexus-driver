/** Lookup de cidade/ISP por IP (cache em memória + no user). */

const cache = new Map();
const CACHE_MS = 7 * 24 * 60 * 60 * 1000;

function isPrivateIp(ip) {
  if (!ip) return true;
  const v = String(ip).replace(/^::ffff:/, "");
  if (v === "127.0.0.1" || v === "::1" || v === "localhost") return true;
  if (v.startsWith("10.") || v.startsWith("192.168.") || v.startsWith("169.254."))
    return true;
  if (/^172\.(1[6-9]|2\d|3[0-1])\./.test(v)) return true;
  return false;
}

export async function lookupIp(ip) {
  const clean = String(ip || "")
    .replace(/^::ffff:/, "")
    .trim();
  if (!clean || isPrivateIp(clean)) {
    return {
      ip: clean || null,
      city: isPrivateIp(clean) ? "Rede local" : null,
      region: null,
      country: null,
      countryCode: null,
      isp: null,
      lat: null,
      lon: null,
      label: isPrivateIp(clean) ? "Rede local / privado" : "—",
    };
  }

  const hit = cache.get(clean);
  if (hit && Date.now() - hit.at < CACHE_MS) return hit.data;

  try {
    const ctrl = new AbortController();
    const t = setTimeout(() => ctrl.abort(), 3500);
    const res = await fetch(
      `http://ip-api.com/json/${encodeURIComponent(clean)}?fields=status,message,country,countryCode,regionName,city,isp,lat,lon,query`,
      { signal: ctrl.signal },
    );
    clearTimeout(t);
    const j = await res.json();
    if (j.status !== "success") {
      const data = {
        ip: clean,
        city: null,
        region: null,
        country: null,
        countryCode: null,
        isp: null,
        lat: null,
        lon: null,
        label: clean,
      };
      cache.set(clean, { at: Date.now(), data });
      return data;
    }
    const city = j.city || null;
    const region = j.regionName || null;
    const country = j.country || null;
    const parts = [city, region, country].filter(Boolean);
    const data = {
      ip: j.query || clean,
      city,
      region,
      country,
      countryCode: j.countryCode || null,
      isp: j.isp || null,
      lat: j.lat ?? null,
      lon: j.lon ?? null,
      label: parts.length ? `${parts.join(" · ")}` : clean,
    };
    cache.set(clean, { at: Date.now(), data });
    return data;
  } catch {
    return {
      ip: clean,
      city: null,
      region: null,
      country: null,
      countryCode: null,
      isp: null,
      lat: null,
      lon: null,
      label: clean,
    };
  }
}

export function formatGeo(geo) {
  if (!geo) return "—";
  if (geo.label) return geo.label;
  const parts = [geo.city, geo.region, geo.country].filter(Boolean);
  return parts.length ? parts.join(" · ") : geo.ip || "—";
}
