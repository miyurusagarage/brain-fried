# Security

Brain Fried saves a daily count on your machine and makes no network calls, unless you open
a link to share one egg between your computers. Then it talks to the service in that link,
always encrypted, and to nothing else.

## Reporting a vulnerability

Please report vulnerabilities privately through GitHub's
**Security → Report a vulnerability** form on this repository. Do not open a
public issue.

Include what you found, how to reproduce it, and the impact you expect. We aim
to acknowledge reports within three working days.

## Scope

In scope: anything that lets another app or web content read what Brain Fried
observes (app names, chat and tab switches, input counts, agent activity), or run code in it.
Also anything that lets someone without the link see or change a shared egg, or lets the
service learn the names of apps or chats.

Out of scope: issues that require an already compromised machine or user
account.

## Supported versions

Only the latest release receives security fixes.
