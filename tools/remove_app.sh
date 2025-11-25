#!/bin/bash

set -e

# Default: skynode IP
DEVICE_IP=10.41.1.1

# Value must be specified by user
APP_NAME=""


usage() {
	echo "$0 [-d <device_ip>] -n <app_name> [-h]"
	echo ""
	echo "  -d device IP: Defaults to skynode"
	echo "  -n app name: Name of the app to remove"
	echo "  -h : Displays help"
	exit 1
}

remove_app(){
	echo "Removing $APP_NAME..."
	response=$(curl -X POST http://$DEVICE_IP/api/apps/v1.0/apps/$APP_NAME/remove 2>/dev/null)
	if test "${response#*"not installed"}" != "$response"; then
		echo "App is not installed. Nothing to remove."
	elif test "${response#*"OK"}" != "$response"; then
		echo "App has been removed."
	else
		echo "Request generated an unknown response: "
		echo "$response"
	fi
}


while getopts "hd:n:" arg ; do
	case "$arg" in
		h)
			usage
			;;
		d)
			DEVICE_IP="$OPTARG"
			;;
		n)
			APP_NAME="$OPTARG"
			;;
		*)
			usage
			;;
	esac
done

if [ -z "$APP_NAME" ] ; then
	usage
fi

remove_app

