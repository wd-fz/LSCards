// A single pointer-transparent layer above the board. Coordinates are Flutter
// logical pixels in the full-page view, which match CSS pixels.
(() => {
  "use strict";
  if (typeof SVGSVGElement === "undefined") return;
  const ns = "http://www.w3.org/2000/svg";
  const make = (tag, attributes) => {
    const el = document.createElementNS(ns, tag);
    for (const [key, value] of Object.entries(attributes)) {
      el.setAttribute(key, value);
    }
    return el;
  };
  const gold = "#edb664";
  const ink = "#121e1d";
  const root = make("svg", {
    "aria-hidden": "true", focusable: "false", fill: "none",
    "stroke-linecap": "round", "stroke-linejoin": "round"
  });
  root.id = "lscards-aim";
  Object.assign(root.style, {
    position: "fixed", inset: "0", width: "100%", height: "100%",
    pointerEvents: "none", zIndex: "2147483646", overflow: "hidden"
  });
  const arc = make("g", {});
  const edge = make("path", {stroke: ink, "stroke-width": 7, opacity: 0.72});
  const line = make("path", {stroke: gold, "stroke-width": 3});
  const origin = make("circle", {r: 5, fill: gold, stroke: ink, "stroke-width": 2});
  const head = make("path", {
    d: "M 5 0 L -12 -8 L -8 0 L -12 8 Z",
    fill: gold, stroke: ink, "stroke-width": 1.5
  });
  const reticle = make("g", {stroke: gold, "stroke-width": 2.5});
  const corners = "M-15 -7 V-15 H-7 M7 -15 H15 V-7 M15 7 V15 H7 M-7 15 H-15 V7";
  reticle.append(make("path", {d: corners, stroke: ink, "stroke-width": 5}),
                 make("path", {d: corners}));
  arc.append(edge, line, origin, head);
  const caption = make("text", {
    "text-anchor": "middle", "paint-order": "stroke", stroke: ink,
    "stroke-width": 5, fill: gold, "font-size": 14, "font-weight": 600
  });
  const clip = make("clipPath", {id: "lscards-aim-clip"});
  const holes = make("path", {"clip-rule": "evenodd"});
  clip.append(holes);
  root.append(arc, reticle, caption, clip);
  // Only change the clip when the projected set of cards changes. The
  // rects are disjoint and in the same CSS pixels as the aim path.
  let cutouts = "";
  function protect(stamps) {
    if (cutouts === stamps) return;
    cutouts = stamps;
    if (stamps) holes.setAttribute("d", "M0 0H" + innerWidth + "V" + innerHeight + "H0Z" + stamps);
    for (const part of [arc, reticle]) {
      if (stamps) part.setAttribute("clip-path", "url(#lscards-aim-clip)");
      else part.removeAttribute("clip-path");
    }
  }
  const place = (x, y) => "translate(" + x + " " + y + ")";
  // Pointer events can arrive faster than the display. Never queue input:
  // only the SVG writes are coalesced, with the first target drawn at once.
  let frame = null, latest = null;
  function paint(x, y, u, v, clearance = 0) {
    const xMargin = Math.min(150, innerWidth / 2);
    caption.setAttribute("transform", place(Math.max(xMargin, Math.min(innerWidth - xMargin, u)), Math.max(22, v-Math.max(56, clearance + 20))));
    reticle.setAttribute("transform", place(u, v));
    reticle.setAttribute("visibility", clearance ? "hidden" : "visible");
    let distance = Math.hypot(u - x, v - y);
    arc.setAttribute("visibility", distance < 14 ? "hidden" : "visible");
    if (distance < 14) return;
    // Leave the two projected losses readable even on adjacent cards.
    const ratio = Math.min(.38, clearance / distance);
    const dx = (u - x) * ratio, dy = (v - y) * ratio;
    x += dx; y += dy; u -= dx; v -= dy;
    distance *= 1 - 2 * ratio;
    const bend = Math.min(100, distance * 0.24);
    const back = (u - x) * 0.23;
    const rise = clearance ? (v - y) * .25 : bend;
    const path = ["M", x, y, "C", x, y - bend, u - back, v - rise, u, v].join(" ");
    line.setAttribute("d", path);
    edge.setAttribute("d", path);
    origin.setAttribute("cx", x);
    origin.setAttribute("cy", y);
    const angle = Math.atan2(rise, back) * 180 / Math.PI;
    head.setAttribute("transform", place(u, v) + " rotate(" + angle + ")");
  }
  function flush() {
    frame = null;
    if (latest) paint(...latest);
    latest = null;
  }
  window.LSCardsAim = Object.freeze({
    caption(text) {
      if (caption.textContent !== text) caption.textContent = text;
    },
    draw(x, y, u, v, clearance, stamps = "") {
      protect(stamps);
      if (!root.isConnected) {
        document.body.appendChild(root);
        paint(x, y, u, v, clearance);
        return;
      }
      latest = [x, y, u, v, clearance];
      if (frame === null) frame = requestAnimationFrame(flush);
    },
    clear() {
      if (frame !== null) cancelAnimationFrame(frame);
      latest = frame = null;
      caption.textContent = "";
      root.remove();
    }
  });
})();
