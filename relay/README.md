# Goat Races relay

A Cloudflare Worker that gives a venue's Apple TV a public address, for guests whose phones
can't join the network the Apple TV is on.

The Apple TV connects *out* to this Worker and keeps one WebSocket open. A phone asks the Worker
for a page or an API call; the Worker hands the request down that socket and the Apple TV's
answer comes back up it. Every decision is still made on the Apple TV. The Worker stores one
thing per address: a SHA-256 fingerprint of the key of the Apple TV that owns it.

```
phone ──HTTPS──▶ Worker ──▶ Durable Object (one per hostname) ══WebSocket══ Apple TV
```

Design notes are in `PLAN.md` ("A public address, for guests on another network").

## Files

- `src/index.js` — the Worker and its Durable Object (`Venue`). Plain JavaScript with no
  dependencies of its own; Wrangler is a dev dependency, needed only to deploy or to rehearse
  on the real runtime.
- `wrangler.jsonc` — configuration. Logging is off on purpose: request logs would hold guests'
  addresses and staff codes.
- `test/runtime.mjs` — a stand-in for the Workers runtime, so the real source runs under Node.
- `test/check.mjs` — checks the relay with a pretend Apple TV.
- `test/standin.mjs` — a local relay for the Apple TV simulator.

## Check it

```sh
node relay/test/check.mjs
```

Needs Node 22 or later and nothing installed. It takes about ten seconds (one check waits out
the relay's eight-second patience).

The stand-in is not the Workers runtime. To run the same checks on the real one, locally:

```sh
cd relay && npm install
npx wrangler dev --port 8799 --persist-to "$(mktemp -d)"     # a fresh state folder each time
RELAY_URL=http://127.0.0.1:8799 node test/check.mjs          # in another terminal
```

Never point `RELAY_URL` at a deployed relay: the checks claim the address with their own key,
which locks the venue's Apple TV out until `CLAIM_GENERATION` is raised.

## Run it against the simulator

```sh
node relay/test/standin.mjs 8787
xcrun simctl launch <simulator id> app.restauranthub.goatraces -relay.address 127.0.0.1:8787
```

The launch argument sets the public address for that launch only. Phones (or `curl`) then use
`http://127.0.0.1:8787/` and the Apple TV's own `http://127.0.0.1:4628/` side by side.

## Deploy

One address (hostname) is one venue.

Deployed now, with `CLAIM_GENERATION` 2:

- `goat-races-relay.spring-sea-e5a7.workers.dev`
- `goats.boonstreetmarket.com`, a custom hostname on the `contractorhub.app` zone (see "A venue's
  own domain" below). It works once the venue's DNS has `goats` CNAME `relay.contractorhub.app`.

```sh
cd relay
npx wrangler login      # once, in a browser
npx wrangler deploy
```

That gives the Worker one address, `goat-races-relay.<your-subdomain>.workers.dev`: enough for
one venue. On the Apple TV: Back Office > Change settings from a phone > Guests on another
network > Public address, and type it in. **Connection** should say **Connected**.

Each hostname is its own venue with its own Apple TV.

### A venue's own domain

A venue's domain is usually not in this Cloudflare account (Boon Street Market's is at Wix), and
a plain CNAME to the workers.dev address does not work. It is done with Cloudflare's custom
hostnames (Cloudflare for SaaS), which is switched on for the `contractorhub.app` zone:

1. Once, already done: a proxied DNS record `relay.contractorhub.app` (`AAAA 100::`, no server
   behind it) for venues to point at.
2. Per venue, on the `contractorhub.app` zone: add the venue's name (`goats.example.com`) under
   SSL/TLS > Custom Hostnames, and add a Worker route for that name only, as in `wrangler.jsonc`:

   ```jsonc
   "routes": [
     { "pattern": "goats.example.com/*", "zone_name": "contractorhub.app" }
   ]
   ```

3. The venue adds one record at its own DNS provider: `goats` CNAME `relay.contractorhub.app`.
   Cloudflare then issues the certificate by itself, usually within minutes. The Worker lets
   that check (`/.well-known/acme-challenge/`, `/.well-known/pki-validation/`) pass through.

Keep the route to the one hostname. A catch-all route on that zone would send ContractorHUB's
own traffic to this Worker; and without the route, the venue's traffic would reach
ContractorHUB's server.

A domain that *is* in this Cloudflare account is simpler: a `routes` entry with
`{ "pattern": "goats.example.com", "custom_domain": true }` and a deploy.

## Pairing

The first Apple TV to connect to an address owns it. Any other is refused, and its Back Office
says "That address belongs to another Apple TV."

To hand an address to a replacement Apple TV (or one that was erased), raise `CLAIM_GENERATION`
in `wrangler.jsonc` and deploy. That releases **every** address on this Worker: each Apple TV
reclaims its own the next time it connects, which is within a minute, so do it when the
replacement is ready to connect and not while someone else could get there first.

## What it costs

A guest page that is open and visible asks the Apple TV for the race every two seconds, and
each ask is one Worker request and one Durable Object request. Forty phones for three hours is
about 216,000 of each.

- **Workers Free**: 100,000 Worker requests and 100,000 Durable Object requests a day. Fine for
  trying it out and for a quiet night; a busy night runs out, and guests then get errors until
  midnight UTC.
- **Workers Paid** ($5 a month): 10 million Worker requests and 1 million Durable Object requests
  a month included, then $0.30 and $0.15 per million. Twenty busy nights a month comes to a few
  million requests: the $5, plus well under a dollar.

The Durable Object uses WebSocket hibernation and the keep-alive is answered without waking it,
so an idle venue costs nothing in duration.

## Limits

- A request body over 512 KB is refused (the Apple TV's own limit).
- At most 96 requests in the air per venue; a phone waits at most 8 seconds for the Apple TV.
- Only `GET`, `POST`, `PUT` and `PATCH` are passed on. Query strings are dropped.
- Down to the Apple TV go the path, the body, `X-Player`, `X-Access-Code`, `Content-Type` and
  the phone's address. Back to the phone come the body, the status, the content type and a
  short list of headers. Cookies never pass in either direction.
