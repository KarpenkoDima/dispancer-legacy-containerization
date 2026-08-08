# Traefik gateway

Prepare the host once from the repository root:

```bash
./setup-host.sh
```

If Docker requires elevated permissions:

```bash
sudo ./setup-host.sh
```

`setup-host.sh` explicitly creates the shared external Docker network
`traefik-public` and then starts this gateway. Every filial API joins
that shared network, while its database remains on a filial-specific internal network.

The insecure Traefik dashboard is intentionally disabled in this public example.
For a production deployment, add TLS and an authenticated dashboard only if it is needed.
