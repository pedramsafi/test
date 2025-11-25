#!/bin/bash

set -e

WORKSPACE="/workspace"
ARTIFACT_PATH="/artifact"
SKIP_APPS=0
RELEASE_TYPE="dev"
INJECT_FMU=0
DEVICE="skynode"
FORCE_INJECT_FMU_CONFIGURATION=0
[ ! -f "$ARTIFACT_PATH" ] && echo "Artifact not found" && exit 1
MENDER_ARTIFACT_VERSION="3.5.1"

function unpack_jetson() {
    # Unpack the various tars until the system image is exposed
    pushd "$1" > /dev/null

    echo "Unpacking Nvidia Jetson artifact. This might take a few minutes."
    echo "Unpacking [1 / 2]"
    tar xf ota_payload_package.tar.gz --remove-files

    # Unpack and mount rootfs from the system image
    echo "Unpacking [2 / 2]"
    mkdir -p /mnt
    tar xzf system.img -C /mnt/

    popd > /dev/null
}

function repack_jetson() {
    # Repack tars and re-generate sha1 sums
    pushd "$1" > /dev/null

    echo "Repacking Nvidia Jetson artifact. This might take a few minutes."
    echo "Repacking [1 / 3]"
    tar -czf system.img -C /mnt .

    echo "Repacking [2 / 3]"
    sha1sum system.img | cut -d " " -f 1 > system.img.sha1sum            

    echo "Repacking [3 / 3]"
    tar -czf ota_payload_package.tar.gz \
            ./layout_change \
            ./nv-l4t-bootloader-config.sh \
            ./ota_nv_boot_control.conf \
            ./base_version \
            ./bl_only_payload \
            ./bl_update_payload \
            ./board_name \
            ./kernel_only_payload \
            ./nvbootctrl \
            ./nv_bootloader_payload_updater \
            ./nv_ota_customer.conf \
            ./nv_ota_preserve_data.sh \
            ./nv_ota_rootfs_updater.sh \
            ./nv_update_engine \
            ./recovery.dtb.R32_3_4 \
            ./recovery.dtb.R32_3_4.sha1sum \
            ./recovery.img.R32_3_4 \
            ./recovery.img.R32_3_4.sha1sum \
            ./rootfs_updater.sh \
            ./update_control \
            ./xusb_only_payload \
            ./images-R32-ToT/ \
            ./ota_backup_files_list.txt \
            ./system.img \
            ./system.img.sha1sum --remove-files

    popd > /dev/null
}

function inject_ssh_keys() {
    if [[ ! -z $(cat "${1}" | grep -v '^#') ]]
    then
        echo "Injecting authorized ssh keys"
        mkdir -p /mnt/root/.ssh
        cat "${1}" >> /mnt/root/.ssh/authorized_keys
    fi
}

function usage() {
cat << EOF
    Usage:
    $0 <options ...>
        --author <author> Reverse top level domain name of oem / company
        --version <version> New version of custom AuterionOS in the format of 1.0.0
        --password <password> New root password
        --skip-apps <0|1> Default is 0. If set to 1 apps won't be injected in the artifact.
        --inject-fmu <0|1> Default is 0. If set to 1 FMU binaries (from ./fmu/binaries) will be injected.
        --force-inject-fmu-configuration <0|1> Default is 0. If set to 1 FMU config from ./fmu/config will overwrite the one in the artifact.
        --release-type <dev|prod> Default is dev (development). Sets which FMU binary to install in case of FMU binary injection.
        --skip-signing <0|1> Default is 0. If set to 1 artifact won't be signed.
    Examples:
        ./package_update.sh \
            --author=com.example-company
            --version=1.0.0 \
            --password=my_password \
            --skip-apps=0 \
            --force-inject-fmu-configuration=0 \
            --inject-fmu=0
            --release-type=dev
EOF
}

function usage_and_exit() {
    usage
    exit $1
}

