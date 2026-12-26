// Payment with Stripe: checkout, customer portal and webhook. Without its keys it is off.
import { createHmac, timingSafeEqual } from "node:crypto";
import { bad, now, requireValue, str } from "./checks.mjs";
import { isMail } from "./orgs.mjs";

const states = { active: "active", trialing: "trial", past_due: "past_due" };

export function billing({ db, get, run, atomic, org, license, key, secret, base, fetch }) {
  db.exec("CREATE TABLE IF NOT EXISTS stripe_events(id TEXT PRIMARY KEY,at INTEGER NOT NULL);");
  // The environment comes before the settings.
  const fixed = !!(key && secret);
  const keys = () => (fixed ? { key, secret } : { key: org.secret("stripeKey"), secret: org.secret("stripeWebhook") });
  const on = () => Object.values(keys()).every(Boolean);
  const may = (me) => !me.org || me.role === "admin";
  async function stripe(method, path, form) {
    let r, v;
    try {
      r = await fetch("https://api.stripe.com/v1/" + path, {
        method,
        headers: { Authorization: "Bearer " + keys().key, "Stripe-Version": "2024-06-20" },
        body: form && new URLSearchParams(form),
        signal: AbortSignal.timeout(15000),
      });
      v = await r.json();
    } catch {
      bad("Der Zahlungsdienst antwortet nicht. Bitte später erneut versuchen.", 502);
    }
    if (r.ok) return v;
    console.error("Stripe", r.status, v.error?.code ?? v.error?.type);
    bad("Der Zahlungsdienst hat die Anfrage abgelehnt.", 502);
  }
  const running = (l) => !!l?.subscription && l.state !== "ended";

  const ops = (me) => ({
    async checkout(a, req) {
      requireValue(may(me), "Das übernimmt die Administration deiner Einrichtung.");
      requireValue(on(), "Bezahlen ist auf diesem Server nicht eingerichtet.", 409);
      const plan = get("select * from plans where id=? and public=1", str(a.plan, 40));
      requireValue(plan?.price > 0 && plan.audience === (me.org ? "org" : "private"), "Dieser Tarif ist nicht direkt buchbar.", 409);
      const old = license.stored(me);
      requireValue(!running(old), "Es läuft schon ein Abo. Ändern oder kündigen geht über „Zahlung und Rechnungen“.", 409);
      const least = me.org ? license.seats(me.org) : 1, seats = me.org ? (a.seats ?? least) : 1;
      requireValue(Number.isInteger(seats) && seats >= least && seats <= 10000, `Mindestens ${least} Konten, höchstens 10000.`, 400);
      const holder = license.holder(me);
      const { url } = await stripe("POST", "checkout/sessions", {
        mode: "subscription",
        success_url: base(req) + "/konto#bezahlt",
        cancel_url: base(req) + "/konto",
        client_reference_id: holder,
        "line_items[0][quantity]": seats,
        "line_items[0][price_data][currency]": "eur",
        "line_items[0][price_data][unit_amount]": plan.price,
        "line_items[0][price_data][recurring][interval]": plan.interval,
        "line_items[0][price_data][product_data][name]": "Notizwerk " + plan.title,
        "subscription_data[metadata][holder]": holder,
        "subscription_data[metadata][plan]": plan.id,
        ...(old?.customer ? { customer: old.customer } : isMail(me.login) ? { customer_email: me.login } : {}),
      });
      return { url };
    },
    async portal(a, req) {
      requireValue(may(me), "Das übernimmt die Administration deiner Einrichtung.");
      const customer = on() && license.stored(me)?.customer;
      requireValue(customer, "Es gibt noch keine Zahlungen.", 409);
      return { url: (await stripe("POST", "billing_portal/sessions", { customer, return_url: base(req) + "/konto" })).url };
    },
  });
  // Before an account goes, so nobody keeps paying for it.
  async function cancel(me) {
    const l = license.stored(me);
    if (!running(l)) return;
    requireValue(on(), "Es läuft noch ein Abo, der Zahlungsdienst ist aber nicht eingerichtet.", 409);
    await stripe("DELETE", "subscriptions/" + encodeURIComponent(l.subscription));
  }

  function signed(raw, header) {
    const parts = String(header ?? "").split(",").map((p) => p.split("="));
    const stamp = parts.find(([k]) => k === "t")?.[1];
    const wanted = createHmac("sha256", keys().secret).update(stamp + ".").update(raw).digest();
    return (
      Math.abs(now() - Number(stamp)) <= 300 &&
      parts.some(([k, v]) => k === "v1" && /^[0-9a-f]{64}$/.test(v) && timingSafeEqual(Buffer.from(v, "hex"), wanted))
    );
  }
  // One after the other, so an older answer of Stripe never replaces a newer one.
  let last = Promise.resolve();
  function webhook(raw, header) {
    requireValue(on(), "Unbekannter Pfad.", 404);
    requireValue(signed(raw, header), "Signatur ungültig.", 400);
    const event = JSON.parse(raw);
    const next = last.then(() => apply(event));
    last = next.catch(() => {});
    return next;
  }
  async function apply(event) {
    const id = str(event.id, 255);
    if (get("select 1 from stripe_events where id=?", id)) return {};
    const o = event.data?.object ?? {};
    const subscription =
      o.object === "subscription" ? o.id : (o.subscription ?? o.parent?.subscription_details?.subscription);
    // The order of events does not matter, the state always comes from Stripe itself.
    const s = typeof subscription === "string" ? await stripe("GET", "subscriptions/" + encodeURIComponent(subscription)) : null;
    atomic(() => {
      run("delete from stripe_events where at<?", now() - 90 * 86400);
      run("insert into stripe_events values(?,?)", id, now());
      if (s) follow(s);
    });
    return {};
  }
  function follow(s) {
    const { holder = "", plan = "" } = s.metadata ?? {}, state = states[s.status] ?? "ended", item = s.items?.data?.[0];
    const isOrg = !!get("select 1 from orgs where id=?", holder);
    if (!(isOrg || get("select 1 from people where user=? and org is null", holder)) || !get("select 1 from plans where id=?", plan)) return;
    const old = get("select * from licenses where holder=?", holder);
    // A subscription that has ended, or never began, does not end a license from elsewhere.
    if (state === "ended" && old?.subscription !== s.id) return;
    if (running(old) && old.subscription !== s.id) org.note("Stripe", "Zweites Abo", holder, `${old.subscription} und ${s.id}`);
    run(
      `insert into licenses(holder,plan,state,until,seats,customer,subscription) values(?,?,?,?,?,?,?)
       on conflict(holder) do update set plan=excluded.plan,state=excluded.state,until=excluded.until,seats=excluded.seats,
       customer=excluded.customer,subscription=excluded.subscription`,
      holder, plan, state, s.current_period_end ?? item?.current_period_end ?? 0, isOrg ? (item?.quantity ?? 1) : null, s.customer, s.id,
    );
    org.note("Stripe", "Abo", holder, `${plan} ${state}`);
  }
  return { fixed, on, may, ops, cancel, webhook, running };
}
