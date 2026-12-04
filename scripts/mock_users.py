"""Fill Supabase with pretend people so you can see Hatily with real-looking data.

    python scripts/mock_users.py            # create a demo group, print its invite code
    python scripts/mock_users.py extras     # add payment options + an item receipt to the demo
    python scripts/mock_users.py add-me     # put you (real members) on some demo items, so you owe
    python scripts/mock_users.py fill-group CODE  # fill a group you made (you're head) with friends + sessions
    python scripts/mock_users.py cleanup    # delete the demo group and everything in it

Mock people sign up anonymously, exactly like the app does, so everything goes
through the same row-level security as real users. Their sign-in tokens are
kept in config/mock_users.json (git-ignored) so cleanup can act as them.
Reads the project URL and key from config/supabase.json.
"""

import json
import pathlib
import sys
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
CONFIG = json.loads((ROOT / "config" / "supabase.json").read_text())
URL, KEY = CONFIG["SUPABASE_URL"].rstrip("/"), CONFIG["SUPABASE_KEY"]
STATE = ROOT / "config" / "mock_users.json"

PEOPLE = [  # name, emoji, ARGB color
    ("Maria", "🌻", 0xFF00897B),
    ("Ben", "😎", 0xFF1E88E5),
    ("Cleo", "🦊", 0xFFF4511E),
    ("Dan", "🐼", 0xFF6D4C41),
    ("Ellie", "🥳", 0xFF8E24AA),
    ("Femi", "⚽", 0xFFFFB300),
    ("Gus", "🐸", 0xFF546E7A),
]


