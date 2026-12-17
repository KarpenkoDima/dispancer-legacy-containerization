# Security policy and publication rules

## Never commit real healthcare data

The public repository must contain only synthetic demo records. Do not commit:

- patient exports;
- SQL production dumps;
- JSON database exports;
- screenshots containing patient data;
- backups copied from production volumes.

The demo database is `db/init-demo.sql`.

## Never commit credentials

The following are local/runtime-only:

- `.env.*`;
- `secrets/*.txt`;
- GitLab/GitHub runner tokens;
- SSH keys;
- database passwords;
- TLS private keys.

If a credential was committed to any previous repository history, deleting it in a later commit is not enough. Rotate/revoke the credential and publish from a clean sanitized history.

## Production data location

A real SQL initialization file should be stored outside the repository and supplied explicitly:

```bash
INIT_SQL_FILE=/secure/dispancer/filial7.sql ./deploy.sh 7
```

## Application security limitation

The inherited application does not implement application-level authentication and authorization. The password prompt in the UI is checked only in the browser against a constant embedded in the frontend bundle; it is not a security control. Do not expose it directly to the public Internet. Use trusted LAN/VPN/access-control boundaries until a replacement API introduces proper identity, authorization and audit controls.

## Reporting

This repository is primarily a portfolio/learning representation of a legacy modernization project. Security issues should be fixed in the deployment before any production use.
