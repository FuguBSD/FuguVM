# 009 — An arm64 guest takes a network device with no shared ring

## Status

The one work package can land now. It waits on nothing.

- Extends: GST-ARCH. The implementation adds a rule for the network device model
  of each architecture, and a rule for the record of that model.
- Extends: GST-INSTALL. The implementation adds a rule that makes the install
  scripts stop at once on a dead virtio device.
- Defers: GST-IMAGES. GST-IMAGES-4 keeps its text, and the model becomes one
  more input that shapes the installed disk.
- Defers: GST-CACHE. The cache-generation file keeps its number, because the key
  itself hashes the model.

## Purpose

An OpenBSD arm64 guest loses its network under QEMU. About one install of four
fails on an Apple silicon host, and `install.exp` then waits 900 seconds for a
prompt that never comes.

This plan gives an arm64 guest a network device that the defect cannot reach. It
also makes each install script stop at once when a virtio device dies.

## What the measurements say

The measurements below come from one Apple silicon host, on 2026-12-28.

**The symptom has three signs.** The guest console says "vio0: device needs
reset". A fetch in the guest shows "- stalled -". The `qemu.log` file says
"Guest moved used index from 3514 to 3329".

**The cause is in the guest kernel.** `struct vring_avail` of the OpenBSD arm64
kernel is `__packed`. The kernel therefore stores the 16-bit `avail->idx` as two
byte stores, and QEMU can read the index between them. A disassembly of the 7.8
kernel and of the 8.0 kernel shows the two stores.

**An amd64 guest is not affected.** Its kernel stores the index with one
instruction.

**The emulated Intel device holds each ring index in a register.** The guest
writes a register of the QEMU `e1000e` device with one store, and it drives the
device with em(4). Two installs with `-device e1000e,netdev=net0` passed on that
host, in the same time as virtio. The installer took `em0` with no change to
`install.exp`.

## What the tree says

**One line holds the device.** `_network_args` of `lib/App/FuguVM/Guest.pm`
holds the literal `virtio-net-pci,netdev=net0` for each architecture.

**The architecture table holds the same kind of fact.** `lib/App/FuguVM/Arch.pm`
holds `machine` and `tcg_cpu` for each architecture.

**Three places mark a disk installed.** They are the install and the cache
restore of `lib/App/FuguVM/Guest.pm`, and the snapshot restore of
`lib/App/FuguVM/CLI.pm`. An import goes through the cache restore.
`mark_installed` of `lib/App/FuguVM/State.pm` takes the architecture as a
required argument, so no path can forget it.

**One check guards an existing disk.** `_check_installed_arch` runs in `up` and
in `start`, and it names `fuguvm destroy` as the remedy.

**Each install script holds a wait of 900 seconds.** `install.exp` and
`autoinstall.exp` each wait that long for the sets, and neither one reads a
kernel message.

**The disk stays a virtio device.** `_start_qemu` attaches the disk with
`if=virtio`, so a "device needs reset" line can still come from the disk.

## Constraints that shape the design

**The device model is a fact of the architecture.** The defect belongs to one
kernel, and the kernel belongs to one architecture. No directive selects the
model, because no present need exists for one.

**An installed disk belongs to one device model.** The installer writes
`/etc/hostname.vio0` or `/etc/hostname.em0`. A disk that holds one file has no
network on the other device.

**A state with no record holds a virtio disk.** Each tool before this change
knew one model only. The check therefore refuses such a disk on arm64, and it
passes such a disk on amd64.

**The model shapes the installed disk.** GST-IMAGES-4 therefore makes it an
input of the image-cache key in the two install modes. An import installs
nothing, so its key takes no model.

**Each key of the two install modes changes.** Both scripts change, and the key
hashes the script. A conditional input that keeps the amd64 keys would therefore
keep nothing. Each import key holds.

**The tool cannot repair an imported image.** An imported arm64 image must
configure `em0` itself. The manual must say so.

## The interface contract

No directive changes, and no command changes.

