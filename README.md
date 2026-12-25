# Manual FlipBuddy upgrade

This file tells you how to put a new program on a FlipBuddy cube with a USB cable.

Use these steps when the cube does not update by itself.

This update is for a cube you already have.
It is not the open-source kit.

The update file is `FlipBuddy-0.7.7-offer-2.zip`.
That zip contains `upgrade.sh`.
The program in the zip is the same 0.7.7-offer program.
You do not need a GitHub account.

## Get the zip

If `FlipBuddy-0.7.7-offer-2.zip` is already on this computer, go to "Open the zip".

1. Open this link in your browser: https://github.com/PonderlyRobotics/flipbuddy-usb-upgrade/releases/download/427-0.7.7-offer-2/FlipBuddy-0.7.7-offer-2.zip
2. Do not click the green Code button.
3. Do not click Download ZIP.
4. Do not download Source code (zip).
5. Do not download Source code (tar.gz).
6. Wait until the download finishes.
7. Find the file in your downloads folder.
8. Keep the file only when its name is `FlipBuddy-0.7.7-offer-2.zip`.
9. Delete the file if the name is `flipbuddy-usb-upgrade-main.zip`.
10. Delete the file if the name is `flipbuddy-usb-upgrade-427-0.7.7-offer.zip`.
11. Delete the file if the name is `flipbuddy-usb-upgrade-427-0.7.7-offer-2.zip`.
12. Delete the file if the name is `FlipBuddy-0.7.7-offer.zip`.
13. Delete the file if the name ends with `.tar.gz`.
14. If you deleted the file, open the link in step 1 again.
15. Stop if the name is still not `FlipBuddy-0.7.7-offer-2.zip`.
16. Do not unzip a file with a different name.

## Open the zip

1. Unzip `FlipBuddy-0.7.7-offer-2.zip`.
2. Leave every file in that folder.
3. Do not rename a file.
4. Do not move `upgrade.sh` out of that folder.

## Words

The join name is the name the cube already uses.
The join password is the password for that name.
Home Wi-Fi is the Wi-Fi saved on the cube.
The cube account is the FlipBuddy login saved on the cube.
Pair means you connect this cube in the FlipBuddy app.
The FlipBuddy app is the phone app for your FlipBuddy account.

## What the script keeps

The script keeps the join name and the join password.

When the script says "The update is complete.", it has put the home Wi-Fi and the cube account back.

If the script stops after it erases the cube, those items stay on this computer.
Leave the cube plugged in.
Run `bash upgrade.sh` again.

You do not pair again when the script says the account was saved.
If the script says this cube has no saved account, pair the cube after the update.

## What you need

You need all of these items before you install the tools.

- Your FlipBuddy cube.
- A USB cable that carries data. A charge-only cable will not work.
- A computer with Windows, Mac, or Linux.
- Python 3.
- On Windows, Git for Windows.
- The FlipBuddy app, only when this cube has no saved account.

## Install the tools

Install the tools once.
Then close that window.
Open a new window.
Use the list for your computer only.

### Windows

1. Install Git for Windows from https://git-scm.com/download/win
2. Install Python 3 from https://www.python.org/downloads/
3. On the first Python screen, enable "Add python.exe to PATH".
4. Open the unzipped folder in File Explorer.
5. Right-click an empty area.
6. Click "Open Git Bash here".
7. Do not use PowerShell for this update.
8. Run: `python -m pip install --user esptool pyserial cryptography mpremote`
9. Close Git Bash.
10. Open Git Bash in this folder again.

### Mac

1. Open Terminal.
2. Run: `python3 --version`
3. If Terminal says the command is missing, install Python 3 from https://www.python.org/downloads/
4. Run: `python3 -m pip install --user esptool pyserial cryptography mpremote`
5. Close Terminal.
6. Open Terminal again.

### Linux

1. Open a terminal.
2. Run: `python3 --version`
3. If the terminal says the command is missing, install Python 3.
4. Run: `python3 -m pip install --user esptool pyserial cryptography mpremote`
5. Run: `sudo usermod -aG dialout "$USER"`
6. Type the password for this computer. The script does not print this command.
7. Log out of the computer.
8. Log in.
9. Closing the terminal is not enough.

## Update the cube

1. Close every other program that uses the cube.
2. Connect the cube with the USB cable that carries data.

