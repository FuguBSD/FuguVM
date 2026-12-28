# 008 — A processor directive, and no memory limit on an arm64 guest

## Status

The one work package can land now. It waits on nothing.

- Extends: GST-ARCH. The implementation adds a rule for the arm64 machine, a
  rule for the `cpus` directive, and a rule for the install boot.
- Defers: GST-IMAGES. GST-IMAGES-4 keeps its inputs, because the install boot
  keeps a fixed processor count.
- Defers: GST-CACHE. The cache-generation file keeps its number, because the
  installed disk does not change.

## Purpose

A user builds a large program in an OpenBSD 7.8 arm64 guest, on an Apple silicon
host with QEMU 11.1.3 and HVF. Two limits of the tool stop that user.

1. A `memory` value above 3072 fails. QEMU reports "Addressing limited to 32
   bits", and the guest does not start.
2. The guest has two processors always, and no directive changes the count.

This plan removes the first limit, and it adds a `cpus` directive for the
second.

## What the tree says

The measurements below come from the checkout, on 2026-12-28.

**The arm64 machine holds the memory limit.** `lib/App/FuguVM/Arch.pm` sets
`machine => 'virt,highmem=off'`. That option keeps each device and all memory
below 4 gigabytes. The option dates from the initial commit, and no comment
gives a reason.

**The plain machine works on this host.** The cached OpenBSD 7.8 arm64 image
booted with `-M virt -accel hvf -cpu host -m 8192 -smp 2`. It reached `login:`
with "real mem = 8582848512 (8185MB)" and two processors. An image that the old
machine installed therefore boots on the new machine.

**The processor count is a constant.** `lib/App/FuguVM/Guest.pm` holds
`CPU_COUNT => 2`, and `_start_qemu` gives it to `-smp` on each boot.

**The loader does not validate `memory`.** `App::FuguVM::Config->load_vm`
applies the default of 2048 only. This plan does not change that.

**`fuguvm status` shows no memory.** The report holds the ports, the
architecture, and the accelerator. This plan therefore adds no processor count
to it.

## Constraints that shape the design

**The installer selects the kernel by the processor count.** With two or more
processors, the installer makes `bsd.mp` the kernel. With one processor, it
keeps the single-processor `bsd`. A count of 1 at install time therefore makes a
different disk.

**One cached image must serve every `cpus` value.** The install boot therefore
keeps a fixed count of 2, and `cpus` applies to each boot of the installed
guest. GST-IMAGES-4 then needs no new input, and a change to `cpus` hits the
same cache entry.

**The loader is the boundary.** `load_vm` validates `arch` and the ports one
time, and no module downstream repeats a check. `cpus` follows the same rule.

**The tool sets no upper limit.** The host and the accelerator bound the count,
and QEMU knows both. A count that the host cannot give makes QEMU fail at the
start, and the tool prints the QEMU log.

## The interface contract

A `vm` block takes one new directive:

```text
cpus <n>
```

The value is a decimal integer of 1 or more, with no leading zero. The default
is 2. Each other value makes `load_vm` return undef, and `error` names the
directive and the value. `fuguvm` then exits with status 3, as for an unknown
`arch`.

The new rules read as follows. A plan names no rule number, because a number
exists after the rule lands.

- A rule of GST-ARCH: "The arm64 machine must be the plain `virt` machine, and
  the tool must set no limit on the `memory` value."
- A rule of GST-ARCH: "A `vm` block must accept `cpus <n>`, a decimal integer of
  1 or more, and the default must be 2. The loader must refuse each other
  value."
- A rule of GST-ARCH: "The install boot must give the guest two processors. Each
  boot of the installed guest must give it the `cpus` count. The installer
  selects the kernel by the processor count, so one cached image then serves
  every `cpus` value."

## Work package

1. Set the arm64 machine of `lib/App/FuguVM/Arch.pm` to `virt`.
2. Add `DEFAULT_CPUS` to `lib/App/FuguVM/Config.pm`, and apply it in `load_vm`.
3. Validate `cpus` in `load_vm`, beside the port check.
4. Rename `CPU_COUNT` of `lib/App/FuguVM/Guest.pm` to a name that says "install
   boot".
5. Give `-smp` the fixed count on the install boot, and the `cpus` value on each
   other boot.
6. Add `cpus` to the template of `fuguvm init`, and to each sample under
   `share/fuguvm/`.
7. Add `cpus` to fuguvmrc(5), and name it in the cache text of fuguvm(7).
8. Update the `.pod` sidecars of `Arch`, `Config`, `Guest`, and `DiskCache`.
9. Add the three rules to GST-ARCH, per the section "The interface contract".
10. Keep the GST-ARCH row of `spec/STATUS.md` at `done`, and name the new tests
    in its note.
11. Delete this plan directory.

Acceptance:

- `make check` passes.
- `git grep -n highmem` reports nothing.
- `load_vm` returns `cpus` 2 for a block that holds no `cpus` line.
- `load_vm` refuses `0`, `-1`, `02`, `1.5`, and `many`.

## Tests

- `t/fuguvm/arch.t` must assert that the arm64 machine is `virt`.
- `t/fuguvm/config.t` must assert the default, one accepted value, and each
  refused value. It must assert that `error` names the directive.
- `t/fuguvm/guest.t` must assert the `-smp` arguments of the install boot and of
  an installed boot, for a `cpus` value that is not 2.
- `t/fuguvm/diskcache.t` must assert that a change to `cpus` keeps the cache
  key.
- `t/fuguvm/cli.t` must assert that `fuguvm init` writes the directive.

## What this change cannot prove

The unit gates start no guest. A boot with more than two processors, and a boot
with more than 3072 megabytes through the tool itself, stay without proof here.
The integration tier of `.github/workflows/integration.yml` installs a guest on
the new machine, and that job is the end-to-end proof.

An arm64 host with a QEMU older than 7.0 can fail on the plain machine under
HVF. That QEMU does not read the address width of the host. The `qemu_version`
directive lets a project pin a known version.

## Rollback

A revert of the implementation commit restores the old machine and the constant.
A `cpus` line in a `.fuguvmrc` then has no effect, because the loader ignores an
unknown directive.
