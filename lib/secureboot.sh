# shellcheck shell=bash
# Secure Boot settings shared by install.sh and `sushi secureboot`. Source this; don't run it.

# With Secure Boot on, GRUB refuses to load modules from disk, so everything the menu and
# its config use is built into the signed image instead.
GRUB_SB_MODULES="all_video archelp bli boot btrfs cat chain configfile cpuid echo efifwsetup efinet ext2 fat font gettext gfxmenu gfxterm gfxterm_background gzio halt help iso9660 jpeg keystatus loadenv loopback linux ls lsefi lsefimmap lsefisystab lssal memdisk minicmd normal ntfs part_apple part_gpt part_msdos password_pbkdf2 png probe reboot regexp search search_fs_file search_fs_uuid search_label serial sleep smbios squash4 test tga tpm true video xfs"
