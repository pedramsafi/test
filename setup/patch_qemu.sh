#!/bin/bash

set -e

function patch_qemu() {
    FILE=$1
    qemu=$(basename $FILE)
    echo "Patch $qemu"

    if [ -f "/proc/sys/fs/binfmt_misc/${qemu}" ]; then
        flags=$(cat /proc/sys/fs/binfmt_misc/${qemu} | grep flags)
        if [ -z "${flags##*F*}" ]; then
            echo "${qemu} is already patched."
        else
            cat $FILE | head -n 6 > /tmp/$qemu
            printf "\nyes\n\nyes" >> /tmp/$qemu
            cp /tmp/$qemu $FILE
            echo "Patched."
        fi
    else
        echo "${qemu} not installed."
    fi
}

if [ -d "/var/lib/binfmts" ]; then
    for f in /var/lib/binfmts/qemu-*
    do
        patch_qemu $f
    done
    echo "You need to restart your computer."
else
    echo "Directory ${DIR} doesn't exist. Please install qemu-user-static."
fi