def call(method, path, token=None, body=None, prefer=None):
    headers = {"apikey": KEY, "Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if prefer:
        headers["Prefer"] = prefer
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(URL + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req) as res:
            raw = res.read()
            return json.loads(raw) if raw else None
    except urllib.error.HTTPError as e:
        sys.exit(f"{method} {path} failed ({e.code}): {e.read().decode()[:300]}")


def rest(method, table_or_query, token, body=None):
    return call(method, f"/rest/v1/{table_or_query}", token, body, prefer="return=representation")


def shares_in_cents(items, ids):
    """Same rule as the app: split each item equally in cents; leftover cents
    go to sharers in user-id order."""
    share = {}
    for _, price, eaters in items:
        cents = round(price * 100)
        people = sorted(eaters, key=lambda n: ids[n])
        base, extra = divmod(cents, len(people))
        for i, who in enumerate(people):
            share[who] = share.get(who, 0) + base + (1 if i < extra else 0)
    return share


def sign_up():
    r = call("POST", "/auth/v1/signup", body={})
    return r["user"]["id"], r["access_token"], r["refresh_token"]


def create():
    if STATE.exists():
        sys.exit("Mock users already exist. Run `python scripts/mock_users.py cleanup` first.")

    people = {}
    for name, emoji, color in PEOPLE:
        uid, token, refresh = sign_up()
        rest("PATCH", f"profiles?id=eq.{uid}", token,
             {"display_name": name, "avatar_emoji": emoji, "avatar_color": color})
        people[name] = {"id": uid, "token": token, "refresh": refresh}
        print(f"  + {emoji} {name}")
    # Save right away so cleanup works even if a later step fails.
    STATE.write_text(json.dumps({"people": people}, indent=2))

    maria = people["Maria"]
    group = rest("POST", "groups", maria["token"], {"name": "Barkada Dinners (demo)", "head_id": maria["id"]})[0]
    for name, p in people.items():
        if name != "Maria":
            call("POST", "/rest/v1/rpc/join_group", p["token"], {"code": group["invite_code"]})
    STATE.write_text(json.dumps({"people": people, "group_id": group["id"]}, indent=2))

    def session(host, title, items, payments):
        """`host` sets up and pays the session. items: (name, price, [who had it])."""
        h = people[host]
        bill = rest("POST", "bills", h["token"],
                    {"group_id": group["id"], "title": title, "created_by": h["id"], "paid_by": h["id"]})[0]
        rows = rest("POST", "bill_items", h["token"], [
            {"bill_id": bill["id"], "name": n, "price": p, "position": i} for i, (n, p, _) in enumerate(items)
        ])
        rows.sort(key=lambda row: row["position"])
        shares = [
            {"item_id": row["id"], "bill_id": bill["id"], "user_id": people[who]["id"]}
            for row, (_, _, eaters) in zip(rows, items) for who in eaters
        ]
        rest("POST", "item_shares", h["token"], shares)
        owed = shares_in_cents(items, {n: p["id"] for n, p in people.items()})
        # (who, amount or "all", confirmed by the host?)
        for who, amount, confirmed in payments:
            if amount == "all":
                amount = owed[who] / 100
            pay = rest("POST", "payments", people[who]["token"], {
                "bill_id": bill["id"], "from_user": people[who]["id"], "to_user": h["id"], "amount": amount,
            })[0]
            if confirmed:
                rest("PATCH", f"payments?id=eq.{pay['id']}", h["token"], {"confirmed": True})
        return bill

    everyone = [n for n, _, _ in PEOPLE]
    session(
        "Maria",
        "Friday dinner at Mama Lou's",
        [
            ("Crispy pata", 680.00, everyone),
            ("Kare-kare", 520.00, everyone),
            ("Garlic rice x7", 245.00, everyone),
            ("Sinigang na hipon", 450.00, ["Maria", "Ben", "Cleo", "Dan"]),
            ("Halo-halo", 165.00, ["Ellie"]),
            ("Leche flan", 120.00, ["Femi", "Gus"]),
            ("Iced tea pitcher", 180.00, ["Maria", "Ben", "Ellie", "Femi"]),
            ("San Miguel x6", 390.00, ["Dan", "Gus", "Cleo"]),
        ],
        [
            ("Ben", "all", True),      # fully paid and confirmed
            ("Ellie", "all", True),    # fully paid and confirmed
            ("Cleo", 200.00, False),   # says they paid part; waiting for Maria
            ("Dan", 150.00, True),     # paid part
        ],
    )
    session(
        "Ben",
        "Karaoke snacks",
        [
            ("Nachos", 320.00, ["Ben", "Femi", "Gus", "Maria"]),
            ("Fries", 180.00, ["Femi", "Gus"]),
            ("Soda x4", 160.00, ["Ben", "Femi", "Gus", "Maria"]),
        ],
        [("Maria", 120.00, True)],
    )

    add_extras()
    print(f"\nDemo group ready. In Hatily tap \"Join with code\" and enter:  {group['invite_code']}")
    print("Open \"Friday dinner at Mama Lou's\" to see the overview, and \"Who owes who\" for the map.")


def fake_receipt_png(lines):
    """A small receipt-looking image, so the demo has something to open."""
    try:
        from PIL import Image, ImageDraw, ImageFont
    except ImportError:
        return None
    import io
    try:
        font = ImageFont.truetype("consola.ttf", 26)
    except OSError:
        font = ImageFont.load_default()
    img = Image.new("RGB", (480, 90 + 40 * len(lines)), "white")
    d = ImageDraw.Draw(img)
    for i, line in enumerate(lines):
        d.text((32, 40 + 40 * i), line, fill="black", font=font)
    buf = io.BytesIO()
    img.save(buf, "PNG")
    return buf.getvalue()


def upload(token, bucket, path, data, content_type):
    req = urllib.request.Request(
        f"{URL}/storage/v1/object/{bucket}/{path}", data=data, method="POST",
        headers={"apikey": KEY, "Authorization": f"Bearer {token}", "Content-Type": content_type},
    )
    try:
        urllib.request.urlopen(req).read()
    except urllib.error.HTTPError as e:
        sys.exit(f"Upload failed ({e.code}): {e.read().decode()[:300]}")


def add_extras():
    """Payment options on both sessions, a method on each payment, and a
    receipt photo attached to the San Miguel item."""
    state = json.loads(STATE.read_text())
    people = state["people"]
    tokens = {n: refresh(p) for n, p in people.items()}
    names = {p["id"]: n for n, p in people.items()}
    group_id = state["group_id"]
    bills = rest("GET", f"bills?group_id=eq.{group_id}&select=id,title,created_by", tokens["Maria"])
    methods_by_title = {
        "Friday dinner at Mama Lou's": ["Cash", "GCash", "Maya"],
        "Karaoke snacks": ["Cash", "GCash"],
    }
    for b in bills:
        host = names[b["created_by"]]
        rest("PATCH", f"bills?id=eq.{b['id']}", tokens[host],
             {"payment_methods": methods_by_title.get(b["title"], ["Cash"])})
        # The receiver (host) is allowed to update payments.
        pays = rest("GET", f"payments?bill_id=eq.{b['id']}&select=id&order=created_at", tokens[host])
        for pay, method in zip(pays, ["GCash", "Cash", "Maya", "GCash"]):
            rest("PATCH", f"payments?id=eq.{pay['id']}", tokens[host], {"method": method})

    dinner = next(b for b in bills if b["title"] == "Friday dinner at Mama Lou's")
    beer = rest("GET", f"bill_items?bill_id=eq.{dinner['id']}&name=like.San*&select=id", tokens["Dan"])[0]
    already = rest("GET", f"item_attachments?item_id=eq.{beer['id']}&select=id", tokens["Dan"])
    png = fake_receipt_png(["  SARI-SARI BEER STOP", "", "SAN MIGUEL PALE x6", "       6 @ 65.00", "", "TOTAL        390.00"])
    if png and not already:
        path = f"{group_id}/item_demo_sanmig.png"
        upload(tokens["Dan"], "receipts", path, png, "image/png")
        rest("POST", "item_attachments", tokens["Dan"],
             {"item_id": beer["id"], "bill_id": dinner["id"], "path": path, "uploaded_by": people["Dan"]["id"]})
    print("Added payment options, payment methods, and a receipt on San Miguel x6 (from Dan).")


def add_me():
    """Put every real (non-mock) member of the demo group on a few items in
    both demo sessions, so they owe Maria and Ben and see the Unpaid buttons.
    Each session's maker is allowed to change who had what."""
    state = json.loads(STATE.read_text())
    people = state["people"]
    tokens = {n: refresh(people[n]) for n in ("Maria", "Ben")}
    mock_ids = {p["id"] for p in people.values()}
    members = rest("GET", f"group_members?group_id=eq.{state['group_id']}&select=user_id", tokens["Maria"])
    real = [m["user_id"] for m in members if m["user_id"] not in mock_ids]
    if not real:
        sys.exit("Nobody else has joined the demo group yet. Join it in the app first.")
    bills = rest("GET", f"bills?group_id=eq.{state['group_id']}&select=id,title", tokens["Maria"])
    picks_by_session = {  # session: (its maker, first word of the items to add you to)
        "Friday dinner at Mama Lou's": ("Maria", ("San", "Sinigang", "Garlic", "Kare-kare")),
        "Karaoke snacks": ("Ben", ("Nachos", "Fries")),
    }
    for b in bills:
        if b["title"] not in picks_by_session:
            continue
        host, words = picks_by_session[b["title"]]
        items = rest("GET", f"bill_items?bill_id=eq.{b['id']}&select=id,name", tokens[host])
        picks = [i for i in items if i["name"].split()[0] in words]
        rows = [{"item_id": i["id"], "bill_id": b["id"], "user_id": uid} for i in picks for uid in real]
        call("POST", "/rest/v1/item_shares?on_conflict=item_id,user_id", tokens[host], rows,
             prefer="resolution=ignore-duplicates,return=minimal")
        print(f"{b['title']}: added {len(real)} real member(s) to " + ", ".join(i["name"] for i in picks))


def fill_group(code):
    """Fill a group YOU made (so you are its head) with mock friends and
    sessions: two where friends owe you, one where you owe a friend, and
    payments waiting for you to confirm as head (if the group needs approval)."""
    state = json.loads(STATE.read_text())
    people = state["people"]
    friends = ["Ben", "Cleo", "Dan", "Ellie", "Femi"]
    tokens = {n: refresh(people[n]) for n in friends}
    group_id = None
    for n in friends:
        group_id = call("POST", "/rest/v1/rpc/join_group", tokens[n], {"code": code})
    group = rest("GET", f"groups?id=eq.{group_id}&select=id,name,head_id", tokens["Ben"])[0]
    me = group["head_id"]
    if me in {p["id"] for p in people.values()}:
        sys.exit("That group was made by a mock person. Make the group yourself in the app, then use its code.")
    ids = {n: people[n]["id"] for n in friends} | {"Me": me}
    state.setdefault("filled_groups", [])
    if group_id not in state["filled_groups"]:
        state["filled_groups"].append(group_id)
        STATE.write_text(json.dumps(state, indent=2))

    def session(maker, title, paid_by, items, payments):
        """`maker` (a mock friend) sets the session up; `paid_by` paid the bill.
        items: (name, price, [who had it]); payments: (who, amount or "all", way to pay).
        Payments wait for you, the head, to confirm (only the head can)."""
        t = tokens[maker]
        bill = rest("POST", "bills", t, {
            "group_id": group_id, "title": title, "created_by": ids[maker], "paid_by": ids[paid_by],
            "payment_methods": ["Cash", "GCash", "Maya"],
        })[0]
        rows = rest("POST", "bill_items", t, [
            {"bill_id": bill["id"], "name": n, "price": p, "position": i} for i, (n, p, _) in enumerate(items)
        ])
        rows.sort(key=lambda row: row["position"])
        rest("POST", "item_shares", t, [
            {"item_id": row["id"], "bill_id": bill["id"], "user_id": ids[who]}
            for row, (_, _, eaters) in zip(rows, items) for who in eaters
        ])
        owed = shares_in_cents(items, ids)
        for who, amount, method in payments:
            if amount == "all":
                amount = owed[who] / 100
            rest("POST", "payments", tokens[who], {
                "bill_id": bill["id"], "from_user": ids[who], "to_user": ids[paid_by],
                "amount": amount, "method": method,
            })
        print(f"  + {title}")

    # Paid by you: friends owe you. Unconfirmed payments wait for you (the head).
    session("Ben", "Beach house rent", "Me", [
        ("Beach house, 2 nights", 9000.00, ["Me", "Ben", "Cleo", "Dan", "Ellie", "Femi"]),
        ("Cleaning fee", 600.00, ["Me", "Ben", "Cleo", "Dan", "Ellie", "Femi"]),
    ], [
        ("Ben", "all", "GCash"),
        ("Cleo", 800.00, "Cash"),
    ])
    session("Cleo", "Groceries for the trip", "Me", [
        ("Pork belly 2kg", 980.00, ["Me", "Ben", "Cleo", "Dan"]),
        ("Rice 5kg", 320.00, ["Me", "Ben", "Cleo", "Dan", "Ellie", "Femi"]),
        ("Drinks", 650.00, ["Ben", "Dan", "Femi"]),
        ("Snacks", 410.00, ["Cleo", "Ellie"]),
    ], [
        ("Dan", 200.00, "Maya"),
    ])
    # Paid by a friend: you owe Ellie.
    session("Ellie", "Gas and tolls", "Ellie", [
        ("Gas", 2400.00, ["Me", "Ben", "Cleo", "Ellie"]),
        ("Tolls", 680.00, ["Me", "Ben", "Cleo", "Ellie"]),
    ], [
        ("Ben", "all", "Cash"),
    ])
    print(f"\nFilled \"{group['name']}\". You are its head.")


def refresh(p):
    r = call("POST", "/auth/v1/token?grant_type=refresh_token", body={"refresh_token": p["refresh"]})
    return r["access_token"]


def cleanup():
    if not STATE.exists():
        sys.exit("No mock users recorded; nothing to clean up.")
    state = json.loads(STATE.read_text())
    maria = state["people"]["Maria"]
    if state.get("group_id"):
        # Deleting the group removes its sessions, items and payments too.
        rest("DELETE", f"groups?id=eq.{state['group_id']}", refresh(maria))
        print("Deleted the demo group and everything in it.")
    STATE.unlink()
    print("The pretend accounts stay in Supabase > Authentication > Users as anonymous users;")
    print("they are harmless, and you can delete them there if you like.")


if __name__ == "__main__":
    command = sys.argv[1:2]
    if command == ["cleanup"]:
        cleanup()
    elif command == ["extras"]:
        add_extras()
    elif command == ["add-me"]:
        add_me()
    elif command[:1] == ["fill-group"] and len(sys.argv) > 2:
        fill_group(sys.argv[2])
    else:
        create()
