// For the operator of the server: organisations, accounts, plans, licenses, settings. Never the content of notebooks.
import { bad, now, requireValue, str } from "./checks.mjs";
import { features } from "./licenses.mjs";
import { pages } from "./legal.mjs";
import { email, isMail, loginName, startPassword } from "./orgs.mjs";

const most = 100;
const whole = (x, max) => {
  requireValue(Number.isSafeInteger(x) && x >= 0 && x <= max, "Zahlen prüfen.", 400);
  return x;
};
const orNull = (x, max) => (x === null ? null : whole(x, max));
const featureList = (x) => {
  requireValue(Array.isArray(x) && x.every((f) => features.includes(f)), "Funktionen prüfen.", 400);
  return features.filter((f) => x.includes(f));
};
const one = (x, list) => {
  requireValue(list.includes(x), "Eingaben prüfen.", 400);
  return x;
};
const PB = 2 ** 50;

export function operator({ get, all, run, atomic, hash, guarded, signOut, org, license, billing, post, law, accounts }) {
  // Lists come in parts, newest first. "after" is the place where the last part ended.
  function part(a, query, ...values) {
    const list = all(query + " limit " + (most + 1), ...values, a.after === undefined ? Number.MAX_SAFE_INTEGER : whole(a.after, Number.MAX_SAFE_INTEGER));
    const more = list.length > most;
    return { list: list.slice(0, most).map(({ n, ...x }) => x), after: more ? list[most - 1].n : null };
  }
  const like = (a) => "%" + str(a.query ?? "", 150, true).trim().replace(/[\\%_]/g, "\\$&") + "%";
  const plans = () =>
    all("select * from plans order by pos,title").map((p) => ({ ...p, features: JSON.parse(p.features), public: !!p.public }));
  const licenseOf = (u) => {
    const l = license.stored(u);
    return {
      ...license.terms(u), assigned: l?.plan ?? null, note: l?.note ?? "", custom: JSON.parse(l?.custom ?? "{}"),
      subscription: billing.running(l),
    };
  };
  const targetOf = (a) =>
    (a.org ? get("select id as org,title from orgs where id=?", a.org) : get("select id,name as title from accounts where id=? and org is null", a.user ?? "")) ??
    bad("Konto oder Einrichtung nicht gefunden.", 404);

  const ops = (me) => {
    const note = (action, target, detail) => org.note(me.login, action, target, detail);
    return {
      operatorOverview() {
        const site = accounts.open.site(), n = (q) => get("select count(*) as n from " + q).n;
        const todo = [
          !post.ready() && ["einstellungen", "E-Mail-Versand einrichten"],
          ...Object.keys(pages).filter((p) => !law.done(p)).map((p) => ["texte", pages[p] + " ausfüllen"]),
          site.plans.some((p) => p.price === null) && ["tarife", "Preise eintragen"],
          !billing.on() && ["einstellungen", "Zahlung einrichten"],
          billing.on() && !law.text("datenschutz").includes("Stripe") && ["texte", "Datenschutz: Zahlungsdienst Stripe ergänzen"],
        ].filter(Boolean);
        return {
          todo, signup: site.signup, orgs: n("orgs"), accounts: n("users"), private: n("people where org is null"),
          media: get("select coalesce(sum(size),0) as n from sync_blobs").n,
          licenses: all("select p.title,l.state,count(*) as count from licenses l join plans p on p.id=l.plan group by p.id,l.state order by p.pos"),
        };
      },
      operatorOrgs(a) {
        const r = part(
          a,
          `select o.rowid as n,o.id,o.title,o.handle,o.disabled,o.created from orgs o
           where (o.title like ? escape '\\' or coalesce(o.handle,'') like ? escape '\\') and o.rowid<? order by o.rowid desc`,
          like(a), like(a),
        );
        return { ...r, list: r.list.map((o) => ({ ...o, accounts: license.seats(o.id), license: licenseOf({ org: o.id }) })) };
      },
      operatorAccounts(a) {
        const r = part(
          a,
          `select u.rowid as n,u.id,u.login,u.name,u.role,u.disabled,p.org,p.created,o.title as orgTitle
           from users u left join people p on p.user=u.id left join orgs o on o.id=p.org
           where (u.login like ? escape '\\' or u.name like ? escape '\\') and u.rowid<? order by u.rowid desc`,
          like(a), like(a),
        );
        return { ...r, list: r.list.map((u) => (u.org ? u : { ...u, license: licenseOf(u) })) };
      },
      // An organisation with its first administrator, or a private person. The password is shown once.
      async operatorCreate(a) {
        one(a.kind, ["private", "org"]);
        const isOrg = a.kind === "org", name = str(a.name);
        const title = isOrg && str(a.title), handle = isOrg && org.handleName(a.handle);
        const login = isOrg && !isMail(a.login ?? "") ? loginName(a.login) + "@" + handle : email(a.login);
        const password = startPassword(), pass = await guarded(() => hash(password));
        return atomic(() => {
          if (isOrg) org.freeHandle(handle);
          requireValue(!get("select 1 from users where login=?", login), "Dieses Konto existiert bereits.", 409);
          const home = isOrg ? org.addOrg(title, handle) : null;
          const id = org.addAccount({ login, name, role: isOrg ? "admin" : "student", pass, org: home });
          if (isOrg) license.grant(home, "schule", { until: 0, seats: whole(a.seats ?? 30, 100000) });
          note("Angelegt", home ?? id, login);
          return { login, password };
        });
      },
      operatorLock(a) {
        requireValue(typeof a.disabled === "boolean", "Eingaben prüfen.", 400);
        if (a.org) {
          requireValue(a.org !== me.org, "Die eigene Einrichtung lässt sich nicht sperren.");
          requireValue(run("update orgs set disabled=? where id=?", Number(a.disabled), a.org).changes, "Einrichtung nicht gefunden.", 404);
        } else {
          const u = get("select id,operator from accounts where id=?", a.user ?? "") ?? bad("Konto nicht gefunden.", 404);
          requireValue(!u.operator, "Ein Betreiberkonto lässt sich nicht sperren.");
          run("update users set disabled=? where id=?", Number(a.disabled), u.id);
          signOut(u.id);
        }
        note(a.disabled ? "Gesperrt" : "Entsperrt", a.org ?? a.user);
        return {};
      },
      operatorPlans: () => ({ plans: plans(), features }),
      operatorSavePlan(a) {
        const id = str(a.id, 40);
        requireValue(/^[a-z0-9-]+$/.test(id), "Kennung: nur a–z, Ziffern und -.", 400);
        const v = [
          str(a.title, 60), one(a.audience, ["private", "org"]), orNull(a.price, 1e8), one(a.interval, ["month", "year"]),
          orNull(a.books, 1e6), orNull(a.storage, PB), JSON.stringify(featureList(a.features)), str(a.text ?? "", 500, true), Number(a.public === true),
        ];
        atomic(() => {
          if (!run("update plans set title=?,audience=?,price=?,interval=?,books=?,storage=?,features=?,text=?,public=? where id=?", ...v, id).changes)
            run("insert into plans(title,audience,price,interval,books,storage,features,text,public,id,pos) values(?,?,?,?,?,?,?,?,?,?,(select max(pos)+1 from plans))", ...v, id);
          note("Tarif", id);
        });
        return { plans: plans() };
      },
      // By hand, for example against an invoice. Values left out follow the plan.
      operatorLicense(a) {
        const u = targetOf(a), holder = license.holder(u), old = license.stored(u);
        const plan = str(a.plan, 40);
        requireValue(get("select 1 from plans where id=?", plan), "Tarif nicht gefunden.", 404);
        const until = whole(a.until ?? 0, 1e11), seats = u.org ? orNull(a.seats ?? null, 1e6) : null, custom = {};
        const c = a.custom ?? {};
        if (c.books !== undefined) custom.books = orNull(c.books, 1e6);
        if (c.storage !== undefined) custom.storage = whole(c.storage, PB);
        if (c.features !== undefined) custom.features = featureList(c.features);
        requireValue(
          !billing.running(old) || (plan === old.plan && until === old.until && seats === old.seats),
          "Hier läuft ein Abo über Stripe. Tarif, Ende und Plätze ändern sich dort.",
          409,
        );
        const memo = str(a.note ?? "", 500, true);
        atomic(() => {
          if (!old) license.grant(holder, plan);
          if (!billing.running(old)) run("update licenses set plan=?,state='active',until=?,seats=?,subscription=null where holder=?", plan, until, seats, holder);
          run("update licenses set custom=?,note=? where holder=?", JSON.stringify(custom), memo, holder);
          note("Lizenz", holder, plan + (until ? " bis " + new Date(until * 1000).toISOString().slice(0, 10) : ""));
        });
        return { license: licenseOf(u) };
      },
      operatorSettings: () => ({
        signup: org.setting("signup") === "1", signupOrg: org.setting("signupOrg") === "1", missing: accounts.missing(),
        trialDays: Number(org.setting("trialDays", 30)), trialSeats: Number(org.setting("trialSeats", 30)),
        // Passwords and keys never leave the server, only whether they are there.
        mail: { ...(post.saved() ?? { host: "", port: 465, security: "tls", user: "", from: "" }), password: !!org.secret("mail"), fixed: post.fixed, ready: post.ready() },
        stripe: { key: !!org.secret("stripeKey"), webhook: !!org.secret("stripeWebhook"), fixed: billing.fixed, ready: billing.on() },
      }),
      operatorSaveSettings(a) {
        requireValue([a.signup, a.signupOrg].every((x) => typeof x === "boolean"), "Eingaben prüfen.", 400);
        const missing = accounts.missing();
        requireValue(!a.signup || !missing.length, "Für die Registrierung fehlt noch: " + missing.join(", ") + ".", 409);
        const days = whole(a.trialDays, 365), seats = whole(a.trialSeats, 10000);
        atomic(() => {
          for (const [k, v] of Object.entries({ signup: Number(a.signup), signupOrg: Number(a.signupOrg), trialDays: days, trialSeats: seats })) org.set(k, v);
          note("Einstellungen", "", a.signup ? "Registrierung offen" : "Registrierung geschlossen");
        });
        return {};
      },
      async operatorMail(a) {
        requireValue(!post.fixed, "Der E-Mail-Versand ist über SMTP_URL festgelegt.", 409);
        const m = {
          host: str(a.host, 200), port: whole(a.port, 65535), security: one(a.security, ["tls", "starttls"]),
          user: str(a.user ?? "", 200, true).trim(), from: str(a.from, 250),
        };
        requireValue(/^[a-z0-9.-]+$/i.test(m.host) && m.port > 0, "Server und Port prüfen.", 400);
        const sender = m.from.match(/^(?:[^<>"\r\n]*<([^<>\s]+)>|([^<>\s]+))$/);
        requireValue(sender && isMail(sender[1] ?? sender[2]), "Absender: eine Adresse oder „Name <adresse>“.", 400);
        const password = str(a.password ?? "", 500, true);
        await accounts.confirmed(me, a.current);
        atomic(() => {
          org.set("mail", JSON.stringify(m));
          if (password) org.setSecret("mail", password);
          note("E-Mail-Versand", "", m.host);
        });
        post.changed();
        return {};
      },
      async operatorMailTest(a) {
        const to = email(a.to);
        try {
          await post.send({ to, subject: "Notizwerk: Testmail", text: "Der E-Mail-Versand von Notizwerk funktioniert.\n" });
        } catch (e) {
          bad(e.reason ?? e.message, 409);
        }
        return {};
      },
      async operatorStripe(a) {
        requireValue(!billing.fixed, "Die Schlüssel sind über die Umgebung festgelegt.", 409);
        const key = str(a.key ?? "", 300, true).trim(), webhook = str(a.webhook ?? "", 300, true).trim();
        requireValue(!key || /^[sr]k_(test|live)_\w+$/.test(key), "Der geheime Schlüssel beginnt mit sk_ oder rk_.", 400);
        requireValue(!webhook || /^whsec_\S+$/.test(webhook), "Das Webhook-Geheimnis beginnt mit whsec_.", 400);
        await accounts.confirmed(me, a.current);
        atomic(() => {
          if (key) org.setSecret("stripeKey", key);
          if (webhook) org.setSecret("stripeWebhook", webhook);
          note("Zahlungsdienst");
        });
        return {};
      },
      operatorLegal: () => ({
        pages: Object.keys(pages).map((id) => ({ id, title: pages[id], text: law.text(id), gaps: law.gaps(id) })),
      }),
      operatorSaveLegal(a) {
        const page = one(a.page, Object.keys(pages));
        // Empty brings the template back.
        org.set("legal:" + page, str(a.text, 60000, true).trim());
        note("Rechtstext", page);
        return { gaps: law.gaps(page) };
      },
      operatorLog: (a) => {
        const r = part(a, "select id as n,at,actor,action,target,detail from audit where id<? order by id desc");
        const name = (id) => get("select title as t from orgs where id=?", id)?.t ?? get("select login as t from users where id=?", id)?.t ?? id;
        return { ...r, list: r.list.map((x) => ({ ...x, actor: name(x.actor), target: name(x.target) })) };
      },
    };
  };
  return ops;
}