if [ $# = 0 ]; then
    usage_and_exit 1
fi

for i in "$@"
do
    case $i in
        --author=*)
        AUTHOR="${i#*=}"
        ;;
        --device=*)
        DEVICE="${i#*=}"
        ;;
        --version=*)
        VERSION="${i#*=}"
        ;;
        --password=*)
        PASSWORD="${i#*=}"
        ;;
        --release-type=*)
        RELEASE_TYPE="${i#*=}"
        ;;
        --inject-fmu=*)
        if [ "${i#*=}" ==  "1" ]
        then
            INJECT_FMU=1
        fi
        ;;
        --skip-apps=*)
        if [ "${i#*=}" ==  "1" ]
        then
            SKIP_APPS=1
        fi
        ;;
        --skip-signing=*)
        if [ "${i#*=}" ==  "1" ]
        then
            SKIP_SIGNING=1
        fi
        ;;
        --force-inject-fmu-configuration=*)
        if [ "${i#*=}" ==  "1" ]
        then
            FORCE_INJECT_FMU_CONFIGURATION=1
        fi
        ;;
        *)
            # unknown option
        ;;
    esac
done

if ! mender-artifact -v | grep -q "$MENDER_ARTIFACT_VERSION"
then
    echo "Tools dependencies are not up to date. Please run *./update.sh* to update the dependencies."
    exit 1
fi

[ -z "$TMPDIR" ] && TMPDIR="/tmp"
mkdir -p "${WORKSPACE}/output" "${TMPDIR}"
TARGET_TMPDIR=$(mktemp -d -p ${TMPDIR} -t fsXXXXXXXX)
cp "$ARTIFACT_PATH" "$TARGET_TMPDIR/update.mender"
echo "Extracting Auterion artifact in ${TARGET_TMPDIR}"
mkdir -p ${TARGET_TMPDIR}/scripts
DUMP_OUTPUT=`mender-artifact dump "$ARTIFACT_PATH" --files ${TARGET_TMPDIR} --scripts ${TARGET_TMPDIR}/scripts --print-cmdline`

# Get type information directly
AOS_BASE_VERSION=$(tar -xf $ARTIFACT_PATH header.tar.gz --to-stdout | tar -xz headers/0000/type-info --to-stdout | jq '.artifact_provides."com.auterion.auterion_os.version"' | tr -d '"')
echo "AOS_BASE_VERSION: $AOS_BASE_VERSION"

if [[ "$?" == "0" ]]
then
    for w in $DUMP_OUTPUT;
    do
        if [[ ! -z "$FLAG" ]];
        then
            TARGET_DEVICE="$w"
            break
        fi
        if [[ "$w" == "--device-type" ]]
        then
            FLAG=1
        fi
    done
    echo "Artifact target device is $TARGET_DEVICE"
    if [[ "$DEVICE" != "$TARGET_DEVICE" ]]
    then
        echo "Artifact is not for $DEVICE"
        exit 1
    fi
else
    echo "Failed to extract update artifact"
    exit 1
fi

if [ "$DEVICE" == "skynode" ]; then
    if [ -f ${TARGET_TMPDIR}/partition-root ]; then
        mount ${TARGET_TMPDIR}/partition-root /mnt
    else
        echo "No root partition found. Artifact may be malformed."
        echo "Failed to package update"
        exit 1
    fi
elif [ "$DEVICE" == "jetson" ]; then

    unpack_jetson ${TARGET_TMPDIR}
else
    echo "Unknown device."
    usage_and_exit 1
fi


