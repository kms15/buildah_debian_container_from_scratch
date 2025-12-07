#!/bin/bash

# check if we have all required tools
# debootstrap is usually in /usr/sbin
PATH="${PATH}:/usr/sbin"
for tool in buildah debootstrap fakeroot chroot; do
	if ! type "${tool}" >/dev/null 2>&1; then
		echo "${tool} not found. Make sure it is installed."
		exit 1
	fi
done

# set the target architecture
arch_host="$(dpkg --print-architecture)"
arch="${arch:-${arch_host}}"
if [ "${arch}" != "${arch_host}" ]; then
	echo "Cross-build requested."
	echo "Make sure that qemu-user-static is installed if emulation is required for the target architecture."
	echo
fi

# set options for normal Debian archs or ports
pkg_debian=http://deb.debian.org/debian
pkg_ports=https://deb.debian.org/debian-ports
keyring_debian=/usr/share/keyrings/debian-archive-keyring.gpg
keyring_ports=/usr/share/keyrings/debian-ports-archive-keyring.gpg
case "${arch}" in
	amd64|arm64|armhf|i386|ppc64el|riscv64|s390x)
		pkgserver="${pkgserver:-${pkg_debian}}"
		keyring="${keyring:-${keyring_debian}}"
		;;
	alpha|hppa|hurd-amd64|hurd-i386|loong64|m68k|powerpc|ppc64|sh4|sparc64|x32)
		echo "Debian ports architecture requested."
		echo "Make sure that the debian-ports-archive-keyring package is installed on the host."
		echo
		pkgserver="${pkgserver:-${pkg_ports}}"
		keyring="${keyring:-${keyring_ports}}"
		extrainclude="--include=debian-ports-archive-keyring"
		;;
	*)
		echo "Unknown target architecture requested"
		echo "You must specify a package server and a keyring, or installation will fail."
		echo "Set pkgserver=<URL> and keyring=</path/to/keyring.gpg>"
		echo
		;;
esac

# set the Debian distribution
distribution="${distribution:-sid}"
# set the container tag
tag="localhost/debian-${arch}:${distribution}"

# create a new buildah container from scratch
container=$(buildah --arch "${arch}" from scratch)

# Unshare is required for buildah mount to work without superuser privileges.
buildah unshare bash -c "\
`# ensure chroot and other essential system tools are on the path`\
export PATH=/usr/bin:/bin:/usr/sbin ;\
`# mount the container's filesystem`\
mount_point=\$(buildah mount \"${container}\") &&\
`# install a debian minbase installation in the container's filesystem`\
fakeroot debootstrap \
	--variant=minbase \
	--arch=\"${arch}\" \
	--keyring=\"${keyring}\" \
	${extrainclude} \
	\"${distribution}\" \
	\"\${mount_point}\" \
	\"${pkgserver}\" \
	;\
`# unmount the container's filesystem to clean up`\
buildah unmount \"${container}\"\
"

# set the entrypoint, or we'll get errors from the OCI runtime on startup
buildah config --entrypoint "/bin/bash" "${container}"

# create an image from this container
buildah commit "${container}" "${tag}"

# delete the container we used to build the image
buildah rm "${container}"

echo "To create a multi-arch container manifest, use:"
echo "buildah manifest create \"localhost/debian:${distribution}\""
echo
echo "You can then add the container that was just built with:"
echo "buildah manifest add \"localhost/debian:${distribution}\" \"${tag}\""
