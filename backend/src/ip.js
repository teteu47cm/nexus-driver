/** IP visto pelo servidor (use atrás de nginx: app.set('trust proxy', 1)). */
export function extractClientIp(req) {
  const forwarded = req.headers["x-forwarded-for"];
  const forwardedIp =
    typeof forwarded === "string"
      ? forwarded.split(",")[0].trim()
      : Array.isArray(forwarded)
        ? forwarded[0]
        : null;

  const realIp = req.headers["x-real-ip"];
  const real = typeof realIp === "string" ? realIp.trim() : null;

  const direct =
    req.socket?.remoteAddress?.replace(/^::ffff:/, "") || req.ip || null;

  return {
    register_ip: direct,
    register_ip_forwarded: forwardedIp || real || null,
  };
}
