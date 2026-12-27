# Service

One egg for all your computers. It keeps the egg in memory, writes nothing down, and can't
tell which apps you use.

You need Docker, and a domain on Cloudflare for a public address.

1. Make an address with Cloudflare Tunnel, so no port has to be open:

   ```bash
   cloudflared tunnel login
   cloudflared tunnel create --credentials-file tunnel/credentials.json brain-fried
   cloudflared tunnel route dns brain-fried egg.example.com
   ```

   Then write `tunnel/config.yml`:

   ```yaml
   tunnel: <the tunnel's ID>
   credentials-file: /etc/cloudflared/credentials.json
   ingress:
     - hostname: egg.example.com
       path: ^/(v1/egg|healthz)$
       service: http://service:8080
     - service: http_status:404
   ```

2. Make an invite. The link is a secret. The second line goes in `.env` as `EGG_KEYS`:

   ```bash
   ./invite.sh egg.example.com
   ```

3. Start it:

   ```bash
   docker compose up -d --build --wait
   ```

4. Open the link on each computer.

Every invite is its own egg. For more than one, separate their `EGG_KEYS` with commas.
