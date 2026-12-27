#!/bin/sh
# ./invite.sh egg.example.com
#
# Makes a new egg to share. The first line is the link to open on each computer, and is a
# secret. The second is for EGG_KEYS, and is not.
set -eu
key=$(openssl rand 32 | openssl base64 -A | tr '+/' '-_' | tr -d '=')
password=$(printf password | openssl dgst -sha256 -hmac "$key" -r | cut -d' ' -f1)
echo "brainfried://${1:?Which address?}/#$key"
printf %s "$password" | openssl dgst -sha256 -r | cut -d' ' -f1
