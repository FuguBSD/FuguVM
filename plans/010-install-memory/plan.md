# 010 — The install boot takes a fixed memory

## Status

The one work package can land now. It waits on nothing.

- Extends: GST-ARCH. The implementation adds a rule for the memory of the
  install boot, and a rule for the values of the `memory` directive.
- Defers: GST-IMAGES. GST-IMAGES-4 keeps its inputs, because the memory no
  longer shapes the installed disk.
- Defers: GST-CACHE. The cache-generation file takes the next number. The
  section "Effect on a cached image" gives the reason.

## Purpose

The `memory` directive shapes the installed disk of a large guest. The
image-cache key does not hash it, and the documents say that it does not shape
the disk. This plan makes the documents true: the install boot takes a fixed
memory, as it takes a fixed processor count.

## What the source of OpenBSD says

The reading below comes from `sbin/disklabel/editor.c`, on 2026-12-29.

**The automatic layout reads the physical memory.** `allocate_physmemincr` adds
the physical memory to the maximum of the swap partition. It adds two times the
physical memory to the maximum of `/var`. `/home` takes the space that remains.

**The rule applies to a large disk only.** The function works on the large
layout table, `alloc_big`. The installer selects that table for a disk of about
14 gigabytes or more.

**The effect is large.** An install with `memory 16384` on a 64G disk can give
48 gigabytes to swap and `/var`.

## What the tree says

**Each boot takes the directive.** `_start_qemu` of `lib/App/FuguVM/Guest.pm`
gives `$config->{memory}` to `-m`, on the install boot also.

**Both install modes use the automatic layout.** `install.exp` answers "a" to
the layout prompt. The response file of the autoinstall mode owns that answer,
and the automatic layout is the default of autoinstall(8).

**The key excludes the memory.** `key` of `lib/App/FuguVM/DiskCache.pm` hashes
no memory value, and `t/fuguvm/diskcache.t` asserts it. fuguvm(7) and
`DiskCache.pod` say that the memory does not shape the disk.

**The first install of a key wins.** An entry is write-once. Two guests with one
key and different memory values get the layout of the first install.

**The tool sets no memory limit.** GST-ARCH-3 removed the limit of the arm64
machine, so a large `memory` value is now a normal value.

**A fallback is dead code.** `Guest.pm` holds `MEMORY_DEFAULT => '1G'` for a
configuration with no memory. The loader applies its default of 2048 always, so
no loaded configuration reaches the fallback.

## Constraints that shape the design

**The same rule as for the processors.** The install boot takes a fixed value,
and each boot of the installed guest takes the directive. One function then
holds both rules.

**The fixed value is 2048 megabytes.** It is the default of the directive, so
the default guest installs as before. Each release of the tool installed with
that value by default.

**The key needs no new input.** A fixed install memory makes one layout for
every `memory` value.

**The loader is the boundary.** It applies the default of `memory`, so the guest
module needs no fallback of its own.

**The loader must check the value.** QEMU reads the `memory` value only after
the whole install, because the install boot takes a fixed memory. A value that
QEMU refuses must therefore fail in the loader, before the install.

**A small `memory` value does not apply to the install.** A guest with
`memory 1024` installs with 2048 megabytes. The manual must say so.

## The interface contract

No command changes. The `memory` value applies to each boot of the installed
guest. The loader refuses a `memory` value that QEMU does not read as megabytes
or gigabytes, with status 3.

The new rules read as follows. A plan names no rule number, because a number
exists after the rule lands.

- A rule of GST-ARCH: "The install boot must give the guest 2048 megabytes of
  memory. Each boot of the installed guest must give it the `memory` value. The
  automatic disk layout of the installer reads the memory, so one cached image
  then serves every `memory` value."
- A rule of GST-ARCH: "A `vm` block must accept `memory <n>`, a decimal integer
  of 1 or more. The value can end with `M`, `G`, `m` or `g`, and the unit of a
  value with no letter is the megabyte. The default must be 2048, and the loader
  must refuse each other value."

## Work package

1. Replace `MEMORY_DEFAULT` of `lib/App/FuguVM/Guest.pm` with `INSTALL_MEMORY`,
   at 2048.
2. Replace `_smp_args` with one function that returns the `-m` and the `-smp`
   arguments of a boot.
3. Give the fixed values on the install boot, and the two directives on each
   other boot.
4. Update `Guest.pod` and `DiskCache.pod`.
5. Update the `memory` entry of fuguvmrc(5), and the IMAGE CACHE section of
   fuguvm(7).
6. Refuse each `memory` value in `load_vm` of `lib/App/FuguVM/Config.pm` that
   the new rule does not accept.
7. Increase the number in `share/fuguvm/cache-generation`.
8. Add the two rules to GST-ARCH, per the section "The interface contract".
9. Keep the GST-ARCH row of `spec/STATUS.md` at `done`.
10. Delete this plan directory.

Acceptance:

- `make check` passes.
- `git grep -n MEMORY_DEFAULT` reports nothing.

## Tests

- `t/fuguvm/guest.t` must assert the `-m` and `-smp` arguments of the install
  boot, for a `memory` value that is not 2048.
- `t/fuguvm/guest.t` must assert the same arguments of an installed boot.
- `t/fuguvm/config.t` must assert the default of 2048, each accepted form, and
  each refused value. It must assert that `error` names the directive.

## What this change cannot prove

The unit gates start no guest. The layout of a large disk after an install with
a large `memory` value stays without proof here. A `disklabel` of such a guest
is the proof.

## Effect on a cached image

The fixed memory changes the install procedure outside the scripts, and no
script digest records it. An entry that an earlier tool wrote can hold a layout
that a large `memory` value shaped. The cache-generation number therefore
increases, and each key changes one time. A guest then installs again, and the
tool publishes each `base_disk` image again.

## Rollback

A revert of the implementation commit restores the directive on the install
boot. No installed disk changes, because the layout of a disk is permanent.
