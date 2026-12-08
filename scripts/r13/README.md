# R13 Dynamic GPU Pool — Android host update

R13 is a CrosVM executable replacement for the exact R3 runtime, not a new Android APK or Windows driver. Requires the existing R3 wrapper (`crosvm-v3-real`) and R12 Windows driver. In the REDMAGIC 10S Pro / Adreno 830 reference environment, the owner reported a successful 8 GiB start after restarting the daemon, following a prior black screen with 8 GiB and SimpleFB disabled. Full hardware pixel and boot-pool negotiation log checks remain pending.

Before use, fully shut down all guests and the root daemon, and back up VM disks/configuration. Extract the ZIP in Termux's private home. Run `sha256sum -c SHA256SUMS.txt`, then `su -c "/system/bin/sh '$HOME/DroidVM-R13/install-r13.sh' install cn.classfun.droidvm"` (if extracted into ~/DroidVM-R13). Choose cn.classfun.droidvu only if that is your actual installed compatible runtime. The installer refuses an unexpected binary; never bypass the check. To revert, stop all VMs and daemon, and use the same command with rollback instead of install. Reopen the app/restart its daemon before testing.

Exact source: https://github.com/K9T7/crosvm/tree/238e5857629254216295d1bde8d7c6cfaf324eb7
Verified build: https://github.com/K9T7/droidvm-meta-repo/actions/runs/48117058474
R12 guest: https://github.com/K9T7/DroidVM/releases/tag/v0.1
Unofficial experimental downstream work; credit the ChromiumOS and Droid-VM contributors. Other runtimes/devices are untested. No Windows image included.