`up` and `start` exit with status 1 on a disk of an other network device model.
The message names both models, and it names `fuguvm destroy`.

Each install script exits with status 1 when the console shows "device needs
reset". It writes one line that names the virtio ring defect of the guest
kernel. The tool then exits with status 9, as for each failed script. The
positional arguments of both scripts stay as they are.

The new rules read as follows. A plan names no rule number, because a number
exists after the rule lands.

- A rule of GST-ARCH: "The `arch` value must select the network device model. An
  arm64 guest must take `e1000e`, and an amd64 guest must take `virtio-net-pci`.
  The arm64 kernel of OpenBSD corrupts the shared ring of a virtio device.
  `e1000e` holds each ring index in a device register, and the guest writes a
  register with one store."
- A rule of GST-ARCH: "The state must record the network device model of an
  installed disk. `up` and `start` must refuse a disk of an other model. A state
  with no record holds a `virtio-net-pci` disk."
- A rule of GST-INSTALL: "An install script must stop with status 1 when the
  console shows `device needs reset`. It must write one line that names the
  cause."

## Work package

1. Add the network device model to the table of `lib/App/FuguVM/Arch.pm`, with
   an accessor.
2. Read the model in `_network_args` of `lib/App/FuguVM/Guest.pm`.
3. Make `mark_installed` of `lib/App/FuguVM/State.pm` take the model as a second
   required argument, and add a getter.
4. Give the model to `mark_installed` at each of the three places.
5. Extend the installed-disk check of `up` and `start` to the model.
6. Add the model to the key of `lib/App/FuguVM/DiskCache.pm`, outside the import
   mode.
7. Add one `expect_before` pattern to `install.exp` and to `autoinstall.exp`,
   after the `spawn`.
8. Update the `.pod` sidecars of `Arch`, `Guest`, `State`, `DiskCache`, and
   `Console`.
9. Update the ARCHITECTURE and IMAGE CACHE sections of fuguvm(7).
10. Add the three rules, per the section "The interface contract".
11. Keep the GST-ARCH and GST-INSTALL rows of `spec/STATUS.md` at `done`, and
    name the new tests in each note.
12. Delete this plan directory.

Acceptance:

- `make check` passes.
- `git grep -n 'virtio-net-pci' -- lib` reports the table and the fallback of
  the check only.
- A changed model in the table changes an install key, and it keeps an import
  key.

## Tests

- `t/fuguvm/arch.t` must assert the model of each architecture.
- `t/fuguvm/guest.t` must assert the `-device` argument of each architecture.
- `t/fuguvm/guest.t` must assert that `up` and `start` refuse an arm64 disk with
  no record, and a disk of an other model. It must assert that an amd64 disk
  with no record passes the check.
- `t/fuguvm/state.t` must assert that the model persists across a reload.
- `t/fuguvm/diskcache.t` must assert that the model rotates an install key, and
  that it does not rotate an import key.
- `t/scripts/expect.t` must drive each script against a loopback listener that
  writes "device needs reset". Each script must exit with status 1 and name the
  cause. The test must skip without `expect` or `telnet`.

## What this change cannot prove

The unit gates start no guest. An install on `e1000e` through the tool itself
stays without proof here. The integration tier of
`.github/workflows/integration.yml` installs an arm64 guest, and that job is the
end-to-end proof.

The disk of an arm64 guest stays a virtio device, and the same kernel code
drives its ring. This plan does not change the disk device. The new pattern of
the install scripts reports a dead disk also.

## Effect on an existing guest

Each arm64 guest that an older tool installed stops at the new check. The
operator runs `fuguvm destroy` and `fuguvm up`, and the guest installs again.
Each cached arm64 image and each cached amd64 image of the two install modes
becomes stale, and `fuguvm cache clear --stale` removes it.

## Rollback

A revert of the implementation commit restores the virtio device. A guest that
the new tool installed on arm64 then holds `/etc/hostname.em0`, and it has no
network on the old device. The old check reads no model, so it does not stop
that guest.
