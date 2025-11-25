#!/bin/bash

DIR=`dirname $(realpath $0)`
TEMPPATH=$(mktemp -d -t testXXXXXXXX)

# Check if mender-artifact is installed
echo "Verifying mender installation"
if [ -f "/usr/local/bin/mender-artifact" ];
then
    mender-artifact -version &> /dev/null
    if [ "$?" != "0" ]
    then
        echo "Mender-artifact binary found, but cannot be executed"
        echo "Troubleshooting:"
        echo " -> Did you run the setup.sh script?"
        exit 1
    fi
else
    if [ "$?" != "0" ]
    then
        echo "Mender-artifact binary not found"
        echo "Troubleshooting:"
        echo " -> Did you run the setup.sh script?"
        exit 1
    fi
fi

# Check if docker is installed and running
echo "Verifying docker installation"
if ! command -v docker > /dev/null;
then
    echo "Docker not found"
    echo "Troubleshooting:"
    echo " -> Did you run the setup.sh script?"
    echo " -> Did you install docker: 'apt update && apt install docker.io'"
    exit 1
fi

docker ps > /dev/null
if [ "$?" != "0" ]
then
    echo "Docker is not running"
    echo "Troubleshooting:"
    echo " -> Did you run the setup.sh script?"
    echo " -> Did you add your user to the docker group: 'sudo usermod -aG docker $USER'?"
    echo " -> Did you restart your session, use another terminal or restart your laptop?"
    exit 1
fi

# Check if qemu is installed and patched correctly
echo "Verifying qemu installation"
if [ -d "/var/lib/binfmts" ]; then
    for f in /var/lib/binfmts/qemu-*
    do
        qemu=$(basename $f)
        if [ -f "/proc/sys/fs/binfmt_misc/${qemu}" ]; then
            flags=$(cat /proc/sys/fs/binfmt_misc/${qemu} | grep flags)
            if [ ! -z "${flags##*F*}" ]; then
                echo "QEMU not patched"
                echo "Troubleshooting:"
                echo " -> Did you run the setup.sh script?"
                echo " -> Did you patch your qemu-user-static installation: 'sudo ./setup/patch_qemu.sh'"
                exit 1
            fi
        fi
    done
else
    echo "QEMU not found"
    echo "Troubleshooting:"
    echo " -> Did you run the setup.sh script?"
    echo " -> Did you install qemu-user-static: 'apt update && apt install qemu-user-static'"
    exit 1
fi

# Check if we can build a simple container for arm64 architecture
echo "Verifying docker build support for arm64 architecture"
cat <<EOF > ${TEMPPATH}/Dockerfile.test
    FROM arm64v8/ubuntu:focal
    RUN echo 1
EOF
docker build -f ${TEMPPATH}/Dockerfile.test ${TEMPPATH} &> ${TEMPPATH}/log
if [ "$?" != "0" ]
then
    "Failed to build arm64 container"
    echo "Troubleshooting:"
    if  [ cat ${TEMPPATH}/log | grep -q 'exec user process caused: exec format error' ]
    then
        echo " -> Did you run the setup.sh script?"
        echo " -> Did you install qemu-user-static: 'apt update && apt install qemu-user-static'"
        echo " -> Did you patch your qemu-user-static installation: 'sudo ./setup/patch_qemu.sh'"
    fi
    echo " -> Are you connected to the Internet?"
    echo " -> Did you run the setup.sh script?"
    exit 1
fi

# Check if python and required modules are installed
echo "Verifying python installation"
if ! command -v python3 > /dev/null;
then
    echo "Python3 not found"
    echo "Troubleshooting:"
    echo " -> Did you run the setup.sh script?"
    echo " -> Did you install python3: 'apt update && apt install python3'"
    exit 1
fi

if ! command -v pip3 > /dev/null;
then
    echo "pip3 not found"
    echo "Troubleshooting:"
    echo " -> Did you run the setup.sh script?"
    echo " -> Did you install pip3: 'apt update && apt install python3-pip'"
    exit 1
fi

pip3 list > ${TEMPPATH}/pip_list
if ! cat ${TEMPPATH}/pip_list | grep -q 'tqdm'
then
    echo "tqdm python module not found"
    echo "Troubleshooting:"
    echo " -> Did you run the setup.sh script?"
    echo " -> Did you install python modules: 'pip3 install --user -r setup/requirements.txt'"
    echo " -> Did you install tqdm modules: 'pip3 install --user tqdm'"
    exit 1
fi

if ! cat ${TEMPPATH}/pip_list | grep -q 'requests-toolbelt'
then
    echo "requests-toolbelt python module not found"
    echo "Troubleshooting:"
    echo " -> Did you run the setup.sh script?"
    echo " -> Did you install python modules: 'pip3 install --user -r setup/requirements.txt'"
    echo " -> Did you install requests-toolbelt modules: 'pip3 install --user requests-toolbelt'"
    exit 1
fi

if ! cat ${TEMPPATH}/pip_list | grep -q 'pyserial'
then
    echo "pyserial python module not found"
    echo "Troubleshooting:"
    echo " -> Did you run the setup.sh script?"
    echo " -> Did you install python modules: 'pip3 install --user -r setup/requirements.txt'"
    echo " -> Did you install pyserial modules: 'pip3 install --user pyserial'"
    exit 1
fi

# Check free disk space
FREE=`df -k --output=avail "/" | tail -n1`
if [[ $FREE -lt 20971520 ]] # 20G = 20*1024*1024k
then
    echo "Less than 20Gb of disk space available."
    echo "You might experience issues while packaging an update or build an application."
fi;