if [ -d "${WORKSPACE}/overlay" ] && [ -n "$(ls -A ${WORKSPACE}/overlay)" ];
then
    echo "Applying overlay"
    cp -pr "${WORKSPACE}"/overlay/* /mnt/
fi

if [ ! -z "${PASSWORD}" ]
then
    echo "Set password"
    CMD="echo -e '${PASSWORD}\n${PASSWORD}' | passwd root > /dev/null"
    chroot /mnt /bin/bash -c "$CMD"
fi

if [ "$DEVICE" == "skynode" ]; then

    mkdir -p /mnt/usr/src/app/fmu/
    if [ "$FORCE_INJECT_FMU_CONFIGURATION" == "1" ]
    then
        echo "Removing current FMU configuration from artifact"
        rm -rf /mnt/usr/src/app/fmu/config/*
    fi

    if [ -d "${WORKSPACE}/fmu/config" ]
    then
        echo "Injecting FMU configuration"
        cp -r "${WORKSPACE}/fmu/config"  /mnt/usr/src/app/fmu/
    fi

    if [ "$INJECT_FMU" == "1" ]
    then
        echo "Injecting FMU binaries"
        rm -rf /mnt/usr/src/app/fmu/binaries
        cp -a ${WORKSPACE}/fmu/binaries/${RELEASE_TYPE}/.  /mnt/usr/src/app/fmu/binaries/
    fi

fi

if [ "$SKIP_APPS" == "0" ]
then
    apps=(`find ${WORKSPACE}/apps/ -maxdepth 1 -name "*.auterionos"`)
    for app in "${apps[@]}"
    do
        app_name=`basename $app .auterionos`
        echo "Injecting app $app_name"
        mkdir -p /mnt/usr/src/custom
        cp "$app"  /mnt/usr/src/custom/

    done
fi

KEYS_FILE="${WORKSPACE}/config/authorized_keys"
if  [ -f ${KEYS_FILE} ]
then
    if  [ -f "${WORKSPACE}/authorized_keys" ]
    then
        echo "NOTE: authorized_keys file exists both in ./config/ and project root. The one under ./config/ takes precedence. Please (re)move the duplicate file from the project root to disable this message."
    fi
    inject_ssh_keys $KEYS_FILE
else
    if  [ -f "${WORKSPACE}/authorized_keys" ]
    then
        echo "NOTE: Keeping the authorized_keys file in the root directory is deprecated. Move it to ./config/ to disable this message."
        KEYS_FILE="${WORKSPACE}/authorized_keys"
        inject_ssh_keys $KEYS_FILE
    fi
fi


# Only inject if the file exists and contains non-comment lines (i.e. actual variables)
if [ -f "${WORKSPACE}/config/auterion_os.env" ] && [[ ! -z $(cat "${WORKSPACE}"/config/auterion_os.env | grep -v '^#') ]]
then
    echo "Injecting Auterion environment variables"
    cat "${WORKSPACE}/config/auterion_os.env" >> /mnt/usr/config/auterion.env
fi

if [ -f "${WORKSPACE}/config/hostname" ]
then
    echo "Injecting hostname"
    CURRENT_HOSTNAME=`cat /mnt/etc/hostname`
    NEW_HOSTNAME=`cat ${WORKSPACE}/config/hostname`
    cp ${WORKSPACE}/config/hostname /mnt/etc/hostname
    sed -i "s/${CURRENT_HOSTNAME}/${NEW_HOSTNAME}/g" /mnt/etc/hosts
fi

if [ "$DEVICE" == "skynode" ]; then
    umount /mnt
else
    # Device is Jetson
    repack_jetson ${TARGET_TMPDIR}
fi

## Prepare scripts arguments
SCRIPTS_DIR=${TARGET_TMPDIR}/scripts/*
SCRIPTS_ARG=""
for script in $SCRIPTS_DIR;
do
    if [ ! -z "${PASSWORD}" ]
    then
        if echo ${script} | grep -q "ArtifactInstall_Leave_04";
        then
            continue
        fi
    fi
    SCRIPTS_ARG="${SCRIPTS_ARG} --script ${script}"
done

## Package update
echo "Package update.."
if [ -f "${WORKSPACE}/keys/artifact/private.key" ] && [ "$SKIP_SIGNING" != "1" ]
then
    SIGNING_ARG="-k ${WORKSPACE}/keys/artifact/private.key"
fi
mkdir -p ${WORKSPACE}/output

if [ "$DEVICE" == "skynode" ]; then
    mender-artifact write rootfs-image \
        --no-checksum-provide \
        -t "$DEVICE" \
        -n ${AUTHOR}.auterionos:${VERSION} \
        --software-version ${VERSION} \
        -f ${TARGET_TMPDIR}/partition-root \
        --provides rootfs-image.version:${VERSION} \
        --provides "com.auterion.auterion_os.version:${AOS_BASE_VERSION}" \
        ${SCRIPTS_ARG} \
        ${SIGNING_ARG} \
        -o ${WORKSPACE}/output/update.auterionos

else
    # Device is Jetson
    mender-artifact write module-image \
        -T rootfs-image-jetson \
        -t "$DEVICE" \
        -n "${AUTHOR}.auterionos:$VERSION" \
        --provides "com.auterion.auterion_os.version:${AOS_BASE_VERSION}" \
        -f "${TARGET_TMPDIR}/ota_payload_package.tar.gz" \
        -f "${TARGET_TMPDIR}/ota_tools_aarch64.tbz2" \
        ${SCRIPTS_ARG} \
        -o "${WORKSPACE}/output/update.auterionos"
fi
#rm -rf "$TARGET_TMPDIR"

echo "Update packaged"

