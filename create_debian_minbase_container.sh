#!/bin/bash

# TODO ensure buildah debootstrap fakeroot chroot are installed

# set to the DEBIAN distribution you want
distribution=sid
# set to the architecture you want (cross-build requires qemu-user-static installed)
arch="$(dpkg --print-architecture)"
#arch=amd64
#arch=arm64
#arch=i386
# set to the container tag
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
fakeroot debootstrap --variant=minbase --arch=\"${arch}\" \"${distribution}\" \"\${mount_point}\" http://deb.debian.org/debian ;\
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
