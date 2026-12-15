#
# Vayu kernel config deltas.
# Merged onto arm64 defconfig + pmOS arch/arm64/configs/sm8150.config
# via merge_config.sh, then resolved with `make olddefconfig`.
#
# Values: "y" = built-in, "m" = module, "n" = explicitly disabled.
{
  # Qualcomm SM8150 core
  REGULATOR_QCOM_RPMH = "y";
  QCOM_RPMHPD = "y";
  QCOM_RPMH = "y";
  QCOM_COMMAND_DB = "y";
  PINCTRL_SM8150 = "y";
  SM_GCC_8150 = "y";
  EFI = "y";

  # ath10k WCN3990 wifi
  ATH10K = "m";
  ATH10K_SNOC = "m";
  ATH10K_DEBUG = "y";
  ATH10K_DEBUGFS = "y";

  IOSCHED_BFQ = "y";

  # DRM — strip x86/desktop GPU drivers
  DRM_NOUVEAU = "n";
  DRM_AMDGPU = "n";
  DRM_RADEON = "n";

  # Touchscreen — only vayu's Novatek NT36672 SPI
  TOUCHSCREEN_NT36523_SPI = "n";
  TOUCHSCREEN_STM_FTS_DOWNSTREAM = "n";
  TOUCHSCREEN_NT36672_SPI = "y";
  TOUCHSCREEN_NVT_DEBUG_FS = "y";

  # PM8150B LRA motor, exposed to feedbackd through FF_RUMBLE.
  INPUT_PM8150B_HAPTICS = "m";

  # Panel — build both variants; the selected device tree picks the panel.
  DRM_PANEL_LG_NT37280_LH568WF3_ED01 = "n";
  DRM_PANEL_HUAXING_NT36672 = "y";
  DRM_PANEL_TIANMA_NT36672 = "y";

  SPI_MT65XX = "n";

  # Audio
  SND_SOC_TAS2562 = "m";
  SND_SOC_SM8150 = "m";
  SND_SOC_HDMI_CODEC = "y";
  SOUND = "y";
  # Voice-call audio: q6voice stack (q6mvm/q6cvp +
  # VoiceMMode1 DAI). Modem<->ADSP voice path; q6voiced opens the PCM.
  SND_SOC_QDSP6_Q6VOICE = "m";

  # Charging / battery
  BATTERY_QCOM_FG = "y";
  CHARGER_QCOM_SMB2 = "y";
  CHARGER_IDTP9418 = "n";

  REGULATOR_QCOM_LABIBB = "y";
  REGULATOR_QCOM_REFGEN = "y";

  # Display — fbdev path: EFI GOP → sysfb → FB_SIMPLE → fbcon → tty0
  # FB_EFI / SYSFB_SIMPLEFB conflict with FB_SIMPLE on arm64 vayu.
  FB_EFI = "n";
  SYSFB_SIMPLEFB = "n";
  FB_SIMPLE = "y";
  DRM_SIMPLEDRM = "n";
  DRM = "y";
  DRM_DISPLAY_HELPER = "y";
  DRM_DISPLAY_DSC_HELPER = "y";
  FRAMEBUFFER_CONSOLE = "y";

  # pstore — persist dmesg across warm reboots (ramoops)
  PSTORE = "y";
  PSTORE_RAM = "y";
  PSTORE_PMSG = "y";
  PSTORE_CONSOLE = "y";

  # USB gadget — composite gadget (configfs) with ACM serial + NCM ethernet.
  # Legacy USB_G_SERIAL is disabled: it's a built-in gadget driver that
  # auto-binds the single DWC3 UDC at boot, which would block the userspace
  # configfs gadget. ttyGS0 shell comes back via the composite ACM function
  # (just not as an early-boot kernel console= anymore). NCM = USB tethering.
  USB_G_SERIAL = "n";
  USB_U_SERIAL = "y";
  USB_F_ACM = "y";
  USB_CONFIGFS = "y";
  USB_CONFIGFS_ACM = "y"; # ttyGS0 shell inside the composite gadget
  USB_CONFIGFS_NCM = "y"; # ethernet tethering (NCM — native on Linux hosts)
  USB_CONFIGFS_ECM = "y"; # CDC-ECM fallback for older hosts
  USB_DWC3_QCOM = "y";
  USB_ROLE_SWITCH = "y";
  EXTCON = "y";

  # Debug / introspection
  MAGIC_SYSRQ = "y";
  IKCONFIG = "y";
  IKCONFIG_PROC = "y";

  # Qualcomm watchdog — disabled (reboots at ~50s if userspace opens
  # /dev/watchdog without write-ping).
  QCOM_WDT = "n";

  # Qualcomm platform glue
  QCOM_AOSS_QMP = "y";
  QCOM_BAM_DMA = "y";
  QCOM_CLK_RPMH = "y";
  QCOM_CLK_SMD_RPM = "y";
  QCOM_CPR = "y";
  QCOM_CPUCP_MBOX = "m";
  QCOM_GDSC = "y";
  QCOM_GENI_SE = "y";
  QCOM_GSBI = "y";
  QCOM_ICC_BWMON = "m";
  QCOM_INLINE_CRYPTO_ENGINE = "y";
  QCOM_IPA = "m";
  QCOM_IPCC = "y";
  QCOM_KRYO_L2_ACCESSORS = "y";
  QCOM_L2_PMU = "y";
  QCOM_L3_PMU = "y";
  QCOM_MDT_LOADER = "y";
  QCOM_NET_PHYLIB = "y";
  QCOM_PBS = "m";
  QCOM_PD_MAPPER = "m";
  QCOM_PDR_HELPERS = "y";
  QCOM_PIL_INFO = "m";
  QCOM_PMIC_GLINK = "m";
  QCOM_Q6V5_COMMON = "m";
  QCOM_Q6V5_MSS = "m";
  QCOM_Q6V5_PAS = "m";
  QCOM_QMI_HELPERS = "y";
  QCOM_QSEECOM = "y";
  QCOM_RPROC_COMMON = "m";
  QCOM_SMD_RPM = "y";
  QCOM_SMP2P = "y";
  QCOM_SMSM = "y";
  QCOM_SPM = "m";
  QCOM_STATS = "m";
  QCOM_TSENS = "y";
  QCOM_UBWC_CONFIG = "y";
  QCOM_WCNSS_CTRL = "y";
  QCOM_WCNSS_PIL = "m";
  POWER_SEQUENCING_QCOM_WCN = "m";
  QCOM_PDR_MSG = "m";
  REGULATOR_QCOM_SMD_RPM = "y";

  # Remoteproc — DSP firmware (ADSP, CDSP, modem)
  REMOTEPROC = "y";
  RPMSG_NS = "y";
  RPMSG_QCOM_GLINK = "y";
  RPMSG_QCOM_GLINK_RPM = "y";
  RPMSG_QCOM_GLINK_SMEM = "m";
  RPMSG_QCOM_SMD = "y";

  SOUNDWIRE = "m";
  SOUNDWIRE_QCOM = "m";

  SPMI_MSM_PMIC_ARB = "y";

  WATCHDOG = "y";
  WATCHDOG_CORE = "y";

  # Netfilter — NixOS firewall assertion needs rpfilter match.
  # No NETFILTER_XT_MATCH_RPFILTER symbol exists; rpfilter is per-family
  # IP{,6}_NF_MATCH_RPFILTER (deps: NETFILTER_ADVANCED + NFT_COMPAT, both set).
  NETFILTER_XT_MATCH_PKTTYPE = "m";
  IP_NF_MATCH_RPFILTER = "m";
  IP6_NF_MATCH_RPFILTER = "m";
  NETFILTER_XT_TARGET_CONNMARK = "m";
  NETFILTER_XT_MATCH_CONNMARK = "m";
  NETFILTER_XT_TARGET_MARK = "m";
  NETFILTER_XT_MATCH_MARK = "m";
  NETFILTER_XT_MATCH_STATE = "m";

  # DRM MSM (Adreno + DPU) — sm8150 dispcc/gpucc/videocc
  DRM_MSM = "y";
  SM_DISPCC_8250 = "y";
  SM_GPUCC_8150 = "y";
  SM_VIDEOCC_8250 = "y";
  DRM_EXEC = "y";
  DRM_GPUVM = "y";
  DRM_SCHED = "y";

  # UFS — Samsung KLUDG4UHDC-B0E1 root storage
  PHY_QCOM_QMP = "y";
  PHY_QCOM_QMP_UFS = "y";
  RPMB = "y";
  SCSI = "y";
  BLK_DEV_SD = "y";
  SCSI_UFSHCD = "y";
  SCSI_UFSHCD_PLATFORM = "y";
  SCSI_UFS_QCOM = "y";
  SCSI_UFS_BSG = "y";
  SCSI_UFS_CRYPTO = "y";

  # Generic
  ANDROID_BINDERFS = "y";
  ARCH_QCOM = "y";
  MODULES = "y";
  WIRELESS = "y";
  NET = "y";
  ZRAM = "y";

  # Strip
  NVME_TARGET = "n";
  CROS_EC = "n";
  F2FS_FS = "n";
  ISO9660_FS = "n";
  UDF_FS = "n";

  # NLS — ESP (vfat) needs cp437
  NLS_CODEPAGE_437 = "y";
  NLS_ISO8859_1 = "y";
  NLS = "y";
  NLS_UTF8 = "y";

  GPIOLIB = "y";

  # autofs — systemd-initrd hardcodes `modprobe autofs`
  AUTOFS_FS = "y";

  # Rootfs (ext4 + btrfs)
  EXT2_FS = "y";
  EXT4_FS = "y";
  BTRFS_FS = "y";
  BTRFS_FS_POSIX_ACL = "y";
  BTRFS_FS_ZSTD = "y";
  CRYPTO_BLAKE2B = "y";
  CRYPTO_CRC32C = "y";
  CRYPTO_XXHASH = "y";
  CRYPTO_ZSTD = "y";
  CRYPTO_LZO = "y";
  CRYPTO_LZ4 = "y";
  CRYPTO_LZ4HC = "y";

  # Camera: CAMSS, CCI, and all three Vayu sensors.
  VIDEO_QCOM_CAMSS = "m";
  SM_CAMCC_8150 = "m";
  I2C_QCOM_CCI = "m";
  VIDEO_OV8856 = "m";
  VIDEO_IMX582 = "m";
  VIDEO_DW9768 = "m";
  VIDEO_S5K3T2 = "m";
}
