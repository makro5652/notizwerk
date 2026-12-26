// Accounts people make and keep themselves: sign up, confirm, forgotten password, address, export and deletion.
import { randomBytes } from "node:crypto";
import { rmSync } from "node:fs";
import { resolve } from "node:path";
import { bad, limiter, now, requireValue, str, visitor } from "./checks.mjs";
import { pages } from "./legal.mjs";
import { email, isMail } from "./orgs.mjs";

const expired = "Dieser Link gilt nicht mehr. Bitte einen neuen anfordern.";
const ignore = "Wenn du das nicht warst, kannst du diese Nachricht ignorieren.\n";

export function signup({ db, get, all, run, atomic, directory, hash, valid, guarded, digest, signOut, org, license, billing, post, law, base }) {
  // Only hashes are kept. A new account waits here until its address is confirmed.
  db.exec(`CREATE TABLE IF NOT EXISTS mail_tokens(key TEXT PRIMARY KEY,kind TEXT NOT NULL,login TEXT NOT NULL,
   data TEXT NOT NULL,expires INTEGER NOT NULL);`);
  const count = limiter();
  // What keeps strangers from signing up.
  const missing = () => [
    ...(post.ready() ? [] : ["E-Mail-Versand"]),
    ...Object.keys(pages).filter((p) => !law.done(p)).map((p) => pages[p]),
  ];
  const isOpen = () => org.setting("signup") === "1" && !missing().length;
  const orgsToo = () => org.setting("signupOrg") === "1";
  function token(kind, login, data, seconds) {
    const key = randomBytes(32).toString("hex");
    run("delete from mail_tokens where expires<=?", now());
    run("insert into mail_tokens values(?,?,?,?,?)", digest(key), kind, login, JSON.stringify(data), now() + seconds);
    return key;
  }
  const waiting = (kind, key) =>
    get("select * from mail_tokens where key=? and kind=? and expires>?", digest(str(key, 64)), kind, now()) ?? bad(expired, 410);
  // A hint to the owner. The change itself is done, so a failed mail does not matter.
  const hint = (to, subject, text) => {
    if (isMail(to) && post.ready()) post.send({ to, subject, text }).catch(() => {});
  };
  const passwordChanged = (login) =>
    hint(login, "Notizwerk: Passwort geändert", "Das Passwort deines Notizwerk-Kontos wurde geändert. Alle Geräte wurden abgemeldet.\n\nWenn du das nicht warst, fordere sofort unter „Passwort vergessen“ ein neues an.\n");
  const exists = (login, req) =>
    post.send({
      to: login, subject: "Notizwerk: Konto besteht schon",
      text: `Für diese Adresse gibt es bereits ein Notizwerk-Konto.\n\nAnmelden: ${base(req)}/\nPasswort vergessen: ${base(req)}/konto#vergessen\n\n${ignore}`,
    });

  const open = {
    site: () => ({
      signup: isOpen(),
      signupOrg: isOpen() && orgsToo(),
      payment: billing.on(),
      plans: all("select id,title,audience,price,interval,books,storage,features,text from plans where public=1 and (audience='private' or ?) order by pos,title", Number(orgsToo()))
        .map((p) => ({ ...p, features: JSON.parse(p.features) })),
    }),
    // Unfinished pages are announced, their gaps are not shown.
    legal(a) {
      requireValue(typeof a.page === "string" && Object.hasOwn(pages, a.page), "Unbekannte Seite.", 404);
      return { title: pages[a.page], text: law.done(a.page) ? law.text(a.page) : null };
    },
    // The answer never tells whether the address already has an account. The mail does.
    async signup(a, req) {
      requireValue(isOpen(), "Die Registrierung ist zurzeit geschlossen.");
      requireValue(a.kind === "private" || (a.kind === "org" && orgsToo()), "Registrieren können sich zurzeit nur Privatpersonen.");
      requireValue(a.terms === true, "Bitte den Bedingungen zustimmen.", 400);
      const name = str(a.name), login = email(a.email), data = { kind: a.kind, name };
      count(visitor(req), 20);
      if (a.kind === "org") {
        Object.assign(data, { title: str(a.title), handle: org.handleName(a.handle) });
        org.freeHandle(data.handle);
      }
      count("mail:" + login, 5);
      data.pass = await guarded(() => hash(a.password));
      if (get("select 1 from users where login=?", login)) await exists(login, req);
      else
        await post.send({
          to: login, subject: "Notizwerk: E-Mail-Adresse bestätigen",
          text: `Bitte bestätige deine Adresse, dann ist dein Konto bereit:\n\n${base(req)}/registrieren#${token("confirm", login, data, 48 * 3600)}\n\nDer Link gilt 48 Stunden. Wenn du dich nicht registriert hast, kannst du diese Nachricht ignorieren.\n`,
        });
      return {};
    },
    // A new account, or the new address of an existing one.
    // The password shows that whoever opens the mail also asked for it. Otherwise a stranger could
    // sign up with somebody else's address and keep access to the account.
    async confirm(a, req) {
      count("token" + visitor(req), 60);
      const find = () => {
        const t = get("select kind from mail_tokens where key=?", digest(str(a.token, 64)))?.kind === "address"
          ? waiting("address", a.token) : waiting("confirm", a.token);
        return [t, JSON.parse(t.data)];
      };
      const [, asked] = find();
      const pass = asked.pass ?? get("select pass from users where id=?", asked.user)?.pass ?? bad(expired, 410);
      count("token:" + digest(a.token), 10);
      requireValue(await guarded(() => valid(a.password, pass)), "Das Passwort stimmt nicht.", 403);
      const result = atomic(() => {
        const [t, d] = find();
        run("delete from mail_tokens where kind=? and login=?", t.kind, t.login);
        if (get("select 1 from users where login=?", t.login)) bad("Diese Adresse hat schon ein Konto.", 409);
        if (t.kind === "address") {
          requireValue(run("update users set login=? where id=? and login=?", t.login, d.user, d.old).changes, expired, 410);
          // Links to the old address must not open the account any more.
          run("delete from mail_tokens where login=? or (kind='address' and json_extract(data,'$.user')=?)", d.old, d.user);
          org.note(d.user, "E-Mail-Adresse geändert", d.user);
          return { login: t.login, old: d.old };
        }
        let home = null;
        if (d.kind === "org") {
          // Somebody else may have taken the handle meanwhile.
          let handle = d.handle;
          for (let i = 2; get("select 1 from orgs where handle=?", handle); i++) handle = d.handle.slice(0, 26) + i;
          home = org.addOrg(d.title, handle);
          license.grant(home, "schule", {
            state: "trial", until: now() + Number(org.setting("trialDays", 30)) * 86400, seats: Number(org.setting("trialSeats", 30)),
          });
        }
        // Private people have the role with the fewest rights.
        const id = org.addAccount({ login: t.login, name: d.name, role: home ? "admin" : "student", pass: d.pass, org: home, reset: 0 });
        org.note(id, "Registriert", home ?? id, home ? "Einrichtung" : "Privat");
        return { login: t.login };
      });
      if (result.old)
        hint(result.old, "Notizwerk: E-Mail-Adresse geändert", "Dein Notizwerk-Konto hat jetzt eine andere E-Mail-Adresse. Hierhin kommen keine Nachrichten mehr.\n\nWenn du das nicht warst, wende dich an den Betreiber. Den Kontakt findest du im Impressum.\n");
      return { login: result.login };
    },
    // Same answer at the same speed, whether the account exists or not.
    forgot(a, req) {
      requireValue(post.ready(), "E-Mail ist auf diesem Server nicht eingerichtet.", 409);
      const login = email(a.email);
      count(visitor(req), 20);
      count("mail:" + login, 5);
      if (get("select 1 from accounts where login=? and disabled=0", login))
        hint(login, "Notizwerk: Neues Passwort", `Hier legst du ein neues Passwort fest:\n\n${base(req)}/konto#neu/${token("recover", login, {}, 3600)}\n\nDer Link gilt eine Stunde. ${ignore}`);
      return {};
    },
    async recover(a, req) {
      count("token" + visitor(req), 60);
      waiting("recover", a.token);
      const pass = await guarded(() => hash(a.password));
      const { login } = atomic(() => {
        const t = waiting("recover", a.token);
        const user = get("select id from accounts where login=? and disabled=0", t.login) ?? bad(expired, 410);
        run("update users set pass=?,reset=0 where id=?", pass, user.id);
        run("delete from mail_tokens where kind='recover' and login=?", t.login);
        signOut(user.id);
        return t;
      });
      passwordChanged(login);
      return { login };
    },
  };

  async function confirmed(me, password) {
    count("own" + me.id, 10);
    requireValue(await guarded(() => valid(password, me.pass)), "Das Passwort stimmt nicht.", 403);
  }
  // Everything of an account but its files. Courses and what was written for them go to the heir.
  function erase(u, heir = null) {
    signOut(u.id);
    const sheets = all("select distinct l.sheet from leaves l join nodes n on n.id=l.node where n.owner=?", u.id);
    for (const table of ["corrections", "leaves"]) run(`delete from ${table} where node in (select id from nodes where owner=?)`, u.id);
    run("delete from nodes where owner=?", u.id);
    for (const x of sheets) run("delete from sheets where id=? and id not in (select sheet from leaves)", x.sheet);
    run("update courses set owner=? where owner=?", heir, u.id);
    for (const table of ["leaves", "corrections", "node_codes"]) run(`update ${table} set author=? where author=?`, heir, u.id);
    run("delete from sync_guests where link in (select link from sync_web where owner=?)", u.id);
    run("delete from licenses where holder=?", u.id);
    run("delete from mail_tokens where login=? or json_extract(data,'$.user')=?", u.login, u.id);
    for (const table of ["sync_books", "sync_blobs", "sync_seq"]) run(`delete from ${table} where owner=?`, u.id);
    for (const table of ["user_class", "members", "group_members", "course_seen", "node_seen", "people"]) run(`delete from ${table} where user=?`, u.id);
    run("delete from users where id=?", u.id);
  }
  const dropMedia = (id) => rmSync(resolve(directory, "medien", id), { recursive: true, force: true });
  const ops = (me) => ({
    account: () => ({
      license: license.entitled(me),
      // Members of an organisation leave this to its administration.
      billing: { may: billing.may(me), payment: billing.on(), portal: billing.on() && billing.may(me) && !!license.stored(me)?.customer },
      mail: isMail(me.login) && post.ready(),
      deletable: !me.org && !me.operator,
    }),
    ...billing.ops(me),
    async changeEmail(a, req) {
      requireValue(isMail(me.login), "Dieses Konto hat einen Kontonamen, keine E-Mail-Adresse.");
      const login = email(a.email);
      count("mail:" + login, 5);
      await confirmed(me, a.password);
      if (get("select 1 from users where login=?", login)) await exists(login, req);
      else
        await post.send({
          to: login, subject: "Notizwerk: Neue Adresse bestätigen",
          text: `Mit diesem Link gilt diese Adresse für dein Notizwerk-Konto:\n\n${base(req)}/registrieren#${token("address", login, { user: me.id, old: me.login }, 3600)}\n\nDer Link gilt eine Stunde. ${ignore}`,
        });
      return {};
    },
    // Data about the person. The page fetches the notebooks piece by piece with "pull".
    exportAccount: () => ({
      account: { login: me.login, name: me.name, role: me.role, organisation: me.orgTitle ?? null },
      license: license.entitled(me),
      devices: all("select name,created,used from tokens where user=?", me.id),
      courses: all("select c.id,c.title from courses c where c.owner=? or c.id in (select course from members where user=?)", me.id, me.id),
      books: all("select id,title,born,updated from sync_books where owner=?", me.id),
      files: all("select hash,size from sync_blobs where owner=?", me.id),
    }),
    async deleteAccount(a) {
      requireValue(!me.org, "Dieses Konto verwaltet deine Einrichtung.");
      requireValue(!me.operator, "Das Konto des Betreibers lässt sich hier nicht löschen.");
      await confirmed(me, a.password);
      await billing.cancel(me);
      atomic(() => {
        erase(me);
        org.note(me.id, "Konto gelöscht", me.id);
      });
      dropMedia(me.id);
      return {};
    },
    // The administration of an organisation removes a teacher or student of its own.
    deleteUser(a) {
      requireValue(me.role === "admin" && me.org);
      const id = str(a.user);
      atomic(() => {
        const u = get("select * from accounts where id=? and org=? and role!='admin' and operator=0", id, me.org);
        requireValue(u);
        erase(u, me.id);
        org.note(me.id, "Konto gelöscht", id, "durch die Einrichtung");
      });
      dropMedia(id);
      return {};
    },
  });
  return { open, ops, missing, confirmed, passwordChanged };
}
