# Deploying asobi_site

asobi.dev is served as static files from the Hetzner Webhosting package that
also carries asobi.dev mail (agent_lab ADR 0003). Every route is rendered to a
file by `asobi_site_export`, so the host runs no Erlang and needs no patching.
The Nova release still builds and runs locally.

## Deploying a change

Merging to `main` deploys. `.github/workflows/deploy.yml`:

1. exports the site (`scripts/export.escript _site`), with `.htaccess` for
   redirects, security headers and a block on scripts such as `.php`;
2. writes `version.txt` (the commit) and `manifest.txt` (sha256 of every file);
3. runs `rclone sync` over SFTP into the site's folder, checking the host key
   against `deploy/known_hosts`;
4. fails unless `https://asobi.dev/version.txt` shows the commit it deployed.

`sync` deletes anything in the folder that is not in the export, so a file
uploaded by hand does not survive the next deploy.

To check the export locally with Apache: `scripts/test/export-apache.sh`.

## Rollback

Actions, Deploy, Run workflow, with `ref` set to an earlier commit on `main`.
The workflow refuses commits that are not on `main`.

## Setup (once)

In konsoleH:
- add `asobi.dev` (and `www`) with its own document root under `public_html/`,
  and Let's Encrypt for both;
- add an ed25519 public key to the main FTP user, made for this deploy only;
  set that user's password to a long random value stored nowhere CI can read.

In GitHub, a `production` environment on this repo with deployment branches
limited to `main`, holding:

| Kind | Name | Value |
|---|---|---|
| secret | `WEBHOSTING_SSH_KEY` | the private key |
| variable | `WEBHOSTING_HOST` | `www744.your-server.de` |
| variable | `WEBHOSTING_USER` | the main FTP user |
| variable | `WEBHOSTING_DIR` | the document root, e.g. `public_html/asobi.dev` |

`deploy/known_hosts` pins the host's keys. Compare them with the fingerprints
konsoleH shows before the first deploy, and update the file through a PR if
Hetzner rotates them.

## Cut-over from the cluster

1. Run the workflow once: the upload succeeds and the last step fails, because
   asobi.dev still points at the cluster.
2. Check the webhosting copy before DNS moves, against the IPv4 konsoleH lists
   for the domain (`www744.your-server.de` is `167.235.121.173`):
   `curl --resolve asobi.dev:443:<ip> https://asobi.dev/version.txt`. Before
   the certificate is issued, add `-k`; step 4 checks the certificate.
3. Lower the TTL, then point `@` A/AAAA at the webhosting IPv4/IPv6 at deSEC
   and add CAA `0 issue "letsencrypt.org"`.
4. Re-run the workflow; it passes once `version.txt` is served.
5. The cluster deployment (`deploy/k8s/`, `Dockerfile`, `docker-publish.yml`)
   goes with the cluster.

## Verifying the sovereign story after deploy

Before publishing links, run these checks:

```bash
# TLS cert issuer and IP location
curl -v https://asobi.dev 2>&1 | grep -E 'issuer|Server:'
dig asobi.dev +short

# No US CDN/font leaks on the rendered page
curl -s https://asobi.dev | grep -Ei 'googleapis|gstatic|cloudflare|fly\.dev|fontawesome|jsdelivr|unpkg|cloudfront'
# ^ should return nothing. Fonts are self-hosted under /assets/fonts/.

# Plausible script loads from plausible.io (EU-hosted)
curl -s https://asobi.dev | grep plausible.io
```

Every third-party request from the page should resolve to an EU-sovereign provider (Hetzner, Plausible, Tally). Any hit to `googleapis.com`, `gstatic.com`, `fonts.google.com`, Cloudflare edge, or Fly.dev is a bug to fix before the page goes live with its EU-sovereign claim.

## Cost expectation

- Hosting: the Webhosting S package that already carries asobi.dev mail (~€0 extra)
- Plausible Analytics: ~€9/mo (lowest tier)
- Tally: free tier covers 100 signups/month — upgrade later if needed
- Domain renewal (asobi.dev): included in existing budget

**Total recurring: ~€9/mo** for the marketing site (down from ~€15–20/mo on Clever).
