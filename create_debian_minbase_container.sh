#!/bin/bash

# debootstrap is usually in /usr/sbin
PATH="${PATH}:/usr/sbin"
for tool in buildah debootstrap fakeroot chroot; do
	if ! type "${tool}" >/dev/null 2>&1; then
		echo "${tool} not found. Make sure it is installed."
		exit 1
	fi
done
if [ -n "${pkgserver}" -a -z "${keyring}" ]; then
	echo "Custom package server set. Make sure the appropriate release key is installed."
	echo "For Debian ports, install the package debian-ports-archive-keyring and set"
	echo "keyring=/usr/share/keyrings/debian-ports-archive-keyring.gpg"
fi

# set to the DEBIAN distribution you want
distribution="${distribution:-sid}"
# set to the architecture you want (cross-build requires qemu-user-static installed)
arch_host="$(dpkg --print-architecture)"
arch="${arch:-${arch_host}}"
# set to the container tag
tag="localhost/debian-${arch}:${distribution}"
# set the package source
pkg_debian=http://deb.debian.org/debian
pkg_ports=https://deb.debian.org/debian-ports
pkgserver="${pkgserver:-${pkg_debian}}"
keyring_debian=/usr/share/keyrings/debian-archive-keyring.gpg
keyring_ports=/usr/share/keyrings/debian-ports-archive-keyring.gpg
keyring="${keyring:-${keyring_debian}}"

# create a new buildah container from scratch
container=$(buildah --arch "${arch}" from scratch)

# Unshare is required for buildah mount to work without superuser privileges.
buildah unshare bash -c "\
`# ensure chroot and other essential system tools are on the path`\
export PATH=/usr/bin:/bin:/usr/sbin ;\
`# mount the container's filesystem`\
mount_point=\$(buildah mount \"${container}\") &&\
`# install a debian minbase installation in the container's filesystem`\
fakeroot debootstrap --variant=minbase --arch=\"${arch}\" --keyring=\"${keyring}\" \"${distribution}\" \"\${mount_point}\" \"${pkgserver}\" ;\
`# unmount the container's filesystem to clean up`\
buildah unmount \"${container}\"\
"

# create an image from this container
buildah commit "${container}" "${tag}"

# delete the container we used to build the image
buildah rm "${container}"

echo "To create a multi-arch container manifest, use:"
echo "buildah manifest create \"localhost/debian:${distribution}\""
echo
echo "You can then add the container that was just built with:"
echo "buildah manifest add \"localhost/debian:${distribution}\" \"${tag}\""
