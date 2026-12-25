# Manual FlipBuddy upgrade

This folder updates the program on your FlipBuddy cube.

Use it when the cube does not update by itself.

Unzip the download. Leave every file in this folder. Do not rename the files.

## What you need

You need all of these items before you start.

- Your FlipBuddy cube.
- A USB cable that carries data. A charge-only cable will not work.
- A computer with Windows, Mac, or Linux.
- Python 3. Download it from https://www.python.org/downloads/
- On Windows, Git for Windows. Download it from https://git-scm.com/download/win
- Three small tools you install: `esptool`, `pyserial`, and `cryptography`. The steps below show the command.
- The FlipBuddy app, only if this cube has not been paired yet.

The cube keeps the same join name and join password.
The script saves the home Wi-Fi and the cube account, then puts them back.
You do not pair again when the script says the account was saved.
If this cube has no saved account, you pair it in the FlipBuddy app after the update.

## Install the tools

Install the tools once. Then close the window and open a new one.

### Windows

1. Install Git for Windows.
2. Install Python 3. On the first screen, enable "Add python.exe to PATH".
3. Open Git Bash. Do not use PowerShell for this update.
4. Run: `python -m pip install --user esptool pyserial cryptography mpremote`
5. Close Git Bash. Open Git Bash again.

### Mac

1. Open Terminal.
2. Run `python3 --version`. If the Mac says the command is missing, install Python 3 from https://www.python.org/downloads/
3. Run: `python3 -m pip install --user esptool pyserial cryptography mpremote`
4. Close Terminal. Open Terminal again.

### Linux

1. Open a terminal.
2. Install Python 3 if `python3 --version` says the command is missing.
3. Run: `python3 -m pip install --user esptool pyserial cryptography mpremote`
4. Allow your user to use the USB port. Run: `sudo usermod -aG dialout "$USER"`
5. Log out. Log in.

## Update the cube

1. Close any other program that talks to the cube.
2. Connect the cube with the data USB cable.
3. Open a command window in this folder.
4. On Windows, open the unzipped folder in File Explorer. Right-click an empty area. Click "Open Git Bash here".
5. On Mac or Linux, open Terminal. Type `cd` and a space. Drag this folder into the window. Press Enter.
6. Run: `bash upgrade.sh`
7. Read the warning.
8. Type `UPGRADE` and press Enter.
9. Wait until the script says "The update is complete."
10. Do not unplug the cube before that line.
11. Unplug the cube. Plug it in again.
12. If the script said the account was saved, you do not pair again.
13. If the script said the cube has no saved account, open the FlipBuddy app and pair the cube.

The script uses the update in this folder. You do not choose a file.

## If the script stops

Read the last lines in the window. Then use the matching step.

- "Python 3 is not installed." Install Python 3. On Windows, enable "Add python.exe to PATH". Close the window. Open a new one. Run `bash upgrade.sh` again.
- "A required tool is missing." Run the `pip install` line for your computer again. Close the window. Open a new one.
- "The script does not see the cube." Use a data USB cable. Try another USB socket. Close any other program that talks to the cube.
- "More than one USB device is connected." Unplug the other devices. Or run the command the script prints. On Windows that command looks like `bash upgrade.sh --port COM5`.
- "This folder is incomplete" or "This folder is damaged." Download the folder again. Do not continue with the old folder.
- "The cube was erased. The program was not finished." Leave the cube plugged in. Run `bash upgrade.sh` again.

## Help

Run `bash upgrade.sh --help` to see the same warning and the optional `--port` command.

## For a coding agent

A person follows the steps above. Use this section only when you were asked to update the cube that is plugged in.

1. Work in this unzipped folder. Do not move or rename any file.
2. Install the tools from the section for this computer. The packages are `esptool`, `pyserial`, `cryptography`, and `mpremote`.
3. Run: `bash upgrade.sh --confirm UPGRADE`
4. Add `--port` only when more than one USB device is connected. On Linux the port is often `/dev/ttyACM0`. On Windows it looks like `COM5`.
5. Wait until the script prints `The update is complete.`
6. Do not unplug the cube before that line.
7. Do not print the join password, the Wi-Fi password, or the cube account.
8. Do not edit files in this folder. If the script says the folder is damaged or incomplete, stop and ask for a new zip.
9. The cube may sleep and the USB port may disappear for a short time. If the script stopped before the complete line, wait for the port and run the same command again.

## Notice

This package is a customer update for a cube you already have, and it is not the open-source kit.

FlipBuddy manual-upgrade package. Copyright 2025-2026 Ponderly Robotics. This repository is a customer update for a cube you already have. It is not a source release. You may download it and run upgrade.sh on your own cube. You may not extract, republish, or sell the firmware image or the bytecode as a separate work. The image embeds a MicroPython runtime and ESP-IDF pieces, which stay under their upstream licenses. MicroPython is primarily MIT. Do not describe the whole .bin as original FlipBuddy MIT-only code.
