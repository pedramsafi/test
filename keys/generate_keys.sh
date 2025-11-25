#!/bin/sh

set -e

usage() {
cat << EOF
    Usage:
    $0 <options ...>
        --app generate keys for app signing
        --artifact generate keys for artifact signing
    Examples:
        ./generate_keys.sh --artifact
EOF
}

if [ "$1" = "--artifact" ]
then
    TARGET="artifact"
elif [ "$1" = "--app" ]
then
    TARGET="app"
else
    usage
    exit 2
fi

mkdir -p "$TARGET"
openssl genpkey -algorithm RSA -out "$TARGET/private.key" -pkeyopt rsa_keygen_bits:3072
openssl rsa -in "$TARGET/private.key" -out "$TARGET/private.key"
openssl rsa -in "$TARGET/private.key" -out "$TARGET/public.key" -pubout
