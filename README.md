# Detection Lab

A home lab where I attack my own machines, look at what the logs show, and write detections for it. Every attack/detect cycle is documented, mapped to MITRE ATT&CK, and reproducible from this repo.

This is a long-running project. I'm not sure yet whether I'll end up in offense, defense, or automation, so the lab is built to let me work in all three and see what sticks.

## What's in the lab

| Machine | Role | Notes |
|---|---|---|
| Wazuh server | SIEM / log collection | Ubuntu Server, 4 vCPU, 8 GB RAM |
| Windows victim | Target | Sysmon + Wazuh agent, command line logging, PowerShell script block logging |
| Kali | Attacker | Nmap, Hydra, Metasploit, etc. |

All VMs sit on an isolated host-only network. Nothing in this lab touches the internet-facing side of my home network.

## Repo layout

```
detection-lab/
  README.md
  lab/
    Vagrantfile              # builds the VMs
    provision/               # install scripts for Sysmon, Wazuh agent, logging config
    configs/                 # Sysmon config, Wazuh agent config
  detections/
    wazuh-rules/             # custom rules, one file per technique
  cycles/
    001-template.md          # copy this for every new attack/detect cycle
  docs/
    architecture.md
    coverage.md              # ATT&CK techniques covered so far
```

## Cycle template

Every cycle gets a write-up in `cycles/` with these sections:

1. **Technique** (ATT&CK ID and name)
2. **Attack**: exact commands I ran
3. **What the logs showed**: event IDs, fields, screenshots
4. **Detection**: the rule I wrote and why it's built that way
5. **False positives**: what normal activity could trip it
6. **What I missed**: the part that didn't work the first time

## ATT&CK coverage

| ID | Technique | Status | Write-up |
|---|---|---|---|
| T1110.001 | Brute Force: Password Guessing | Planned | |
| T1059.001 | PowerShell | Planned | |
| T1053.005 | Scheduled Task | Planned | |
| T1547.001 | Registry Run Keys | Planned | |

## Rebuilding the lab

Setup instructions will go here once the Vagrantfile is working. The goal: clone the repo, run one command, get the same lab.

## Roadmap

- [ ] Week 1: Lab running, logs flowing into Wazuh
- [ ] Week 2: First cycle (brute force)
- [ ] Week 3: Second cycle (PowerShell)
- [ ] Week 4: Third cycle (persistence), coverage map
- [ ] Later: swap Wazuh for Security Onion and compare
- [ ] Later: automate cycles (script the attack, check the detection fires)

## Safety

This lab is isolated on purpose. Every attack in this repo is run only against machines I built and own, inside the lab network.
