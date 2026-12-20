# Windows 11 with WSL2

[Set up](#set-up) · [Memory](#memory) · [Problems](#problems)

Qwen3.8-27B runs on an RX 9070 XT under WSL2. WSL2 has no `amdgpu` driver or `/dev/kfd`,
so the [container](../container/README.md) doesn't work there. ROCm goes through `/dev/dxg` and AMD's
[librocdxg](https://github.com/ROCm/librocdxg) to the Windows driver instead.

Only Qwen3.8 has been run on WSL2 so far. Inkling 2 Mini should fit but is untested, and the WSL2 launcher doesn't offer Qwen4.

## Set up

You need a current AMD Adrenalin driver, Ubuntu 22.04 or 24.04 in WSL2, 32 GB of RAM and about 60 GB free on the
Windows drive that holds Ubuntu.

1. Create or edit `%UserProfile%\.wslconfig` on Windows. For example, on a PC with 32 GB of RAM:

   ```ini
   [wsl2]
   memory=20GB
   swap=16GB

   [experimental]
   autoMemoryReclaim=dropCache
   ```

2. Check that `/etc/wsl.conf` in Ubuntu turns systemd on. The scripts use it to limit memory.

   ```ini
   [boot]
   systemd=true
   ```

3. Give Windows a [large enough page file](#memory), then run `wsl --shutdown` in PowerShell and open Ubuntu again.

4. Install from your Linux home directory, not `/mnt/c`:

   ```bash
   cd ~ && git clone https://github.com/parth-thakre/exl3-rdna4-recipes && cd exl3-rdna4-recipes
   setup/setup_wsl2.sh
   serve/run_wsl2.sh
   ```

The setup script asks for your password to install packages. If it stops, run it again: finished steps are quick to repeat.

The API is at `http://127.0.0.1:8096/v1` inside WSL, and normally at the same address on Windows. The key is in
`tabbyAPI/api_tokens.yml`. Stop the server with `serve/stop_tabby.sh`.

## Memory

**Windows sets aside 1 GB of its own memory for every GB allocated on the GPU.** This committed
memory is limited to RAM plus page files, whether or not the page files are used, and Windows, WSL and the model share it.

When the limit is reached, allocations fail even though the GPU has free memory. PyTorch reports an out-of-memory error
with several GB "free", and `dmesg` shows `dxgkio_make_resident: Ioctl failed: -12` or
`dxgkio_create_allocation: Ioctl failed: -75`. Windows programs can crash too.

**Aim for at least 60 GB of RAM plus page files.** In Windows, open *Advanced system settings > Performance > Advanced >
Virtual memory* and set a custom size. It mostly backs reservations and is rarely written to, so it
can go on a second drive. Don't rely on "System managed", which may not grow in time.

Linux's file cache counts as well, because WSL's memory belongs to Windows. Unpacking ROCm or downloading weights can
fill it and bring Windows down, so `setup/setup_wsl2.sh` runs those steps under a cgroup limit.
`serve/run_wsl2.sh` limits the server to 6 GB of RAM and won't start unless Windows has about 22 GB of commit free.

Stop the server before you start a game or another GPU-heavy program.

## Problems

| Symptom | What to check |
|---|---|
| `/dev/dxg` is missing | Update the AMD driver, run `wsl --update` in PowerShell, then `wsl --shutdown`. |
| `rocminfo` finds no GPU in your own shell | `export HSA_ENABLE_DXG_DETECTION=1`. The repo's scripts set it through `setup/env.sh`. |
| PyTorch aborts while looking for GPUs | `export ROCPROFILER_REGISTER_ENABLED=0`, also set by `setup/env.sh`. |
| Out of memory with GPU memory free | Windows is out of commit. See [Memory](#memory). |
| WSL stops during the install | The same cause. Close other programs and run the setup script again; it repairs interrupted package installs. |
| `df` shows about 1 TB free | That's the virtual disk's maximum size. Check the Windows drive, as the setup script does. |
| Need disk space back | Clear the pip and apt caches, several GB after an install, with `rm -rf ~/.cache/pip` and `sudo apt clean`. The virtual disk file on Windows doesn't shrink by itself. |
