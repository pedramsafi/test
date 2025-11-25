#!/bin/bash

DIR=$(dirname "$0")

# Install mender-artifact
echo "----- Installing additional tools -----"
sudo wget https://downloads.mender.io/mender-artifact/3.5.1/linux/mender-artifact -O "/tmp/mender-artifact"
sudo chmod +x "/tmp/mender-artifact"
sudo mv "/tmp/mender-artifact" /usr/local/bin/

if [ -x "$(command -v apt)" ]; then
    echo "----- Installing / updating packages -----"
    sudo apt -y --quiet --no-install-recommends install \
        sudo \
        jq \
        python3 \
        curl \
        python3-pip \
        python3-dev \
        python-is-python3 \
        qemu-user-static \
        libusb-1.0-0 \
        libxml2-utils \
        binfmt-support \
        build-essential \
        wget \
        fakeroot \
        dosfstools \
        ca-certificates \
        gnupg \
        lsb-release \
        make \
        ;

    UBUNTU_RELEASE="$(lsb_release -cs)"

    echo "----- Installing / updating pip packages -----"
    pip3 install --user -r setup/requirements.txt

    if dpkg -l | grep -q "docker.io"; then
        echo "docker.io is installed on your system, which conflicts with the docker-ce package installed by this setup."
        echo "Please remove all docker packages before attempting setup: sudo apt purge docker docker-engine docker.io containerd runc"
        exit 1
    fi

    echo "----- Setting up Docker repository -----"
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu \
    ${UBUNTU_RELEASE} stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

    sudo apt update -y --quiet

    # xenial: 16.04, bionic: 18.04
    if [[ "${UBUNTU_RELEASE}" == "xenial" ]] || [[ "${UBUNTU_RELEASE}" == "bionic" ]]; then
        # libzz2 not available for 20.04 anymore.
        sudo apt -y --quiet --no-install-recommends install libzip libbz2
        # Necessary for older versions of Ubuntu
        echo "----- Patch QEMU -----"
        sudo ./patch_qemu.sh
    else
        sudo apt -y --quiet --no-install-recommends install bzip2
    fi

    echo "----- Installing Docker  -----"
    if [[ "${UBUNTU_RELEASE}" == "xenial" ]]; then
        # Highest version of Docker available on 16.04 is 20.10.7
        sudo apt -y --quiet install docker-ce=5:20.10.7~3-0~ubuntu-$UBUNTU_RELEASE docker-ce-cli=5:20.10.7~3-0~ubuntu-$UBUNTU_RELEASE containerd.io
    elif [[ "${UBUNTU_RELEASE}" == "focal" ]]; then
        # 20.10.12 preferred on newer distros
        sudo apt -y --quiet install docker-ce=5:20.10.12~3-0~ubuntu-$UBUNTU_RELEASE docker-ce-cli=5:20.10.12~3-0~ubuntu-$UBUNTU_RELEASE containerd.io
    else
        sudo apt -y --quiet install docker-ce docker-ce-cli containerd.io docker-compose-plugin
    fi

    echo "----- Setting up Docker  -----"
    # Start docker daemon on boot and now
    sudo systemctl enable docker.service
    sudo systemctl start docker.service
    sudo usermod -aG docker "$USER"
    if ! grep -Fxq "export DOCKER_BUILDKIT=1" "/home/${USER}/.bashrc"; then
        echo "export DOCKER_BUILDKIT=1" >> "/home/${USER}/.bashrc"
    fi

elif [ -x "$(command -v pacman)" ]; then
    echo "----- Installing packages -----"
    sudo pacman -Sy --noconfirm --needed \
        docker \
        jq \
        python \
        python-pip \
        python-dev \
        curl \
        qemu-headless \
        qemu-arch-extra \
        ;
    pip install --user -r $DIR/requirements.txt
    if [ -f "/etc/arch-release" ]; then
        echo "----- Setting up docker -----"
        # Start docker daemon on boot and now
        sudo systemctl enable docker.service
        sudo systemctl start docker.service
        sudo usermod -aG docker "$USER"
        echo "export DOCKER_BUILDKIT=1" >> "/home/${USER}/.bashrc"
    fi
    # Enable running ARM docker containers, see https://www.stereolabs.com/docs/docker/building-arm-container-on-x86/
    sudo docker run --rm --privileged multiarch/qemu-user-static --reset -p yes
else
    echo "Unsupported OS"
    exit 1
fi