On Windows, Git Bash is already in the unzipped folder.
On Mac or Linux, open Terminal.
Type `cd` and a space.
Drag the unzipped folder into the window.
Press Enter.

3. Run: `bash upgrade.sh`
4. Read each line the script prints.
5. "The update file is complete." is not the end.
6. "Reading the cube. Nothing is erased yet." means the cube is not erased yet.
7. Type `UPGRADE`.
8. Press Enter.
9. Any other text stops the script.
10. The cube is not changed yet when you stop here.
11. Do not unplug the cube.
12. Do not press the reset button.
13. The script erases the cube before the new program is on the cube.
14. Wait until the script says "The update is complete."
15. Unplug the cube.
16. Plug the cube in again.
17. Pair the cube only if the script says to open the FlipBuddy app.

The script uses the update in this folder.
You do not choose a file.

## If the script stops

Read the last lines in the window.
Use the matching step.
Do not unplug the cube unless the script says the update is complete.

Before the script erases the cube:

- "Python 3 is not installed." Install Python 3. On Windows, enable "Add python.exe to PATH". Close the window. Open a new one. Run `bash upgrade.sh` again.
- "A required tool is missing." Run the `pip install` line for your computer again. Close the window. Open a new one.
- "The script does not see the cube." Use a USB cable that carries data. A charge-only cable will not work. Close any other program that talks to the cube. Try another USB socket.
- "More than one USB device is connected." Unplug the other devices. Or use the device name the script prints under "Devices the script can see:". The Windows example looks like `bash upgrade.sh --port COM5`. Do not guess that name.
- "The script could not read the cube identity." The cube was not changed.
- "The script could not save the cube join password." Leave the cube plugged in. Run `bash upgrade.sh` again.
- "The script could not save the home Wi-Fi and the cube account." Leave the cube plugged in. Run `bash upgrade.sh` again.
- "This folder is damaged or incomplete." Download `FlipBuddy-0.7.7-offer-2.zip` again. Do not continue with the old folder.
- "Stopped. The cube was not changed." You did not type `UPGRADE`. Run `bash upgrade.sh` again.

After the script starts to erase the cube:

- "The erase did not finish." The saved join password and account are still on this computer. Leave the cube plugged in. Run `bash upgrade.sh` again.
- "The cube was erased. The new program was not written." The saved join password and account are still on this computer. Leave the cube plugged in. Run `bash upgrade.sh` again.
- "The cube was erased. The program was not finished." The saved join password and account are still on this computer. Leave the cube plugged in. Run `bash upgrade.sh` again.

## Help

Run: `bash upgrade.sh --help`

Help shows the join name, the home Wi-Fi, and the account summary.
Help shows `--port` and `--confirm`.
Help does not show the unplug line.

## For a coding agent

A person follows the steps above.
Use this section only when you were asked to update the cube that is plugged in.

1. Work in the unzipped folder.
2. Do not move a file.
3. Do not rename a file.
4. Install the tools for this computer.
5. The packages are `esptool`, `pyserial`, `cryptography`, and `mpremote`.
6. Run: `bash upgrade.sh`
7. Type `UPGRADE` when the window can accept typing.
8. If the window cannot accept typing, run: `bash upgrade.sh --confirm UPGRADE`
9. Add `--port` only when the script says more than one USB device is connected.
10. Use the device name the script prints.
11. Do not type `COM5` or `/dev/ttyACM0` unless the script printed that name.
12. Wait until the script prints `The update is complete.`
13. Do not unplug the cube before that sentence.
14. Do not press the reset button.
15. Do not print the join password.
16. Do not print the Wi-Fi password.
17. Do not print the cube account.
18. Do not edit a file in this folder.
19. If the script says the folder is damaged or incomplete, stop.
20. Ask for a new zip.
21. If the script stops before the complete line, leave the cube plugged in.
22. Run the same command again.

## Notice

This package is a customer update for a cube you already have, and it is not the open-source kit.

FlipBuddy manual-upgrade package. Copyright 2025-2026 Ponderly Robotics. This repository is a customer update for a cube you already have. It is not a source release. You may download it and run upgrade.sh on your own cube. You may not extract, republish, or sell the firmware image or the bytecode as a separate work. The image embeds a MicroPython runtime and ESP-IDF pieces, which stay under their upstream licenses. MicroPython is primarily MIT. Do not describe the whole .bin as original FlipBuddy MIT-only code.
