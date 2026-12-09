# Week 1: Build the Lab

Goal: three VMs running, Windows logs flowing into Wazuh, snapshots taken, everything committed.

Budget about 4 to 5 hours total. Most of that is waiting on downloads, so you can split it across a few sessions. Every step says where to run it:

- **Host** = PowerShell on your Windows desktop
- **wazuh** = shell inside the Wazuh VM
- **win** = admin PowerShell inside the Windows VM
- **kali** = terminal inside the Kali VM

Final lab layout:

| VM | Role | IP | Resources |
|---|---|---|---|
| wazuh | SIEM | 192.168.56.10 | 4 vCPU, 8 GB |
| win | Victim | 192.168.56.20 | 2 vCPU, 6 GB |
| kali | Attacker | 192.168.56.30 | 2 vCPU, 4 GB |

---

## Step 1: Prep the host (30 min)

**1a. Confirm virtualization is on.** Open Task Manager, go to Performance, click CPU. Bottom right should say "Virtualization: Enabled". If it says Disabled, turn on Intel VT-x (sometimes called "Intel Virtualization Technology") in your BIOS.

**1b. Understand the Hyper-V problem.** If Windows features like Hyper-V, WSL2, or Docker Desktop are active, Windows runs its own hypervisor and VirtualBox has to run on top of it. It works, but VMs run noticeably slower. Two options:

- If you don't use WSL2 or Docker, turn the Windows hypervisor off (admin PowerShell, then reboot):
  ```powershell
  bcdedit /set hypervisorlaunchtype off
  ```
  To undo it later: `bcdedit /set hypervisorlaunchtype auto`
- If you do use WSL2 or Docker, skip this and accept slower VMs.

Heads up: "Memory integrity" (Windows Security > Device security > Core isolation) also keeps the hypervisor running. That's a real security feature, so I'd leave it on unless the VMs are unusably slow.

**1c. Install the software.**

1. VirtualBox 7.x from virtualbox.org, "Windows hosts" download.
2. Vagrant, AMD64 build, from developer.hashicorp.com/vagrant/install.
3. Reboot.

**1d. Verify (host):**
```powershell
vagrant --version
```
If you later run `vagrant up` and Vagrant complains your VirtualBox version isn't supported, install the version it names.

---

## Step 2: Set up the repo folder (10 min)

**Host:**
```powershell
cd ~\Documents
git clone https://github.com/<your-username>/<your-repo>.git detection-lab
cd detection-lab
```

Unzip the starter files into this folder so you end up with:
```
detection-lab/
  .gitignore
  README.md
  lab/Vagrantfile
  lab/provision/windows-logging.ps1
  docs/week1-setup.md
```

The `.gitignore` matters. It keeps VM disks and the Wazuh password file out of the repo. Never commit credentials.

---

## Step 3: Bring up the Wazuh server (45 min, mostly downloading)

**Host:**
```powershell
cd lab
vagrant up wazuh
```

The first run downloads the Ubuntu box, so give it a few minutes. When it finishes:
```powershell
vagrant ssh wazuh
```

**wazuh:** run the installer. This is the current command from Wazuh's quickstart for the 4.14 line:
```bash
curl -sO https://packages.wazuh.com/4.14/wazuh-install.sh && sudo bash ./wazuh-install.sh -a
```

It takes 10 to 15 minutes. At the end it prints an admin username and password **once**. Copy it into your password manager right now. If you lose it, you can pull it back out:
```bash
sudo tar -O -xvf wazuh-install-files.tar wazuh-install-files/wazuh-passwords.txt
```

Wazuh recommends disabling its package repo after install so an accidental `apt upgrade` doesn't break the stack:
```bash
sudo sed -i "s/^deb /#deb /" /etc/apt/sources.list.d/wazuh.list
sudo apt update
```

**Test it:** on your host, open a browser to `https://192.168.56.10`. You'll get a certificate warning (self-signed cert, expected). Accept it and log in as `admin`.

---

## Step 4: Bring up the Windows victim (60 min)

**Host:**
```powershell
vagrant up win
```

This one is a big download (the box is around 15 GB of disk) and first boot is slow. A VirtualBox window will open. If Vagrant says it's waiting for WinRM, just be patient. When it's done, log in to the VM window with user `vagrant`, password `vagrant`. These boxes are built from Microsoft evaluation media as far as I know, so expect a time limit. Rebuilding is one command, so that's fine.

Open **PowerShell as Administrator** inside the VM for everything below.

### 4a. Let the VM answer pings
Windows blocks ICMP by default, which makes network testing confusing later.
```powershell
netsh advfirewall firewall add rule name="Lab ICMPv4 in" protocol=icmpv4:8,any dir=in action=allow
```

### 4b. Turn on the logging that detections depend on
Without these, half your Week 2 and 3 detections have nothing to see.
```powershell
# Log process creation (Event 4688) and include the full command line
auditpol /set /subcategory:"Process Creation" /success:enable
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit" /v ProcessCreationIncludeCmdLine_Enabled /t REG_DWORD /d 1 /f

# Log successful and failed logons (Events 4624 and 4625), needed for brute force detection
auditpol /set /subcategory:"Logon" /success:enable /failure:enable

# PowerShell script block logging (Event 4104)
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging" /v EnableScriptBlockLogging /t REG_DWORD /d 1 /f
```

Verify:
```powershell
auditpol /get /subcategory:"Process Creation"
```
It should say "Success".

