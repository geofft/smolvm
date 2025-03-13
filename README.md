A smol VMM in Swift using Virtualization.framework
===

macOS's [Virtualization.framework](https://developer.apple.com/documentation/virtualization) is a high-level framework for building virtual machines, with device emulation, graphics, etc. built in (as opposed to the lower-level [Hypervisor.framework](https://developer.apple.com/documentation/hypervisor), which is analogous to `/dev/kvm` on Linux).

This repo is a small (< 300 lines of code) client application that can productively run Linux virtual machines. Part of the intent is that it's small enough that you don't have to trust me; you can just read all of the code. To this end, it builds with a short Makefile instead of an Xcode project. To compile, run `make`. There are two optional features so that you can read _even fewer_ lines of code: disk boot (which requires EFI) and a GUI. If you want to compile these out, use `make features=` instead of `make`.

The CLI is intended to feel vaguely familiar to a qemu user, though also some configuration might be easiest by editing the source. It is well-suited for stateless VMs that store any files on the host in a shared directory, but it can also be used with a disk image.

Booting a kernel
---

```
./smolvm -kernel vmlinuz -initramfs initrd.gz -append 'console=hvc0'
```

You will need an _uncompressed_ kernel; Virtualization.framework does not know how to deal with compressed kernels. If your file is `vmlinuz`, `gunzip < vmlinuz > vmlinux` should do the trick. (The initramfs can be compressed, though, because Linux loads it.)

The kernel also cannot be an EFI stub or [UKI](https://uapi-group.org/specifications/specs/unified_kernel_image/). In the Linux kernel repo is a mildly hacky shell script [scripts/extract-vmlinux](https://github.com/torvalds/linux/blob/v6.11/scripts/extract-vmlinux) that can deal with both finding a kernel inside an EFI binary and uncompressing it.

Virtualization.framework supports only virtio devices, so you need `virtio-pci` to be available either as a module or compiled in, or you won't be able to interact with the VM at all. (Note this also means it usually takes several seconds to see anything from the VM, either on the display or on the serial port.)

Booting a disk image
---

```
./smolvm -hda disk.img
```

Disks must be in raw format. If you need to create a disk, try `truncate -s 20G disk.img`, which will create a lazy-allocated file with a size of 20G but no initial disk usage, which you can confirm with `du -h disk.img`. If you have an image in another format, you will need an outside tool like `qemu-img` to convert it.

Booting a live CD
---

```
./smolvm -cd livecd.iso
```

Networking
---

Virtualization.framework will set up a transient, unprivileged bridge which allows making connections in either direction. Traffic from inside the VM should just work with DHCP. You can also connect from your Mac to the VM. On my machine, VMs get addresses in 192.168.64/24.

File sharing
---

When booting the VM, pass an argument like `-share src ~/src`. The first parameter is the virtio "tag" (which can be anything); the second is the path to share.

From inside the VM, mount the shared directory by giving the tag, e.g.,
```
mount -t virtiofs src /mnt
```

Note that for any serious coding work you probably want to make a case-sensitive filesystem (which is easy with APFS).

UI
---

Serial (hvc0) output goes to standard output. If you've disabled the `console` feature, there is no input. Otherwise, input works vaguely like [qemu's multiplexec console](https://www.qemu.org/docs/master/system/mux-chardev.html): Ctrl-A is the escape character (hard-coded) and implements the following sequences:

* Ctrl-A H does a graceful shutdown.
* Ctrl-A X does an immediate power off.
* Ctrl-A Ctrl-A sends a single Ctrl-A to the VM.
* Any other sequence gets passed to the VM unmodified.

Unless you've disabled the `ui` feature or are running with `-nographic`, you'll also get a window to interact with your VM. It defaults to 800x600 but it is resizable and will pass resize events onto the guest. (Note that the Linux console doesn't support being resized, but if you resize the window before the kernel boots, it will initialize with the right size. Wayland seems to do great with being resized while running.) Pressing the power button does a graceful shutdown; use Ctrl-A X (or regular Ctrl-C if you've disabled the `console` feature) to force kill the VM.

Linux uses the _last_ `console=` argument as the interactive one, so you can do something like `-append 'console=hvc0 console=tty0'` (or the equivalent in GRUB) to see boot messages on stdout but primarily use the graphical console.

Booting NixOS from a local directory
---

If you have a case-sensitive directory (you can make a new case-sensitive filesystem from Disk utility), you can install NixOS into this directory and use it as the VM's root filesystem.

These instructions follow the manual installation instructions from [the NixOS manual](https://nixos.org/manual/nixos/stable/). As described, download a copy of the live CD. These instructions were last tested with NixOS 24.05. Then boot from it with e.g.

```sh
./smolvm -cd nixos-minimal-24.05.iso -share /Volumes/src src
```

Skip the partitioning steps and mount the share at `/mnt` as described above. Use `nixos-generate-config --root /mnt` to have the installer generate a basic configuration, then replace `/mnt/etc/nixos/configuration.nix` with the `configuration.nix` file in this repo. Then run `nixos-install`. When it's done, power off the current system.

You can then boot Nix by running `./boot-nix /Volumes/src`. This will look inside the `nix` directory for the system profile and find the kernel and initramfs. You can pass additional arguments like `-nographic` to `./boot-nix`.

See also
---

Apple has perfectly good sample applications using Virtualization.framework:

* [Running Linux in a Virtual Machine](https://developer.apple.com/documentation/virtualization/running_linux_in_a_virtual_machine)
* [Running GUI Linux in a Virtual Machine](https://developer.apple.com/documentation/virtualization/running_gui_linux_in_a_virtual_machine_on_a_mac)

One of those might be more to your taste. Of course there are many other good options, including [UTM](https://mac.getutm.app/), which supports both Virtualization.framework and qemu with Hypervisor.framework.
