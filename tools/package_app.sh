#!/bin/bash

DIR=$(dirname "$0")
WORKSPACE=$(pwd)
DEVICE="skynode"
MENDER_ARTIFACT_VERSION="3.5.1"

function usage() {
cat << EOF
    Usage:
    $0 <options ...>
        --app <app>
        --author <author> Reverse top level domain name of oem / company
        --version <version> New version of the app in the format of 1.0.0
    Examples:
        ./package.sh \
            --app=myapp \
            --author=com.example-company \
            --version=1.0.0
EOF
}

function usage_and_exit() {
    usage
    exit "$1"
}

if [ $# = 0 ]; then
    usage_and_exit 1
fi

for i in "$@"
do
    case $i in
        --app=*)
        APP_NAME="${i#*=}"
        ;;
        --author=*)
        AUTHOR="${i#*=}"
        ;;
        --version=*)
        VERSION="${i#*=}"
        ;;
        --device=*)
        DEVICE="${i#*=}"
        ;;
        *)
            # unknown option
        ;;
    esac
done

[ -z "$APP_NAME" ] && echo "App name is missing" && exit 1
[ -z "$VERSION" ] && echo "Warning: App version is missing. Will use 1.0.0 by default" && VERSION=1.0.0

if [ -f "${DIR}/../keys/app/private.key" ]
then
    SIGNING_ARG="-k ${DIR}/../keys/app/private.key"
fi

TMPDIR="$(mktemp -d /tmp/${AUTHOR}.${APP_NAME}.XXXXXX)"
VERSION_FILE="$TMPDIR/version"
APP_FILE="$TMPDIR/app.yml"
IMAGE_FILE="$WORKSPACE/output/${AUTHOR}.${APP_NAME}_${VERSION}.image"
OUTPUT_FILE="$WORKSPACE/output/${AUTHOR}.${APP_NAME}_${VERSION}.auterionos"
SOFTWARE_NAME="${AUTHOR}.$APP_NAME"
ARTIFACT_NAME="${AUTHOR}.${APP_NAME}:${VERSION}"
SETTINGS_FILE="$TMPDIR/settings.default.env"
SETTINGS_FILE_SRC="$WORKSPACE/settings.default.env"

if ! mender-artifact -v | grep -q "$MENDER_ARTIFACT_VERSION"
then
    echo "Tools dependencies are not up to date. Please run *./update.sh* to update the dependencies."
    exit 1
fi

[ ! -f "$IMAGE_FILE" ] && echo "No image to package" && exit 1

if [ -f "$SETTINGS_FILE_SRC" ]
then
    cp "$SETTINGS_FILE_SRC" "$SETTINGS_FILE"
else
    touch $SETTINGS_FILE
fi

echo "$VERSION" > "$VERSION_FILE"
cp "$WORKSPACE/app.yml" "$APP_FILE"

# Replace placeholders in docker-compose.yaml file
sed -i "s/#VERSION#/$VERSION/g" "$APP_FILE"
sed -i "s/#AUTHOR#/$AUTHOR/g" "$APP_FILE"

# Generate artifact
mender-artifact write module-image \
    -t "$DEVICE" \
    -o $OUTPUT_FILE \
    -T docker \
    -n "${ARTIFACT_NAME}" \
    --software-filesystem docker-app \
    --software-name "$SOFTWARE_NAME" \
    --software-version "$VERSION" \
    ${SIGNING_ARG} \
    -f "$APP_FILE" \
    -f "$VERSION_FILE" \
    -f "$IMAGE_FILE" \
    -f "$SETTINGS_FILE"

echo "Wrote to file ${OUTPUT_FILE}"
echo "Name that will be visible on Auterion Suite is: ${ARTIFACT_NAME}"
