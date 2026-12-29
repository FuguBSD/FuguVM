# Guests

`fuguvm` makes a real OpenBSD guest available to a test suite, on a Linux or
Darwin host and in CI. This document specifies the install, the cache, the
lifecycle, the hosts, and the target design of the open work.

<a id="gst-install"></a>

## Unattended install

- **GST-INSTALL-1** — `fuguvm` must install an OpenBSD guest without
  interaction, driven by the expect scripts and the miniroot.
- **GST-INSTALL-2** — A project must describe its guests in one `.fuguvmrc` at
  its root.
- **GST-INSTALL-3** — An install script must stop with status 1 when the console
  shows `device needs reset`. It must write one line that names the cause.

<a id="gst-cache"></a>

## The disk cache

- **GST-CACHE-1** — An installed disk must land in the cache, keyed by the
  cache-generation file, so a later `up` skips the install.

<a id="gst-lifecycle"></a>

## The lifecycle

- **GST-LIFECYCLE-1** — The tool must drive the guest lifecycle: boot, wait,
  ssh, snapshot, and shutdown.
- **GST-LIFECYCLE-2** — A repeatable operation must stay idempotent, and a
  failure must leave no orphaned process and no corrupt state.

<a id="gst-hosts"></a>

## Hosts

- **GST-HOSTS-1** — The tool must run on Linux and Darwin hosts, and on OpenBSD.

<a id="gst-mirror"></a>

## The mirror proxy

The mirror proxy caches the OpenBSD content that an install and a ports build
fetch. The content is the file sets, the packages, the source tarballs of a
release, and the distfile tree. A size cap that the operator sets bounds the
distfile tree, and the cap is off by default. The version prune bounds every
other tree. The `fuguvm mirror` command fetches and verifies one file, and it
verifies the cache. The host verifies each file that the tool itself downloads.
The guest verifies its own fetches through the proxy. The installer verifies the
sets, `pkg_add` verifies a package, and `syspatch` verifies a patch set. The
ports tree verifies a distfile against `distinfo`.

- **GST-MIRROR-1** — A mirror fetch must verify the `SHA256` manifest of the
  release under its release key, through Fugu LIB-SIGNIFY.
- **GST-MIRROR-2** — A verification failure must leave no file in the cache.
- **GST-MIRROR-3** — A `verify no` directive must turn the host proof off and
  must make the installer waive its own check, each with one warning. The
  default must stay `verify yes`. The warning that the mirror writes must not
  take the logger of the caller, because `--quiet` must not drop it.
- **GST-MIRROR-4** — A mirror fetch must download through Fugu LIB-CURL, and
  must bound the fetch at 3600 seconds. A set file is large, and a stalled
  connection must not hold the tool forever.
- **GST-MIRROR-5** — The mirror must log the URL of each fetch that reaches the
  network, because the downloader writes no progress. That line must go to the
  logger of the caller, so `--quiet` drops it.
- **GST-MIRROR-6** — A mirror must download into a private directory at
  mode 0700. The downloader writes a sibling file with a name that another
  process can guess, and it opens that file without `O_EXCL`.

<a id="gst-arch"></a>

## Guest architecture

- **GST-ARCH-1** — A `vm` block must accept `arch amd64` or `arch arm64`, and
  the value must select the QEMU binary, the firmware, and the miniroot.
- **GST-ARCH-2** — The tool must select KVM or HVF only when the host machine
  runs the instruction set of the guest. It must select TCG in every other case.
- **GST-ARCH-3** — The arm64 machine must be the plain `virt` machine, and the
  tool must set no limit on the `memory` value.
- **GST-ARCH-4** — A `vm` block must accept `cpus <n>`, a decimal integer of 1
  or more, and the default must be 2. The loader must refuse each other value.
- **GST-ARCH-5** — The install boot must give the guest two processors. Each
  boot of the installed guest must give it the `cpus` count. The installer
  selects the kernel by the processor count, so one cached image then serves
  every `cpus` value.
- **GST-ARCH-6** — The `arch` value must select the network device model. An
  arm64 guest must take `e1000e`, and an amd64 guest must take `virtio-net-pci`.
  The arm64 kernel of OpenBSD corrupts the shared ring of a virtio device.
  `e1000e` holds each ring index in a device register, and the guest writes a
  register with one store.
- **GST-ARCH-7** — The state must record the network device model of an
  installed disk. `up` and `start` must refuse a disk of an other model. A state
  with no record holds a `virtio-net-pci` disk.
- **GST-ARCH-8** — The install boot must give the guest 2048 megabytes of
  memory. Each boot of the installed guest must give it the `memory` value. The
  automatic disk layout of the installer reads the memory, so one cached image
  then serves every `memory` value.
- **GST-ARCH-9** — A `vm` block must accept `memory <n>`, a decimal integer of 1
  or more. The value can end with `M`, `G`, `m` or `g`, and the unit of a value
  with no letter is the megabyte. The default must be 2048, and the loader must
  refuse each other value.

<a id="gst-fleet"></a>

## Scriptable and parallel guests

- **GST-FLEET-1** — A project must drive several guests in one run, scriptable,
  parallel, and private to the run.

<a id="gst-transfer"></a>

## File transfer

- **GST-TRANSFER-1** — The tool must transfer files to and from a guest over
  SSH. The tool must own the quoting, and it must give exit codes that a script
  can read.

<a id="gst-images"></a>

## Image lifecycle

Three tool surfaces carry an OpenBSD disk image through its whole life. The tool
builds one image, it publishes the image as a file, and an other host consumes
that file. Every surface is a tool surface, because a consumer must never load
an `App::FuguVM` module.

- **GST-IMAGES-1** — An `autoinstall <file>` directive must install the guest
  from an autoinstall(8) response file, and the shipped expect installer must
  stay the default. The tool must serve the file to the guest from the loopback
  address only, and it must validate no answer in the file.
- **GST-IMAGES-2** — `fuguvm image export <path>` must write the installed base
  disk of the invoked VM as a full-disk image. The format is qcow2 by default,
  and a sparse raw image with `--format=raw`. The command must not overwrite an
  existing target.
- **GST-IMAGES-3** — A `base_disk <path>` directive must make an existing
  full-disk image the base image of a guest. The tool publishes it as one
  write-once cache entry for the whole project, so the tool installs nothing.
  Every cache verb and snapshot verb works on the imported entry.
- **GST-IMAGES-4** — The image-cache key must hash each input that shapes the
  installed disk of its install mode, the response file included. It must hash
  no script that the install never ran.
