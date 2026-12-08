# Instructions for Claude

This repository is the single source of truth for the domain `ahokkonen.dev`, Azure hosting conventions
and how apps get a subdomain. README.md is in Russian; answer the user in Russian.

- Before any work on DNS, custom domains, Azure resources, Entra ID sign-in or deploy pipelines in any
  of our projects, read README.md here and follow it.
- Every DNS change goes through `scripts/cf-dns.sh`. Update the subdomain registry table in README.md in
  the same commit.
- Azure custom domains: CNAME without Cloudflare proxy, plus `TXT asuid.<app>` with the site's
  verification id. Add the new address to the app's Entra ID redirect URIs.
- New resource groups: `rg-antec-<app>` in swedencentral with the four required tags on the group.
- Never write the Cloudflare token to a file, commit, workflow variable or chat. In cloud sessions the
  proxy injects it for api.cloudflare.com.
