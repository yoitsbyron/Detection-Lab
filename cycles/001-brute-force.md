# Cycle 001: RDP Brute Force (T1110.001)

**Technique:** T1110.001 - Brute Force: Password Guessing

**Attack:**
From Kali (192.168.56.30), targeting the Windows victim's RDP service (192.168.56.20:3389):

cat > /tmp/passwords.txt << 'EOF'
password123
letmein123
qwerty123
admin123
vagrant
EOF

hydra -l vagrant -P /tmp/passwords.txt -t 4 rdp://192.168.56.20

Four wrong passwords, then the real one (vagrant) last, so the run produces several failures before the eventual success.

**What the logs showed:**
Each failed RDP login generated a Windows Security Event ID 4625 ("Logon Failure - Unknown user or bad password"), collected by Sysmon and shipped by the Wazuh agent, and matched by Wazuh's built-in rule 60122. Across two test runs, 3 and then 4 of these fired within under a second of each other, all showing the attacker's IP (192.168.56.30) in the field data.win.eventdata.ipAddress.

One Hydra attempt in the first run failed at the network/connection level (a freerdp connection error) instead of reaching the Windows logon check, so it never produced a 4625 event at all. A reminder that an attack tool's attempt count and the defender's event count don't always line up 1:1.

**Detection:**
Built a custom Wazuh rule (100100) on top of the built-in 60122:

(rule XML - see detections/wazuh-rules/100100-rdp-bruteforce.xml)

- if_matched_sid only counts events that already matched the base failed-logon rule
- same_field groups those events by the attacker's IP, so the rule fires on a pattern from one source, not scattered failures from different machines
- frequency="3" timeframe="120" fires once 3 matching events land within 2 minutes

My first version used the built-in same_source_ip tag, and it never fired. Windows event-channel logs don't get mapped into Wazuh's generic internal srcip field the way syslog sources do, so the correlation had nothing to group on. Switching to same_field, referencing the exact field confirmed present in the raw event, fixed it immediately.

**False positives:**
A real user mistyping their password 2-3 times in a row would also trigger this at the current threshold. In a real environment I would raise the frequency and/or require other signals (new source IP for that account, odd time of day) before alerting at this severity.

**What I missed:**
- A Wazuh rules file can only have one top-level <group> block. My first attempt split the default example and my new rule into two separate <group> tags, and the manager refused to start rather than silently running broken logic.
- same_source_ip is not a universal correlation tag. It depends on the decoder mapping into a specific internal field, which Windows event-channel logs don't use.
