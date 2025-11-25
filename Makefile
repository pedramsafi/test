author ?= com.example-company
version ?= latest
deviceIp ?= 10.41.1.1
args ?=
sshPort ?= 22
sshUser ?= auterion
keyPath ?= ~/.ssh/id_rsa.pub
tmpDir ?= /tmp
interactiveFlags ?= -ti
toolsPath = tools

ifneq ($(configurationDir),)
	args += -c $(configurationDir)
endif

ifneq ($(firmwarePath),)
	args += -f $(firmwarePath)
endif

ifneq ($(artifactPath),)
artifactPath=$(shell realpath "${artifactPath}")
else
artifactPath=output/update.auterionos
endif

ifneq ($(outputArtifactPath),)
outputArtifactPath=$(shell realpath "${outputArtifactPath}")
else
outputArtifactPath=./output/update.auterionos
endif

ifneq ($(device),)
packageArgs+= --device='$(device)'
endif

ifeq ($(device),skynode)
deviceIp = 10.41.1.1
else ifeq ($(device),jetson)
deviceIp = 10.41.2.1
endif

ifneq ($(password),)
packageArgs+= --password='$(password)'
endif

ifneq ($(skipApps),)
packageArgs+= --skip-apps='$(skipApps)'
endif

ifneq ($(releaseType),)
packageArgs+= --release-type='$(releaseType)'
endif

ifneq ($(injectFMU),)
packageArgs+= --inject-fmu='$(injectFMU)'
endif

ifneq ($(forceInjectFMUConfiguration),)
packageArgs+= --force-inject-fmu-configuration='$(forceInjectFMUConfiguration)'
endif

update:
	python3 tools/update.py --artifact $(artifactPath)

fmu-update:
	tools/remote_update_fmu.sh -d ${deviceIp} -u $(sshUser) -p $(sshPort) ${args}

overlay-update:
	$(toolsPath)/copy_overlay.sh

import-ssh-key:
	scp -P $(sshPort) $(keyPath) ${sshUser}@${deviceIp}:/tmp/authorized_keys
	ssh -t -p $(sshPort) ${sshUser}@${deviceIp} "cat /tmp/authorized_keys | sudo ao-import-ssh-key.sh"

build-packager:
	docker build -t packager -f tools/Dockerfile.packager .

package-update: build-packager
ifeq ($(OS),Windows_NT)
ifneq ($(interactiveFlags),)
	powershell "(docker rm -f packager) -or (echo '')"
endif
	-mkdir output
	docker run -d --rm --name packager --privileged packager
	docker cp $(artifactPath) packager:/artifact
	docker exec ${interactiveFlags} packager \
		bash -c "/workspace/tools/package_update.sh --author=${author} --version=${version} ${packageArgs}"
	docker cp packager:/workspace/output/update.auterionos $(outputArtifactPath)
	docker stop packager
else
ifneq ($(interactiveFlags),)
	(docker rm -f packager &> /dev/null; while `docker ps -a | grep -q packager`; do sleep 1; done) || true
endif
	mkdir -p output ${tmpDir}
	docker run -d --rm --name packager --privileged -v ${tmpDir}:/tmp packager
	docker cp $(artifactPath) packager:/artifact
	docker exec ${interactiveFlags} packager \
		bash -c "/workspace/tools/package_update.sh --author=${author} --version=${version} ${packageArgs}"
	docker cp packager:/workspace/output/update.auterionos $(outputArtifactPath)
	docker stop packager
endif