### 4c. Install Sysmon
Sysmon logs things Windows doesn't by default: process creation with hashes, network connections, registry changes. We use SwiftOnSecurity's config because it's clean and well commented.
```powershell
cd $env:TEMP
Invoke-WebRequest https://download.sysinternals.com/files/Sysmon.zip -OutFile Sysmon.zip
Expand-Archive Sysmon.zip -DestinationPath Sysmon
Invoke-WebRequest https://raw.githubusercontent.com/SwiftOnSecurity/sysmon-config/master/sysmonconfig-export.xml -OutFile Sysmon\sysmonconfig.xml
.\Sysmon\Sysmon64.exe -accepteula -i .\Sysmon\sysmonconfig.xml
Get-Service Sysmon64
```
The service should show Running. If a URL 404s, grab the file from the project's GitHub page instead.

### 4d. Install the Wazuh agent
1. On your host, in the Wazuh dashboard, go to **Agents management > Summary > Deploy new agent**.
2. Pick Windows, enter `192.168.56.10` as the server address, name the agent `win-victim`.
3. The dashboard generates the exact install commands for the current version. Copy them into the Windows VM and run them. The shape is:
   ```powershell
   msiexec.exe /i wazuh-agent-<version>.msi /q WAZUH_MANAGER="192.168.56.10" WAZUH_AGENT_NAME="win-victim"
   ```
   The agent version must not be newer than the server version, so always use the dashboard's command rather than grabbing the newest installer yourself.
4. Start it:
   ```powershell
   NET START Wazuh
   ```

### 4e. Tell the agent to collect Sysmon and PowerShell logs
The agent collects the Security, System, and Application logs by default, but not these two.
```powershell
notepad "C:\Program Files (x86)\ossec-agent\ossec.conf"
```
Find the closing `</ossec_config>` tag near the bottom and paste this just above it:
```xml
  <localfile>
    <location>Microsoft-Windows-Sysmon/Operational</location>
    <log_format>eventchannel</log_format>
  </localfile>

  <localfile>
    <location>Microsoft-Windows-PowerShell/Operational</location>
    <log_format>eventchannel</log_format>
  </localfile>
```
Save, then restart the agent:
```powershell
Restart-Service -Name Wazuh
```
If that errors, run `Get-Service *wazuh*` to see the real service name.

---

## Step 5: Bring up Kali (30 min)

**Host:**
```powershell
vagrant up kali
```
Log in to the VM window with `vagrant` / `vagrant`.

**kali:** confirm it can see the rest of the lab:
```bash
ping -c 2 192.168.56.10
ping -c 2 192.168.56.20
nmap -sn 192.168.56.0/24
```
The Nmap scan should list .10, .20, and .30 as up.

---

## Step 6: Prove the pipeline works end to end (15 min)

This is the most important step. A lab where logs don't actually arrive is useless.

1. **win:** open a Command Prompt and run `whoami` and `ipconfig`.
2. **Host:** in the Wazuh dashboard, open **Agents management > Summary** and confirm `win-victim` is Active.
3. Open the events view (named **Threat Hunting > Events** or **Discover** depending on version) and search:
   ```
   data.win.system.providerName: "Microsoft-Windows-Sysmon"
   ```
4. You should see Sysmon events. Find the process creation (Event ID 1) for `whoami.exe` and open it. Look at the fields. You'll use these constantly.

If you see your `whoami` in Wazuh, the lab works.

---

## Step 7: Snapshot everything (5 min)

**Host, from the `lab` folder:**
```powershell
vagrant snapshot save wazuh base-install
vagrant snapshot save win base-install
vagrant snapshot save kali base-install
```

Restore any VM to this state with `vagrant snapshot restore <name> base-install`. Attacks will break the Windows VM eventually. With snapshots and the Vagrantfile, that costs you a few minutes.

---

## Step 8: Commit it (10 min)

Download the Sysmon config into the repo so the lab is reproducible. **Host:**
```powershell
cd ..
mkdir lab\configs -Force
Invoke-WebRequest https://raw.githubusercontent.com/SwiftOnSecurity/sysmon-config/master/sysmonconfig-export.xml -OutFile lab\configs\sysmonconfig.xml
```

The logging commands from step 4b are already saved in `lab/provision/windows-logging.ps1` so anyone can rerun them. Then:
```powershell
git add .
git commit -m "Add lab Vagrantfile, Sysmon config, and week 1 setup guide"
git push
```

Before pushing, run `git status` and confirm no `.vagrant` folder or password file is staged.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| VMs are very slow, or VirtualBox mentions NEM or Hyper-V | Windows hypervisor is running underneath. See step 1b. |
| Vagrant says VirtualBox version is unsupported | Install the VirtualBox version Vagrant names. |
| `vagrant up win` hangs on "Waiting for WinRM" | First boot is slow. Watch the VM window. If it's past the boot timeout, run `vagrant up win` again. |
| A box name returns a 404 | Search app.vagrantup.com for a current equivalent and edit the Vagrantfile. |
| Dashboard won't load | Wait 2 minutes after install, use `https://`, and check `sudo systemctl status wazuh-dashboard` on wazuh. |
| Agent shows Disconnected | From win, ping 192.168.56.10. Then read `C:\Program Files (x86)\ossec-agent\ossec.log` for the error. |
| No Sysmon events in Wazuh | Check the `ossec.conf` edit from step 4e, then restart the agent. |
| Host crashes or freezes with all 3 VMs up | Run fewer VMs at once. Everything is rebuildable from the Vagrantfile and snapshots. |

---

## Done when

- [ ] All three VMs boot and can ping each other
- [ ] `win-victim` shows Active in Wazuh
- [ ] Sysmon events from `win-victim` show up in the dashboard
- [ ] Snapshots exist for all three VMs
- [ ] Vagrantfile, Sysmon config, and this guide are pushed to GitHub
