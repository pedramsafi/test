#!/bin/bash

DIR=$(dirname "$0")

function red_echo(){
    echo -e "\x1B[31m $1 \x1B[0m"
    if [ ! -z "${2}" ]; then
    echo -e "\x1B[31m $($2) \x1B[0m"
    fi
}

# Sanity check
echo "---- Sanity checks before update ----"
sudo su "$USER" -c "$DIR/setup/sanity_check.sh"
if [ "$?" == "0" ]
then
    echo "----- Skipped Update -----"
    echo "Sanity checks passed prior to installation. Skipping installation."
    exit 0
fi

# Setup dependencies
"$DIR/setup/setup_dependencies.sh"
if [ "$?" != "0" ]
then
    red_echo "----- Setup incomplete -----"
    red_echo "There was a problem setting up the dependencies. Check the output above for more details."
    exit 1
fi

# Sanity check
echo "---- Sanity checks post installation----"
sudo su "$USER" -c "$DIR/setup/sanity_check.sh; exit"

echo "----- Update done -----"
echo "In order to complete the setup reboot your computer"