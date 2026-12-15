#!/usr/bin/env bash
# Serve the static export with Apache 2.4 (mod_rewrite + mod_headers, .htaccess
# allowed, as on shared hosting) and check that it behaves like the live site.
# Usage: scripts/test/export-apache.sh   (needs docker; runs rebar3 as prod compile)
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
name=asobi-site-export-test-$$
port=${PORT:-18080}
fails=0

cleanup() {
	docker rm -f "$name" >/dev/null 2>&1 || true
	rm -rf "$work"
}
trap cleanup EXIT

(cd "$root" && rebar3 as prod compile >/dev/null && scripts/export.escript "$work/site" >/dev/null)

# Local Apache has no TLS, so the copy under test drops the HTTPS redirect,
# which is checked on its own further down against the untouched file.
cp "$work/site/.htaccess" "$work/htaccess.orig"
grep -v -e '%{HTTPS} off' -e 'https://%{HTTP_HOST}' -e 'acme-challenge' "$work/htaccess.orig" >"$work/site/.htaccess"

# A planted script stands in for a file uploaded with a stolen deploy key.
echo '<?php echo "ran";' >"$work/site/probe.php"

docker run -d --name "$name" -p "127.0.0.1:$port:80" -v "$work/site:/usr/local/apache2/htdocs:ro" httpd:2.4 \
	sh -c "sed -i -e 's/^#LoadModule rewrite_module/LoadModule rewrite_module/' \
		-e 's/^#LoadModule headers_module/LoadModule headers_module/' \
		-e '/<Directory \"\/usr\/local\/apache2\/htdocs\">/,/<\/Directory>/ s/AllowOverride None/AllowOverride All/' \
		conf/httpd.conf && httpd-foreground" >/dev/null

for _ in $(seq 1 30); do curl -s -o /dev/null "http://127.0.0.1:$port/" && break; sleep 1; done

check() {
	local desc=$1 expected=$2 actual=$3
	if [ "$expected" = "$actual" ]; then
		echo "ok    $desc"
	else
		echo "FAIL  $desc: expected '$expected', got '$actual'"
		fails=$((fails + 1))
	fi
}

status() { curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port$1"; }
ctype() { curl -s -o /dev/null -w '%{content_type}' "http://127.0.0.1:$port$1"; }
location() { curl -s -o /dev/null -w '%{redirect_url}' "http://127.0.0.1:$port$1"; }
header() { curl -s -D - -o /dev/null "http://127.0.0.1:$port$1" | tr -d '\r' | grep -i "^$2:" | cut -d' ' -f2- | head -1; }

check "home" 200 "$(status /)"
check "home is html" "text/html; charset=utf-8" "$(ctype /)"
check "page without extension" 200 "$(status /docs/quickstart)"
check "section page next to its folder" 200 "$(status /docs)"
check "no trailing-slash redirect" 200 "$(status /docs/learn/orientation)"
check "markdown twin" "text/markdown; charset=utf-8" "$(ctype /docs/quickstart.md)"
check "root markdown twin" 200 "$(status /index.md)"
check "rss" "application/rss+xml; charset=utf-8" "$(ctype /blog/rss.xml)"
check "sitemap" 200 "$(status /sitemap.xml)"
check "llms.txt" 200 "$(status /llms.txt)"
check "asset" 200 "$(status /assets/js/app.js)"
check "unknown path" 404 "$(status /no-such-page)"
check "no directory listing" 403 "$(status /assets/js/)"
check "moved route" 301 "$(status /docs/erlang/getting-started)"
check "moved route target" "http://127.0.0.1:$port/docs/erlang/api" "$(location /docs/erlang/getting-started)"
check "closed cloud page" "http://127.0.0.1:$port/docs/self-host" "$(location /cloud)"
check "closed cloud docs" "http://127.0.0.1:$port/docs/self-host" "$(location /docs/cloud)"

slug=$(find "$work/site/blog" -name '*.html' -printf '%f\n' | head -1 | sed 's|\.html$||')
check "blog post" 200 "$(status "/blog/$slug")"

check "php file denied" 403 "$(status /probe.php)"

check "csp header" "default-src 'self'" "$(header / content-security-policy | cut -d';' -f1)"
check "nosniff header" "nosniff" "$(header / x-content-type-options)"
check "hsts header" "max-age=31536000" "$(header / strict-transport-security)"

if grep -B1 'RewriteCond %{HTTPS} off' "$work/htaccess.orig" | grep -qF 'RewriteCond %{REQUEST_URI} !^/\.well-known/acme-challenge/'; then
	echo "ok    acme challenge exempt from the https redirect"
else
	echo "FAIL  acme challenge would be redirected to https"
	fails=$((fails + 1))
fi

if grep -q 'RewriteCond %{HTTPS} off' "$work/htaccess.orig" &&
	grep -q 'RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} \[R=301,L\]' "$work/htaccess.orig"; then
	echo "ok    https redirect rule present"
else
	echo "FAIL  https redirect rule missing"
	fails=$((fails + 1))
fi

echo "$fails failure(s)"
[ "$fails" -eq 0 ]
