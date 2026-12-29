"""Catalog seed data: brands, processors, devices, firmware sources, drivers, tools, unlocking."""
from seed_common import uid

TS = "2026-12-28T00:00:00Z"

# ----------------------------------------------------------------------------- brands
_BRANDS = [
    ("Samsung", "South Korea", "https://www.samsung.com"),
    ("Google", "United States", "https://store.google.com"),
    ("Xiaomi", "China", "https://www.mi.com/global/"),
    ("OnePlus", "China", "https://www.oneplus.com"),
    ("Apple", "United States", "https://www.apple.com"),
    ("Motorola", "United States", "https://www.motorola.com"),
    ("Sony", "Japan", "https://www.sony.com"),
    ("Nothing", "United Kingdom", "https://nothing.tech"),
    ("OPPO", "China", "https://www.oppo.com"),
    ("vivo", "China", "https://www.vivo.com"),
    ("realme", "China", "https://www.realme.com"),
    ("Huawei", "China", "https://www.huawei.com"),
]
BRANDS = [
    {"id": uid("brand", name), "name": name, "country": country, "website": website, "updated_at": TS}
    for name, country, website in _BRANDS
]
BRAND_ID = {b["name"]: b["id"] for b in BRANDS}

# ----------------------------------------------------------------------------- processors
_APPLE_WARN = (
    "Apple does not expose ADB, Fastboot or chipset property interfaces. Phone Master Pro cannot identify, "
    "flash or unlock iPhones. Apple repairs require Apple-authorized tools and service channels."
)


def _proc(key, **kw):
    d = {"id": uid("processor", key), "updated_at": TS}
    d.update(kw)
    return d


PROCESSORS = [
    _proc(
        "sd8gen2",
        vendor_group="Qualcomm Snapdragon", vendor="Qualcomm", family="Snapdragon 8 Series",
        marketing_name="Snapdragon 8 Gen 2", model_number="SM8550-AB",
        architecture="ARMv9-A, 64-bit (1x Cortex-X3 + 4x Cortex-A715/A710 + 3x Cortex-A510)",
        process_nm="4 nm", gpu="Adreno 740", release_year=2022,
        summary="Qualcomm's 2022 flagship platform used in many Android flagships (global SM8550-AB variant).",
        identification_procedure=(
            "With USB debugging authorized, run: adb shell getprop ro.soc.manufacturer (Qualcomm), "
            "adb shell getprop ro.soc.model (SM8550-AB on Android 12+), adb shell getprop ro.board.platform (kalama). "
            "On older builds fall back to getprop ro.board.platform and the device model. Confirm the exact SKU from "
            "the device label or fastboot getvar product - never guess from benchmark scores."
        ),
        usb_modes=[
            "ADB - USB debugging (interface class 0xFF / subclass 0x42 / protocol 0x01)",
            "Fastboot - bootloader (interface class 0xFF / subclass 0x42 / protocol 0x03)",
            "Qualcomm EDL 9008 (vendor 0x05C6, product 0x9008) - OEM/service access only",
            "MTP / PTP - normal file transfer and photo modes",
        ],
        diagnostic_procedure=(
            "1) Confirm ADB authorization with adb devices. 2) Read ro.soc.model, ro.build.version.release and "
            "ro.build.fingerprint. 3) Check storage and battery state (adb shell df -h, dumpsys battery). "
            "4) Capture adb logcat -d before rebooting. 5) Reboot to bootloader only after backup and read "
            "fastboot getvar product / current-slot / unlocked."
        ),
        recovery_procedure=(
            "Prefer the OEM-signed recovery path: stock recovery cache wipe, then official factory images / OTA for the "
            "exact codename via Android Flash Tool or Platform Tools on a workstation. EDL (9008) recovery needs an "
            "OEM-signed Firehose programmer and is normally restricted to authorized service channels. A locked "
            "bootloader cannot be flashed manually."
        ),
        known_errors=[
            {"title": "Device shows as QUSB_BULK / QDLoader 9008 only", "description": "The phone is in EDL; normal ADB/Fastboot are unavailable. Do not treat EDL as a sign the firmware is repaired."},
            {"title": "Sahara protocol errors", "description": "Mismatched or unsigned Firehose programmer, unstable cable/port or a power problem. Verify the programmer matches the SoC and OEM."},
            {"title": "FAILED (remote: 'Device is locked. Cannot flash images')", "description": "The bootloader is locked. Use the OEM's official signed recovery or unlock route instead of manual fastboot flashing."},
        ],
        compatibility_warnings=(
            "EDL access does not bypass secure boot, FRP or carrier locks. Phone Master Pro does not perform EDL "
            "operations on-device and does not bundle proprietary service tools. Use only firmware signed for the exact model/codename."
        ),
        docs_url="https://www.qualcomm.com/products/mobile/snapdragon/smartphones/snapdragon-8-series-mobile-platforms/snapdragon-8-gen-2-mobile-platform",
    ),
    _proc(
        "sd778g",
        vendor_group="Qualcomm Snapdragon", vendor="Qualcomm", family="Snapdragon 7 Series",
        marketing_name="Snapdragon 778G 5G", model_number="SM7325",
        architecture="ARMv8.4-A, 64-bit (1x Cortex-A78 + 3x Cortex-A78 + 4x Cortex-A55)",
        process_nm="6 nm", gpu="Adreno 642L", release_year=2021,
        summary="Upper-mid-range 5G platform widely used in 2021-2022 mid-range phones such as the Galaxy A52s 5G.",
        identification_procedure=(
            "adb shell getprop ro.soc.manufacturer -> Qualcomm; adb shell getprop ro.soc.model -> SM7325 on Android 12+; "
            "ro.board.platform and ro.hardware values vary by OEM build. Cross-check with the model number and device label."
        ),
        usb_modes=[
            "ADB - USB debugging (0xFF / 0x42 / 0x01)",
            "Fastboot - bootloader where the OEM exposes it",
            "Qualcomm EDL 9008 (0x05C6:0x9008) - OEM/service access only, not present on all OEM builds",
            "MTP / PTP",
        ],
        diagnostic_procedure=(
            "Authorize ADB, read ro.soc.model, ro.build.version.release, ro.build.fingerprint and battery state; "
            "check whether the OEM allows bootloader unlock before planning any fastboot work; capture logcat for crashes."
        ),
        recovery_procedure=(
            "Use stock recovery cache wipe for boot problems, then official OEM firmware for the exact model "
            "(for Samsung: Smart Switch or authorized service tools). EDL is a service-channel last resort."
        ),
        known_errors=[
            {"title": "Fastboot unavailable after OEM updates", "description": "Some OEMs disable fastboot or bootloader unlock on carrier builds; use the official recovery path."},
            {"title": "Device disconnects during ADB sessions", "description": "Usually a charge-only cable, worn USB-C port or power-saving USB suspend; test with a known-good data cable."},
        ],
        compatibility_warnings="Not every OEM enables EDL, fastboot or bootloader unlock on SM7325 devices. Do not assume a mode exists; verify it on the specific model.",
        docs_url="https://www.qualcomm.com/products/mobile/snapdragon/smartphones/snapdragon-7-series-mobile-platforms/snapdragon-778g-5g-mobile-platform",
    ),
    _proc(
        "sd695",
        vendor_group="Qualcomm Snapdragon", vendor="Qualcomm", family="Snapdragon 6 Series",
        marketing_name="Snapdragon 695 5G", model_number="SM6375",
        architecture="ARMv8.2-A, 64-bit (2x Cortex-A78 + 6x Cortex-A55)",
        process_nm="6 nm", gpu="Adreno 619", release_year=2021,
        summary="Cost-efficient 5G platform for mid-range phones.",
        identification_procedure="adb shell getprop ro.soc.manufacturer -> Qualcomm; getprop ro.soc.model -> SM6375; getprop ro.board.platform -> holi on many builds.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Fastboot where enabled by OEM", "Qualcomm EDL 9008 - OEM/service only", "MTP / PTP"],
        diagnostic_procedure="Check ADB authorization, read SoC and build properties, inspect battery/charging state and capture logcat before any reboot.",
        recovery_procedure="Stock recovery cache wipe -> OEM official firmware/repair tool -> authorized service EDL only as a last resort.",
        known_errors=[
            {"title": "Fastboot reports locked bootloader", "description": "Carrier and some regional variants are not unlockable. Use signed OEM recovery only."},
            {"title": "Sahara / EDL handshake stalls", "description": "Often cable, port or driver related; EDL must not be attempted without the correct signed programmer."},
        ],
        compatibility_warnings="On-device tools cannot enter or use EDL. Availability of fastboot and unlock varies by OEM and region.",
        docs_url="https://www.qualcomm.com/products/mobile/snapdragon/smartphones/snapdragon-6-series-mobile-platforms",
    ),
    _proc(
        "sd888",
        vendor_group="Qualcomm Snapdragon", vendor="Qualcomm", family="Snapdragon 8 Series",
        marketing_name="Snapdragon 888 5G", model_number="SM8350",
        architecture="ARMv8.2-A, 64-bit (1x Cortex-X1 + 3x Cortex-A78 + 4x Cortex-A55)",
        process_nm="5 nm", gpu="Adreno 660", release_year=2020,
        summary="2021 flagship platform; adb shell getprop ro.board.platform reports lahaina on most builds.",
        identification_procedure="adb shell getprop ro.soc.manufacturer -> Qualcomm; getprop ro.soc.model -> SM8350; getprop ro.board.platform -> lahaina.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Fastboot (many OEMs; unlock policy varies)", "Qualcomm EDL 9008 - OEM/service only", "MTP / PTP"],
        diagnostic_procedure="Confirm ADB, read SoC/build properties, check thermal state (dumpsys battery temperature) and logcat. Older flagships may show battery wear before SoC faults.",
        recovery_procedure="OEM-signed official images via fastboot (if unlock is permitted) or the OEM desktop repair tool; EDL only through authorized service.",
        known_errors=[
            {"title": "Random reboots under load", "description": "Check battery health, thermal state and logcat watchdog messages before assuming SoC failure."},
            {"title": "Fastboot flashing blocked", "description": "Locked bootloader on carrier models; do not attempt bypasses."},
        ],
        compatibility_warnings="Unlocking rules depend on OEM and region. Never use leaked service tools or unsigned loaders.",
        docs_url="https://www.qualcomm.com/products/mobile/snapdragon/smartphones/snapdragon-8-series-mobile-platforms",
    ),
    _proc(
        "sd860",
        vendor_group="Qualcomm Snapdragon", vendor="Qualcomm", family="Snapdragon 8 Series",
        marketing_name="Snapdragon 860", model_number="SM8150-AC",
        architecture="ARMv8.2-A, 64-bit (1x Cortex-A76 + 3x Cortex-A76 + 4x Cortex-A55)",
        process_nm="7 nm", gpu="Adreno 640", release_year=2019,
        summary="Refresh of the Snapdragon 855+ platform used in performance-focused mid-range phones released from 2021.",
        identification_procedure="adb shell getprop ro.soc.model -> SM8150-AC on Android 12+; getprop ro.board.platform is msmnile on most builds.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Fastboot where OEM allows unlock", "Qualcomm EDL 9008 - OEM/service only", "MTP / PTP"],
        diagnostic_procedure="ADB properties, battery health and logcat. Check for overheating and battery wear on older units.",
        recovery_procedure="Official OEM fastboot images if the bootloader can be unlocked; otherwise OEM service tools only.",
        known_errors=[{"title": "Bootloop after custom ROM or root", "description": "Restore the official boot/system image for the exact codename; data may be lost."}],
        compatibility_warnings="Legacy platform: tool and firmware availability depends on OEM support, which may be end-of-life.",
        docs_url="https://www.qualcomm.com/products/mobile/snapdragon/smartphones/snapdragon-8-series-mobile-platforms",
    ),
    _proc(
        "sd732g",
        vendor_group="Qualcomm Snapdragon", vendor="Qualcomm", family="Snapdragon 7 Series",
        marketing_name="Snapdragon 732G", model_number="SM7150-AC",
        architecture="ARMv8.2-A, 64-bit (2x Cortex-A76 + 6x Cortex-A55)",
        process_nm="8 nm", gpu="Adreno 618", release_year=2020,
        summary="4G mid-range platform used in popular budget phones such as the Redmi Note 10 Pro.",
        identification_procedure="adb shell getprop ro.soc.model -> SM7150-AC on Android 12+; ro.board.platform is atoll on most builds.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Fastboot where OEM enables unlock (Xiaomi requires Mi Unlock authorization)", "Qualcomm EDL 9008 - OEM/service only", "MTP / PTP"],
        diagnostic_procedure="Read ADB properties, battery/charging state and logcat. On Xiaomi devices, bootloader unlock requires an authorized Mi account and waiting period.",
        recovery_procedure="Official OEM fastboot/ROM for the exact codename after unlock authorization, or authorized service tools. Never use leaked EDL accounts or loaders.",
        known_errors=[
            {"title": "Mi Unlock waiting period / account binding", "description": "Xiaomi enforces account binding and a waiting period; there is no legitimate bypass."},
            {"title": "Fastboot not detected on Windows", "description": "Install the Google USB driver or OEM driver through the Windows companion; test with another cable."},
        ],
        compatibility_warnings="Do not use unofficial 'EDL bypass' services. They breach OEM security and can permanently damage the device.",
        docs_url="https://www.qualcomm.com/products/mobile/snapdragon/smartphones/snapdragon-7-series-mobile-platforms",
    ),
    _proc(
        "sd680",
        vendor_group="Qualcomm Snapdragon", vendor="Qualcomm", family="Snapdragon 6 Series",
        marketing_name="Snapdragon 680 4G", model_number="SM6225",
        architecture="ARMv8.2-A, 64-bit (4x Cortex-A73 + 4x Cortex-A53)",
        process_nm="6 nm", gpu="Adreno 610", release_year=2021,
        summary="Entry-level 4G platform used in many budget phones.",
        identification_procedure="adb shell getprop ro.soc.model -> SM6225 on Android 12+; ro.board.platform is khaje on many builds.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Fastboot where OEM enables it", "Qualcomm EDL 9008 - OEM/service only", "MTP / PTP"],
        diagnostic_procedure="ADB property check, battery/storage state and logcat. Entry devices often have small eMMC storage that fills up quickly.",
        recovery_procedure="Stock recovery cache wipe -> OEM official firmware/repair tool -> authorized service.",
        known_errors=[{"title": "Storage full causing boot problems", "description": "Small internal storage fills with updates and caches; check df and clear caches via recovery."}],
        compatibility_warnings="OEM firmware and EDL loaders are model-specific. Unsigned images will be rejected or brick the device.",
        docs_url="https://www.qualcomm.com/products/mobile/snapdragon/smartphones/snapdragon-6-series-mobile-platforms",
    ),
    _proc(
        "d9200",
        vendor_group="MediaTek", vendor="MediaTek", family="Dimensity",
        marketing_name="Dimensity 9200", model_number="MT6985",
        architecture="ARMv9-A, 64-bit (1x Cortex-X3 + 3x Cortex-A715 + 4x Cortex-A510)",
        process_nm="4 nm", gpu="Immortalis-G715", release_year=2022,
        summary="MediaTek flagship platform. MediaTek phones usually use ADB, OEM fastboot and the MediaTek preloader/BROM modes.",
        identification_procedure="adb shell getprop ro.soc.manufacturer -> MediaTek; getprop ro.soc.model -> MT6985; getprop ro.board.platform -> mt6985 on most builds.",
        usb_modes=[
            "ADB - USB debugging (0xFF/0x42/0x01)",
            "Fastboot - available on some OEM builds; MediaTek phones vary",
            "MediaTek preloader / BROM (vendor 0x0E8D) - low-level USB modes",
            "MTP / PTP",
        ],
        diagnostic_procedure="Authorize ADB, read SoC/build props, battery state and logcat. Check whether the OEM provides fastboot and unlock support before any bootloader work.",
        recovery_procedure="Prefer stock recovery and OEM-signed update packages. Low-level MediaTek download modes require Download Agent (DA) files and tools issued to authorized service partners; Phone Master Pro cannot use them.",
        known_errors=[
            {"title": "MediaTek USB VCOM drivers missing on Windows", "description": "Low-level modes need OEM-provided VCOM drivers; install only from the OEM or authorized service channel."},
            {"title": "Preloader mode disconnects quickly", "description": "Preloader windows are short; this is normal and is not something an Android app can reliably capture or use."},
        ],
        compatibility_warnings="BROM/preloader access and DA authentication are service-channel operations. Unauthorized Download Agents are not supported.",
        docs_url="https://www.mediatek.com/products/smartphones/dimensity-9200",
    ),
    _proc(
        "d700",
        vendor_group="MediaTek", vendor="MediaTek", family="Dimensity",
        marketing_name="Dimensity 700", model_number="MT6833",
        architecture="ARMv8.2-A, 64-bit (2x Cortex-A76 + 6x Cortex-A55)",
        process_nm="7 nm", gpu="Mali-G57 MC2", release_year=2020,
        summary="Entry 5G MediaTek platform used in many budget 5G phones.",
        identification_procedure="adb shell getprop ro.soc.manufacturer -> MediaTek; getprop ro.soc.model -> MT6833; getprop ro.board.platform -> mt6833.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Fastboot on some OEM builds", "MediaTek preloader / BROM (vendor 0x0E8D)", "MTP / PTP"],
        diagnostic_procedure="ADB properties, battery/storage and logcat; confirm fastboot availability before planning any flashing.",
        recovery_procedure="Stock recovery -> OEM official updates/tools -> authorized service for low-level MediaTek modes.",
        known_errors=[{"title": "SP Flash-style low-level operations", "description": "Unauthorized tools and DA files are not recommended; use only OEM-authorized software."}],
        compatibility_warnings="MediaTek low-level USB modes are not accessible from Phone Master Pro. Firmware must match the exact model and partition layout.",
        docs_url="https://www.mediatek.com/products/smartphones/dimensity-700",
    ),
    _proc(
        "g99",
        vendor_group="MediaTek", vendor="MediaTek", family="Helio G",
        marketing_name="Helio G99", model_number="MT6789",
        architecture="ARMv8.2-A, 64-bit (2x Cortex-A76 + 6x Cortex-A55)",
        process_nm="6 nm", gpu="Mali-G57 MC2", release_year=2022,
        summary="4G gaming-oriented mid-range platform.",
        identification_procedure="adb shell getprop ro.soc.model -> MT6789; getprop ro.board.platform -> mt6789; getprop ro.hardware starts with mt6789.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Fastboot on some OEM builds", "MediaTek preloader / BROM (vendor 0x0E8D)", "MTP / PTP"],
        diagnostic_procedure="ADB properties, thermal state (dumpsys battery), logcat. Check battery wear on gaming phones.",
        recovery_procedure="Stock recovery and OEM-signed updates first; authorized service for low-level tools.",
        known_errors=[{"title": "Overheating during charging", "description": "Check charger/cable, battery health and charging IC temperature before blaming the SoC."}],
        compatibility_warnings="Firmware is model-specific even when two phones share the same SoC.",
        docs_url="https://www.mediatek.com/products/smartphones/mediatek-helio-g99",
    ),
    _proc(
        "g95",
        vendor_group="MediaTek", vendor="MediaTek", family="Helio G",
        marketing_name="Helio G95", model_number="MT6785",
        architecture="ARMv8.2-A, 64-bit (2x Cortex-A76 + 6x Cortex-A55)",
        process_nm="12 nm", gpu="Mali-G76 MC4", release_year=2019,
        summary="4G gaming platform used in several 2020-2021 mid-range phones.",
        identification_procedure="adb shell getprop ro.soc.model -> MT6785 (Helio G95/G90T family); getprop ro.board.platform -> mt6785.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Fastboot on some OEM builds", "MediaTek preloader / BROM (vendor 0x0E8D)", "MTP / PTP"],
        diagnostic_procedure="ADB properties, battery/thermal state and logcat.",
        recovery_procedure="Stock recovery and OEM-signed updates; authorized service for low-level work.",
        known_errors=[{"title": "Thermal throttling complaints", "description": "Expected under sustained load; verify battery temperature and charging behavior before hardware work."}],
        compatibility_warnings="Some OEM builds report MT6785V/MT6785T variants; verify with the device label before downloading firmware.",
        docs_url="https://www.mediatek.com/products/smartphones/mediatek-helio-g95",
    ),
    _proc(
        "unisoc_t606",
        vendor_group="Unisoc / Spreadtrum", vendor="UNISOC", family="Tiger",
        marketing_name="Tiger T606", model_number=None,
        architecture="ARMv8.2-A, 64-bit (2x Cortex-A75 + 6x Cortex-A55)",
        process_nm="12 nm", gpu="Mali-G57 MP1", release_year=2021,
        summary="Entry-level 4G platform from UNISOC (formerly Spreadtrum). Model naming varies by OEM build; no device is verified in this catalog yet.",
        identification_procedure="adb shell getprop ro.soc.manufacturer -> Unisoc/Spreadtrum on recent builds; getprop ro.soc.model and ro.board.platform vary by OEM firmware. Confirm the chip from the device label or an OEM-authorized tool.",
        usb_modes=["ADB - USB debugging on supported OEM builds", "Fastboot - OEM-dependent, uncommon on entry devices", "UNISOC/Spreadtrum download mode (vendor 0x1782) - service channel only", "MTP / PTP"],
        diagnostic_procedure="ADB properties, battery/storage and logcat. Entry devices often lack fastboot; rely on OEM service tools and official update paths.",
        recovery_procedure="Use the OEM's official firmware update method or authorized service. Spreadtrum/UNISOC research download tools and .pac firmware are service-channel assets and are not used by Phone Master Pro.",
        known_errors=[{"title": "No public firmware portal", "description": "UNISOC does not publish consumer factory firmware; packages come from OEM service channels."}],
        compatibility_warnings="Model numbers and firmware signing vary by OEM. Do not flash generic .pac files from third-party sites.",
        docs_url="https://www.unisoc.com",
    ),
    _proc(
        "sc9863a",
        vendor_group="Unisoc / Spreadtrum", vendor="UNISOC", family="SC9863",
        marketing_name="Spreadtrum SC9863A", model_number="SC9863A",
        architecture="ARMv8.2-A, 64-bit (8x Cortex-A55)",
        process_nm="28 nm", gpu="PowerVR GE8322", release_year=2018,
        summary="Legacy entry-level Spreadtrum platform found in older budget phones and tablets.",
        identification_procedure="adb shell getprop ro.soc.model and ro.board.platform (often sharkl3 on this family); ro.hardware may start with sp9863a.",
        usb_modes=["ADB where USB debugging is available", "UNISOC/Spreadtrum download mode (vendor 0x1782) - service channel only", "MTP / PTP"],
        diagnostic_procedure="ADB properties, storage and battery state. Old batteries and worn charging ports are common faults.",
        recovery_procedure="OEM-signed firmware through authorized service; consumer-facing low-level tools are not recommended.",
        known_errors=[{"title": "Legacy Android version", "description": "Many devices are stuck on older Android releases; app compatibility may be limited."}],
        compatibility_warnings="Firmware must match the exact OEM model and partition layout. .pac files from other models will brick the device.",
        docs_url="https://www.unisoc.com",
    ),
    _proc(
        "exynos1380",
        vendor_group="Samsung Exynos", vendor="Samsung", family="Exynos 1300",
        marketing_name="Exynos 1380", model_number="S5E8835",
        architecture="ARMv8.2-A, 64-bit (4x Cortex-A78 + 4x Cortex-A55)",
        process_nm="5 nm", gpu="Mali-G68 MP5", release_year=2023,
        summary="Samsung mid-range 5G platform used in Galaxy A54 5G and similar models.",
        identification_procedure="adb shell getprop ro.soc.manufacturer -> Samsung; getprop ro.soc.model -> S5E8835; getprop ro.board.platform -> s5e8835 on Galaxy builds.",
        usb_modes=["ADB - USB debugging (0xFF/0x42/0x01)", "Samsung Download mode (Odin protocol) - vendor 0x04E8, service/owner flashing only", "MTP / PTP", "Fastboot is not used on Samsung phones"],
        diagnostic_procedure="ADB properties, battery/storage state and logcat. Use Samsung's own diagnostics (*#0*# on supported models) for sensor and display tests.",
        recovery_procedure="Samsung Smart Switch emergency recovery or authorized Samsung service tools. Download mode flashing requires firmware signed for the exact model/region; Phone Master Pro does not flash on-device.",
        known_errors=[
            {"title": "Odin-style flashing failures", "description": "Wrong CSC/region firmware, cable or port problems, or bootloader version mismatch. Use only Samsung-signed firmware for the exact model."},
            {"title": "Cannot enter Download mode with button combo", "description": "Confirm the key combo for the model and try a USB data cable connected to a workstation."},
        ],
        compatibility_warnings="Samsung does not use fastboot. Unlocking bootloaders on carrier variants may be impossible. Never use leaked service firmware or bypass tools.",
        docs_url="https://semiconductor.samsung.com/processor/mobile-processor/exynos-1380/",
    ),
    _proc(
        "exynos2200",
        vendor_group="Samsung Exynos", vendor="Samsung", family="Exynos 2200",
        marketing_name="Exynos 2200", model_number="S5E9925",
        architecture="ARMv9-A, 64-bit (1x Cortex-X2 + 3x Cortex-A710 + 4x Cortex-A510)",
        process_nm="4 nm", gpu="Xclipse 920 (AMD RDNA 2)", release_year=2022,
        summary="Samsung flagship platform with AMD RDNA-based GPU.",
        identification_procedure="adb shell getprop ro.soc.manufacturer -> Samsung; getprop ro.soc.model -> S5E9925; getprop ro.board.platform -> s5e9925.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Samsung Download mode (Odin protocol) - vendor 0x04E8", "MTP / PTP", "Fastboot is not used on Samsung phones"],
        diagnostic_procedure="ADB properties, thermal state and logcat. Check battery health and charging circuit on older flagships.",
        recovery_procedure="Samsung Smart Switch / authorized service tools with model- and region-specific signed firmware.",
        known_errors=[{"title": "Firmware region mismatch", "description": "CSC/region mismatches cause failures or missing features; verify the exact model and region before flashing."}],
        compatibility_warnings="Bootloader unlock is region- and model-dependent. Use only Samsung-signed firmware.",
        docs_url="https://semiconductor.samsung.com/processor/mobile-processor/exynos-2200/",
    ),
    _proc(
        "exynos1280",
        vendor_group="Samsung Exynos", vendor="Samsung", family="Exynos 1200",
        marketing_name="Exynos 1280", model_number="S5E8825",
        architecture="ARMv8.2-A, 64-bit (2x Cortex-A78 + 6x Cortex-A55)",
        process_nm="5 nm", gpu="Mali-G68 MP4", release_year=2022,
        summary="Samsung mid-range 5G platform used in Galaxy A-series and M-series phones.",
        identification_procedure="adb shell getprop ro.soc.model -> S5E8825; getprop ro.board.platform -> s5e8825 on Galaxy builds.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Samsung Download mode (Odin protocol) - vendor 0x04E8", "MTP / PTP", "Fastboot is not used on Samsung phones"],
        diagnostic_procedure="ADB properties, battery/storage and logcat; Samsung diagnostics menu for hardware tests.",
        recovery_procedure="Smart Switch emergency recovery or authorized Samsung service with exact-model firmware.",
        known_errors=[{"title": "Bootloop after OTA", "description": "Try stock recovery cache wipe first; use Smart Switch or service tools before any factory reset."}],
        compatibility_warnings="Use firmware signed for the exact model/region. Do not use third-party Odin packages of unknown origin.",
        docs_url="https://semiconductor.samsung.com/processor/mobile-processor/exynos-1280/",
    ),
    _proc(
        "apple_a16",
        vendor_group="Apple A-series", vendor="Apple", family="Apple A",
        marketing_name="Apple A16 Bionic", model_number="APL1W10",
        architecture="ARMv8.6-A, 64-bit (6-core: 2 performance + 4 efficiency)",
        process_nm="4 nm (TSMC N4P)", gpu="Apple 5-core GPU", release_year=2022,
        summary="Apple silicon used in iPhone 14 Pro / 14 Pro Max, iPhone 15 / 15 Plus and iPad (A16). Not accessible through Android debug interfaces.",
        identification_procedure="iOS does not expose chipset properties to third-party tools. Identify the model from Settings > General > About (e.g. iPhone 15 = iPhone15,4; iPhone 14 Pro = iPhone15,2) or from the USB product/vendor ID 0x05AC. Chip-level identification requires Apple-authorized service tools.",
        usb_modes=["USB / Lockdown mode (normal data and trust prompt)", "Recovery mode (iTunes / Finder / Apple Devices restore)", "DFU mode (Apple service / restore)"],
        diagnostic_procedure="Record the model identifier and iOS version, check battery health in Settings, review crash logs, and confirm whether the device is Activation Locked (owner's Apple Account required). Do not attempt to bypass Activation Lock or passcodes.",
        recovery_procedure="Use official Apple software (Finder on macOS, Apple Devices on Windows) or an Apple Authorized Service Provider. DFU restore erases the device and requires the owner's Apple Account for reactivation.",
        known_errors=[
            {"title": "Restore error 4013 / 4014", "description": "Can indicate cable/port problems, firmware mismatch or hardware (NAND) issues. Try a known-good cable and official software; escalate to Apple service if it persists."},
            {"title": "Activation Lock", "description": "Only the original owner's Apple Account can remove it. Legitimate repair shops must verify ownership or decline the job."},
        ],
        compatibility_warnings=_APPLE_WARN,
        docs_url="https://support.apple.com/iphone",
    ),
    _proc(
        "tensor_gs101",
        vendor_group="Other supported chipsets", vendor="Google", family="Google Tensor",
        marketing_name="Google Tensor (GS101)", model_number="GS101",
        architecture="ARMv8.2-A, 64-bit (2x Cortex-X1 + 2x Cortex-A78 + 4x Cortex-A55)",
        process_nm="5 nm", gpu="Mali-G78 MP20", release_year=2021,
        summary="Google's first Tensor SoC used in Pixel 6 and Pixel 6a. Best supported platform for official recovery: Google publishes factory images, full OTA images and Android Flash Tool.",
        identification_procedure="adb shell getprop ro.soc.manufacturer -> Google; getprop ro.soc.model -> GS101; getprop ro.board.platform -> gs101; getprop ro.product.device -> oriole / bluejay.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Fastboot (interface 0xFF/0x42/0x03) - bootloader unlock supported by Google after OEM unlocking toggle", "Google Pixel factory/OTA restore via web tools on a workstation", "MTP / PTP"],
        diagnostic_procedure="ADB properties, logcat and battery state. In fastboot read getvar product, current-slot, unlocked and battery voltage. Use the official Google pages for factory images and OTA packages for the exact codename.",
        recovery_procedure="Preferred: official Google factory images / full OTA / Android Flash Tool on a desktop browser. Bootloop on A/B devices may be fixed by switching slots or flashing the matching full OTA. Re-locking the bootloader requires a completely stock, verified image.",
        known_errors=[{"title": "Failed to boot after OTA (A/B slot)", "description": "Try booting the other slot from fastboot before flashing. Back up first when the device still boots."}, {"title": "Fastboot unlock not allowed", "description": "OEM unlocking must be enabled in Developer options and the device must be network-connected and factory reset as prompted."}],
        compatibility_warnings="Use only images published by Google for the exact device codename. Flashing the wrong codename can hard-brick the device.",
        docs_url="https://developers.google.com/android/images",
    ),
    _proc(
        "tensor_g2",
        vendor_group="Other supported chipsets", vendor="Google", family="Google Tensor",
        marketing_name="Google Tensor G2", model_number="GS201",
        architecture="ARMv8.2-A, 64-bit (2x Cortex-X1 + 2x Cortex-A78 + 4x Cortex-A55)",
        process_nm="4 nm (Samsung 4LPE)", gpu="Mali-G710 MP7", release_year=2022,
        summary="Second-generation Tensor SoC used in Pixel 7 series; official factory images and OTA packages are available from Google.",
        identification_procedure="adb shell getprop ro.soc.manufacturer -> Google; getprop ro.soc.model -> GS201; getprop ro.board.platform -> gs201; getprop ro.product.device -> panther on Pixel 7.",
        usb_modes=["ADB (0xFF/0x42/0x01)", "Fastboot (interface 0xFF/0x42/0x03)", "Google Pixel factory/OTA restore via web tools on a workstation", "MTP / PTP"],
        diagnostic_procedure="ADB properties, logcat, battery state; fastboot getvar product/current-slot/unlocked. Verify the codename matches the firmware page before any restore.",
        recovery_procedure="Official Google factory images, full OTA images or Android Flash Tool on a workstation. Flashing wipes data unless explicitly preserved by the chosen method.",
        known_errors=[{"title": "Wrong codename image", "description": "Pixel 7 (panther) and Pixel 7 Pro (cheetah) images are not interchangeable."}],
        compatibility_warnings="Only flash Google-published images for the exact codename. On-device flashing is intentionally not offered by Phone Master Pro.",
        docs_url="https://developers.google.com/android/images",
    ),
]
PROC_ID = {p["marketing_name"]: p["id"] for p in PROCESSORS}

# ----------------------------------------------------------------------------- devices
def _device(key, brand, model_name, model_numbers, codename, release_year, launch_os, processors, notes, verified=True):
    return {
        "id": uid("device", key),
        "brand_id": BRAND_ID[brand],
        "brand_name": brand,
        "model_name": model_name,
        "model_numbers": model_numbers,
        "codename": codename,
        "release_year": release_year,
        "launch_os": launch_os,
        "notes": notes,
        "verified": verified,
        "updated_at": TS,
        "_processors": processors,
    }


DEVICES = [
    _device("a52s", "Samsung", "Galaxy A52s 5G", ["SM-A528B"], "a52sxq", 2021, "Android 11", ["Snapdragon 778G 5G"],
            "Global 5G variant uses Snapdragon 778G 5G (SM7325). Check the model suffix (B/DS, etc.) on the label."),
    _device("s23", "Samsung", "Galaxy S23", ["SM-S911B"], "dm1q", 2023, "Android 13", ["Snapdragon 8 Gen 2"],
            "SM-S911B uses Snapdragon 8 Gen 2 for Galaxy, a customized SM8550 variant. Other regions use different model numbers - verify the label."),
    _device("a54", "Samsung", "Galaxy A54 5G", ["SM-A546B"], "a54x", 2023, "Android 13", ["Exynos 1380"],
            "SM-A546B (global) uses Exynos 1380."),
    _device("pixel6", "Google", "Pixel 6", ["G9S9B16", "GB7N6"], "oriole", 2021, "Android 12", ["Google Tensor (GS101)"],
            "Factory images and full OTA packages are published by Google for codename oriole."),
    _device("pixel6a", "Google", "Pixel 6a", ["GX7AS", "GB62Z", "G1AZG"], "bluejay", 2022, "Android 12", ["Google Tensor (GS101)"],
            "Shares Tensor GS101 with Pixel 6; firmware is codename-specific (bluejay)."),
    _device("pixel7", "Google", "Pixel 7", ["GVU6C", "GQML3"], "panther", 2022, "Android 13", ["Google Tensor G2"],
            "Firmware is codename-specific (panther) and not interchangeable with Pixel 7 Pro (cheetah)."),
    _device("rn10pro", "Xiaomi", "Redmi Note 10 Pro", ["M2101K6G"], "sweet", 2021, "Android 11", ["Snapdragon 732G"],
            "Global variant. Regional variants (e.g. Redmi Note 10 Pro Max) may use another codename - verify before downloading firmware."),
    _device("pocox3pro", "Xiaomi", "Poco X3 Pro", ["M2102J20SG"], "vayu", 2021, "Android 11", ["Snapdragon 860"],
            "Global variant (vayu). Xiaomi bootloader unlock requires Mi Unlock authorization and an account waiting period."),
    _device("rn11", "Xiaomi", "Redmi Note 11 (4G)", ["2201117TG"], "spes", 2022, "Android 11", ["Snapdragon 680 4G"],
            "4G global variant; 5G variants use MediaTek chipsets and a different codename."),
    _device("op9", "OnePlus", "OnePlus 9", ["LE2113", "LE2115"], "lemonade", 2021, "Android 11", ["Snapdragon 888 5G"],
            "Global/Europe (LE2113) and North America (LE2115) variants; carrier variants may differ."),
    _device("iphone15", "Apple", "iPhone 15", ["A3090", "iPhone15,4"], "iPhone15,4", 2023, "iOS 17", ["Apple A16 Bionic"],
            "Apple hardware. Diagnostic workflows in Phone Master Pro are limited to documentation and official-channel guidance; no ADB/Fastboot support."),
]

# ----------------------------------------------------------------------------- firmware (verified official sources only)
FIRMWARE = [
    {
        "id": uid("firmware", "pixel6-factory"),
        "brand_id": BRAND_ID["Google"], "brand_name": "Google",
        "device_id": uid("device", "pixel6"), "model_name": "Pixel 6", "codename": "oriole",
        "region": "Global (carrier-unlocked and carrier-specific variants listed on source page)",
        "android_version": "Android 12 and later (per release)", "build_number": "Varies by release - listed on source page",
        "firmware_version": "Google Pixel factory images (full flash packages)",
        "source_type": "official_page", "source_name": "Google Pixel Factory Images",
        "source_url": "https://developers.google.com/android/images#oriole",
        "file_size_bytes": None, "checksum": None, "checksum_algorithm": "SHA-256 (listed per package on source page)",
        "compatibility_notes": "Choose the package whose codename is oriole and whose build matches the target device. Flashing erases user data.",
        "release_notes": "Official Google factory images; download links and checksums are published on the source page.",
        "published_at": None, "verification_status": "official_source", "verified": True, "updated_at": TS,
    },
    {
        "id": uid("firmware", "pixel6-ota"),
        "brand_id": BRAND_ID["Google"], "brand_name": "Google",
        "device_id": uid("device", "pixel6"), "model_name": "Pixel 6", "codename": "oriole",
        "region": "Global",
        "android_version": "Android 12 and later (per release)", "build_number": "Varies by release - listed on source page",
        "firmware_version": "Google Pixel full OTA images",
        "source_type": "official_page", "source_name": "Google Pixel Full OTA Images",
        "source_url": "https://developers.google.com/android/ota#oriole",
        "file_size_bytes": None, "checksum": None, "checksum_algorithm": "SHA-256 (listed per package on source page)",
        "compatibility_notes": "Full OTA images can be sideloaded via stock recovery when the device boots to recovery. Build must match or be newer than the installed build.",
        "release_notes": "Official Google full OTA images; checksums published on the source page.",
        "published_at": None, "verification_status": "official_source", "verified": True, "updated_at": TS,
    },
    {
        "id": uid("firmware", "pixel6a-factory"),
        "brand_id": BRAND_ID["Google"], "brand_name": "Google",
        "device_id": uid("device", "pixel6a"), "model_name": "Pixel 6a", "codename": "bluejay",
        "region": "Global", "android_version": "Android 12 and later (per release)",
        "build_number": "Varies by release - listed on source page",
        "firmware_version": "Google Pixel factory images (full flash packages)",
        "source_type": "official_page", "source_name": "Google Pixel Factory Images",
        "source_url": "https://developers.google.com/android/images#bluejay",
        "file_size_bytes": None, "checksum": None, "checksum_algorithm": "SHA-256 (listed per package on source page)",
        "compatibility_notes": "Codename bluejay only. Factory images are not interchangeable with Pixel 6 (oriole).",
        "release_notes": "Official Google factory images; download links and checksums on the source page.",
        "published_at": None, "verification_status": "official_source", "verified": True, "updated_at": TS,
    },
    {
        "id": uid("firmware", "pixel7-factory"),
        "brand_id": BRAND_ID["Google"], "brand_name": "Google",
        "device_id": uid("device", "pixel7"), "model_name": "Pixel 7", "codename": "panther",
        "region": "Global", "android_version": "Android 13 and later (per release)",
        "build_number": "Varies by release - listed on source page",
        "firmware_version": "Google Pixel factory images (full flash packages)",
        "source_type": "official_page", "source_name": "Google Pixel Factory Images",
        "source_url": "https://developers.google.com/android/images#panther",
        "file_size_bytes": None, "checksum": None, "checksum_algorithm": "SHA-256 (listed per package on source page)",
        "compatibility_notes": "Codename panther only. Not interchangeable with Pixel 7 Pro (cheetah) or Pixel 7a (lynx).",
        "release_notes": "Official Google factory images; download links and checksums on the source page.",
        "published_at": None, "verification_status": "official_source", "verified": True, "updated_at": TS,
    },
]

FIRMWARE_DOWNLOAD_SOURCES = [
    {"id": uid("fw_source", "google-factory"), "brand_name": "Google", "title": "Google Pixel Factory Images", "url": "https://developers.google.com/android/images", "source_type": "official_page", "description": "Official full factory flash packages and checksums per Pixel codename. Flashing erases data.", "verified": True, "updated_at": TS},
    {"id": uid("fw_source", "google-ota"), "brand_name": "Google", "title": "Google Pixel Full OTA Images", "url": "https://developers.google.com/android/ota", "source_type": "official_page", "description": "Official full OTA images that can be sideloaded over ADB in stock recovery.", "verified": True, "updated_at": TS},
    {"id": uid("fw_source", "google-flash-tool"), "brand_name": "Google", "title": "Android Flash Tool (web, Chromium browsers)", "url": "https://flash.android.com/", "source_type": "official_tool", "description": "Google's browser-based flashing tool for supported Pixel devices. Requires a desktop browser with WebUSB and an unlocked bootloader where applicable.", "verified": True, "updated_at": TS},
    {"id": uid("fw_source", "samsung-support"), "brand_name": "Samsung", "title": "Samsung Support - Software Updates & Service", "url": "https://www.samsung.com/support/", "source_type": "official_support", "description": "Samsung does not publish unrestricted consumer firmware downloads; use Smart Switch emergency recovery or authorized service channels with exact model/region firmware.", "verified": True, "updated_at": TS},
    {"id": uid("fw_source", "apple-support"), "brand_name": "Apple", "title": "Apple Support - Restore & Update iPhone", "url": "https://support.apple.com/iphone", "source_type": "official_support", "description": "Use Finder (macOS) or Apple Devices (Windows) with official Apple software. Apple does not distribute IPSW files for manual flashing to end users.", "verified": True, "updated_at": TS},
]

# ----------------------------------------------------------------------------- drivers
def _drv(key, **kw):
    d = {"id": uid("driver", key), "updated_at": TS, "android_installable": False}
    d.update(kw)
    return d


DRIVERS = [
    _drv("platform_tools", name="Android SDK Platform Tools (ADB & fastboot)", category="ADB / Fastboot", vendor="Google",
         supported_os=["Windows", "macOS", "Linux"],
         description="Official adb and fastboot binaries for desktop workstations. Phone Master Pro implements its own ADB probe for Android host mode and does not bundle or execute these binaries.",
         installation_steps=["Download the archive for your OS from the official page.", "Extract it to a stable folder (for example C:\\platform-tools).", "Add the folder to PATH.", "Verify with 'adb version' and 'fastboot --version'.", "Enable Developer options and USB debugging on the phone, then authorize the RSA prompt."],
         official_url="https://developer.android.com/tools/releases/platform-tools",
         compatibility="All Android devices with USB debugging (ADB) or a fastboot-capable bootloader. USB drivers may still be required on Windows.",
         troubleshooting=["'adb' is not recognized: PATH not updated or terminal not restarted.", "'unauthorized': accept the RSA prompt on the phone; use 'adb kill-server' then 'adb start-server' if it never appears.", "'no permissions' on Linux: install udev rules for Android devices."]),
    _drv("google_usb", name="Google USB Driver", category="OEM USB driver", vendor="Google",
         supported_os=["Windows"],
         description="Windows driver for Pixel and Nexus devices in ADB and fastboot modes, distributed through Android Studio's SDK Manager.",
         installation_steps=["Open Android Studio > SDK Manager > SDK Tools.", "Enable 'Google USB Driver' and apply.", "Install from the SDK folder (extras/google/usb_driver) via Device Manager if needed.", "Reconnect the phone and confirm it appears without warnings."],
         official_url="https://developer.android.com/studio/run/win-usb",
         compatibility="Google Pixel / Nexus devices on Windows 10/11. Install only through the Windows companion; an Android phone cannot install Windows drivers.",
         troubleshooting=["Device shows a yellow warning in Device Manager: update the driver and point it to the extracted Google USB driver folder.", "Fastboot still missing: try a rear USB 2.0 port and a known-good data cable."]),
    _drv("samsung_usb", name="Samsung Android USB Driver", category="OEM USB driver", vendor="Samsung",
         supported_os=["Windows"],
         description="Official Windows driver for Samsung Galaxy phones and tablets, required for ADB and Download mode connections on Windows workstations.",
         installation_steps=["Download the installer from Samsung's developer site.", "Run the installer as administrator and reboot.", "Connect the phone with a data cable and confirm Device Manager lists Samsung Android Phone / ADB Interface.", "For Download mode, use a USB data cable and the correct key combo for the model."],
         official_url="https://developer.samsung.com/mobile/android-usb-driver.html",
         compatibility="Samsung Galaxy devices on Windows. Smart Switch may install its own driver; avoid mixing driver packages.",
         troubleshooting=["Smart Switch works but ADB does not: enable USB debugging and check Device Manager for ADB Interface.", "Odin/download-mode not detected: try another USB port/cable and reinstall the Samsung driver."]),
    _drv("qualcomm_edl", name="Qualcomm HS-USB QDLoader 9008 driver", category="Chipset USB driver", vendor="Qualcomm",
         supported_os=["Windows"],
         description="Driver for Qualcomm EDL mode (vendor 0x05C6, product 0x9008). It is not publicly distributed by Qualcomm; service partners obtain it through OEM/service channels.",
         installation_steps=["There is no legitimate public download; request the package from your OEM or authorized service partner.", "With the phone in EDL mode, locate 'QUSB_BULK' or 'Qualcomm HS-USB QDLoader 9008' in Device Manager.", "Update the driver and point it to the OEM-supplied INF folder.", "Confirm the COM port number shown by the tool you are authorized to use."],
         official_url="https://www.qualcomm.com/support",
         compatibility="Only devices that actually enter EDL 9008. Many OEMs restrict or disable EDL. Phone Master Pro cannot enter or use EDL.",
         troubleshooting=["Device appears for a few seconds then disappears: the bootloader may be retrying; do not repeatedly force power cycles.", "Unknown device with code 10: driver missing or wrong package; use the OEM-supplied driver only."]),
    _drv("mediatek_vcom", name="MediaTek USB VCOM Drivers", category="Chipset USB driver", vendor="MediaTek",
         supported_os=["Windows"],
         description="Virtual COM port drivers for MediaTek preloader/BROM and diagnostic ports. MediaTek does not publish a single universal consumer package; OEMs and authorized partners provide them.",
         installation_steps=["Obtain the VCOM driver package from your OEM or authorized service partner.", "Install while the phone is disconnected.", "Connect the phone in the relevant MediaTek mode and check Device Manager for MediaTek USB Port / Preloader.", "Note the COM port for the authorized tool you are using."],
         official_url="https://www.mediatek.com/",
         compatibility="Only some MediaTek modes and OEM builds. Normal ADB and file transfer do not need VCOM drivers.",
         troubleshooting=["VCOM port appears only briefly: preloader windows are short by design.", "Unsigned driver errors on Windows 10/11: use properly signed OEM packages only."]),
    _drv("unisoc_usb", name="UNISOC / Spreadtrum USB Driver", category="Chipset USB driver", vendor="UNISOC",
         supported_os=["Windows"],
         description="Driver for UNISOC/Spreadtrum download mode (vendor 0x1782). Distributed to service partners; no universal public package exists.",
         installation_steps=["Request the driver from your OEM or authorized UNISOC service partner.", "Install the INF package using Device Manager when the phone is in download mode.", "Confirm the port appears in the authorized tool.", "Use only firmware signed for the exact model."],
         official_url="https://www.unisoc.com/",
         compatibility="UNISOC/Spreadtrum devices in download mode. Not needed for ADB or MTP.",
         troubleshooting=["Unknown device in Device Manager: driver missing or device not in download mode.", "Connection drops: check cable/port and battery charge."]),
    _drv("apple_usb", name="Apple Devices / Apple Mobile Device Support", category="OEM USB driver", vendor="Apple",
         supported_os=["Windows"],
         description="Apple's official Windows software stack for connecting, backing up, updating and restoring iPhone and iPad. Installed via the Microsoft Store 'Apple Devices' app or iTunes for Windows.",
         installation_steps=["Install 'Apple Devices' from the Microsoft Store (recommended) or iTunes for Windows from apple.com.", "Launch the app once and approve any driver prompts.", "Connect the iPhone with a data cable and tap Trust on the device.", "Use Restore / Update for recovery mode or DFU workflows."],
         official_url="https://support.apple.com/downloads",
         compatibility="iPhone and iPad on Windows 10/11. Activation Lock and passcodes are never bypassed.",
         troubleshooting=["iPhone not recognized: unlock the phone, tap Trust, try another USB port and a certified cable.", "Restore errors such as 4013: try another cable/PC and update Apple Devices before concluding hardware failure."]),
]

# ----------------------------------------------------------------------------- servicing tools
def _tool(key, **kw):
    d = {"id": uid("tool", key), "updated_at": TS}
    d.update(kw)
    return d


SERVICING_TOOLS = [
    _tool("platform_tools", name="Android SDK Platform Tools", vendor="Google", category="Official Android CLI tools",
          description="adb, fastboot and related official platform tools. Required for workstation-based diagnostics, backups and fastboot flashing.",
          official_url="https://developer.android.com/tools/releases/platform-tools",
          license="Android SDK terms / Apache-2.0 components", platforms=["Windows", "macOS", "Linux"],
          authorized_channels_only=False,
          notes="Phone Master Pro does not bundle or execute adb/fastboot binaries. On-device USB probing uses a separate built-in ADB handshake."),
    _tool("android_flash_tool", name="Android Flash Tool", vendor="Google", category="Official web flashing tool",
          description="Browser-based flashing and recovery tool for supported Pixel devices. Runs on a desktop Chromium browser with WebUSB.",
          official_url="https://flash.android.com/",
          license="Google proprietary web service", platforms=["Web (Chromium desktop)"],
          authorized_channels_only=False,
          notes="Requires bootloader unlock for full flashing. Deletes user data; review the prompts carefully."),
    _tool("smart_switch", name="Samsung Smart Switch", vendor="Samsung", category="OEM backup, update & recovery",
          description="Official Samsung desktop app for backups, software updates and emergency recovery of Galaxy devices.",
          official_url="https://www.samsung.com/smartswitch/",
          license="Samsung proprietary (free)", platforms=["Windows", "macOS"],
          authorized_channels_only=False,
          notes="Emergency recovery installs Samsung-signed firmware for the connected model. Keep a backup of customer data first."),
    _tool("apple_devices", name="Apple Devices / Finder", vendor="Apple", category="OEM backup, update & recovery",
          description="Official Apple software for backups, updates, recovery mode restore and DFU restore.",
          official_url="https://support.apple.com/downloads",
          license="Apple proprietary (free)", platforms=["Windows", "macOS"],
          authorized_channels_only=False,
          notes="Restoring requires the owner's Apple Account for Activation Lock. No bypass is supported."),
    _tool("oem_service", name="OEM-authorized service tools", vendor="Device manufacturer", category="Service-channel only",
          description="Manufacturer-issued service software (for example Samsung service tools, chipset vendor download tools) that is licensed only to authorized service partners.",
          official_url="https://www.samsung.com/support/",
          license="Proprietary - authorized service partners only", platforms=["Windows"],
          authorized_channels_only=True,
          notes="Not publicly distributed. Phone Master Pro never bundles, downloads or executes these tools; contact the manufacturer's service program."),
]
TOOL_ID = {t["name"]: t["id"] for t in SERVICING_TOOLS}

TOOL_COMPATIBILITY = []
for _p in PROCESSORS:
    name = _p["marketing_name"]
    if _p["vendor_group"] != "Apple A-series":
        TOOL_COMPATIBILITY.append({"id": uid("tool_compat", f"pt:{name}"), "tool_id": TOOL_ID["Android SDK Platform Tools"], "processor_id": _p["id"],
                                   "notes": "ADB works after authorization on all modern Android builds; fastboot depends on the OEM bootloader."})
    if _p["vendor_group"] == "Other supported chipsets":
        TOOL_COMPATIBILITY.append({"id": uid("tool_compat", f"aft:{name}"), "tool_id": TOOL_ID["Android Flash Tool"], "processor_id": _p["id"],
                                   "notes": "Official Google web flashing for supported Pixel codenames only."})
    if _p["vendor_group"] == "Samsung Exynos":
        TOOL_COMPATIBILITY.append({"id": uid("tool_compat", f"ss:{name}"), "tool_id": TOOL_ID["Samsung Smart Switch"], "processor_id": _p["id"],
                                   "notes": "Backup, update and emergency recovery with Samsung-signed firmware for Galaxy devices."})
    if _p["vendor_group"] == "Apple A-series":
        TOOL_COMPATIBILITY.append({"id": uid("tool_compat", f"ad:{name}"), "tool_id": TOOL_ID["Apple Devices / Finder"], "processor_id": _p["id"],
                                   "notes": "Official restore/update path for iPhone and iPad."})
    if _p["vendor_group"] in ("Qualcomm Snapdragon", "MediaTek", "Unisoc / Spreadtrum", "Samsung Exynos"):
        TOOL_COMPATIBILITY.append({"id": uid("tool_compat", f"oem:{name}"), "tool_id": TOOL_ID["OEM-authorized service tools"], "processor_id": _p["id"],
                                   "notes": "Low-level service operations (EDL/BROM/Download mode) are available only to authorized service partners."})

# ----------------------------------------------------------------------------- unlocking workflows (bundled documentation, no security bypass)
UNLOCKING_WORKFLOWS = [
    {
        "id": "carrier_unlock", "category": "Carrier unlock", "title": "Carrier / network unlock through the carrier",
        "summary": "Removing a carrier SIM restriction is done by the carrier that sold the phone once the device meets its unlock policy.",
        "eligibility": ["Device is fully paid off or the contract term is satisfied.", "Device is not reported lost, stolen or involved in fraud.", "Account is in good standing.", "Device is not waiting on a carrier lock period."],
        "requirements": ["Carrier account credentials or proof of purchase.", "Device IMEI (Settings > About phone or dial *#06#).", "The phone must be able to boot and show its IMEI."],
        "steps": [
            {"title": "Confirm the device is carrier-locked", "body": "Insert a SIM from another carrier or check Settings > Network / About for a carrier lock status. Record the exact model and IMEI."},
            {"title": "Check the carrier's unlock policy", "body": "Open the carrier's official unlock page. US carriers publish their policies and unlock portals; policies differ by country."},
            {"title": "Submit the unlock request", "body": "Provide the IMEI and account details. Keep the case or reference number."},
            {"title": "Apply the unlock", "body": "Follow the carrier's instructions. Many modern phones unlock remotely over the air after the request is approved; others need a temporary SIM from another carrier."},
            {"title": "Verify", "body": "Insert another carrier's SIM and confirm mobile data and calls work. Some devices need a restart or a carrier settings update."},
        ],
        "warnings": ["Phone Master Pro does not and cannot bypass carrier locks, generate unlock codes or use unauthorized unlock services.", "Never share the customer's account password with third parties."],
        "official_url": "https://www.fcc.gov/consumers/guides/cell-phone-unlocking", "official_label": "FCC consumer guide to phone unlocking",
    },
    {
        "id": "bootloader_unlock", "category": "Bootloader unlock", "title": "Bootloader unlocking where the manufacturer supports it",
        "summary": "Some manufacturers provide an official unlock path. It erases data and may void warranties or break banking/play-integrity features.",
        "eligibility": ["Manufacturer explicitly supports unlocking for that exact model and region.", "Device owner accepts data erasure.", "Device is not carrier-restricted from unlocking."],
        "requirements": ["Device owner's account (e.g. Google or Xiaomi account) and password.", "Windows/macOS/Linux workstation with Android SDK Platform Tools.", "Stable internet connection and charged battery (>50%).", "Full backup - unlocking wipes user data."],
        "steps": [
            {"title": "Check manufacturer support first", "body": "Google Pixel: enable Developer options > OEM unlocking, then follow Google's official unlock instructions in fastboot. Xiaomi: use the official Mi Unlock application and complete the account binding/waiting period. Samsung: only some regions/models allow OEM unlocking; carrier models often do not."},
            {"title": "Back up the device", "body": "Back up photos, chats and authenticator tokens. Unlocking performs a factory reset and may invalidate DRM keys."},
            {"title": "Enable OEM unlocking and USB debugging", "body": "Developer options > OEM unlocking and USB debugging. Connect to the workstation and authorize ADB."},
            {"title": "Use the official commands or tool", "body": "Example for Google Pixel (workstation): adb reboot bootloader, then fastboot flashing unlock. Confirm the on-screen prompt on the phone using the volume keys."},
            {"title": "Document the result", "body": "Record the unlock state (fastboot getvar unlocked) in the repair job. Warn the customer about banking apps, Play Integrity and OTA behavior."},
        ],
        "warnings": ["Do not use unofficial unlock tokens, 'FRP bypass' boxes or modified bootloaders.", "Flashing unsigned or wrong-model images after unlocking can permanently damage the device.", "Relocking the bootloader with modified software can brick the phone."],
        "official_url": "https://developers.google.com/android/images", "official_label": "Google Pixel factory images & unlock instructions",
    },
    {
        "id": "account_recovery", "category": "Account-owner recovery", "title": "Help the owner recover their own account",
        "summary": "Account recovery is performed only by the account owner through the provider's official recovery flow, with identity verification.",
        "eligibility": ["The requester is the account owner or has the owner's documented authorization.", "A recovery method (phone number, backup email, recovery codes) is available."],
        "requirements": ["Owner present or reachable to receive verification codes.", "Previous password, recovery email or phone access.", "Internet connection."],
        "steps": [
            {"title": "Identify the account type", "body": "Google account (Android), Apple Account (iPhone), or manufacturer account (Samsung, Xiaomi, etc.)."},
            {"title": "Start the official recovery flow", "body": "Google: accounts.google.com/signin/recovery. Apple: iforgot.apple.com. Samsung: account.samsung.com recovery. Follow the prompts on a trusted device."},
            {"title": "Verify ownership", "body": "Complete the requested verification (SMS, authenticator, recovery email, previous password). Identity verification is mandatory."},
            {"title": "Reset and re-secure", "body": "After access is restored, update the password, review recovery options and sign in on the device. If the device was factory reset, sign in during setup to remove FRP legitimately."},
        ],
        "warnings": ["Never ask a customer for their password in chat or notes; have them enter it themselves.", "Phone Master Pro does not bypass FRP, Activation Lock or account authentication, and cannot speed up provider verification."],
        "official_url": "https://accounts.google.com/signin/recovery", "official_label": "Google Account recovery",
    },
    {
        "id": "screen_lock_owner_reset", "category": "PIN / password reset", "title": "Owner forgotten PIN, pattern or password - supported reset paths",
        "summary": "Modern Android and iOS devices do not allow lock-screen removal without the owner's credentials. The legitimate route is the owner's account plus a factory reset (which erases data).",
        "eligibility": ["Owner can verify the associated Google/Apple/Samsung account.", "Customer accepts that data on the locked device may be erased.", "Device is not reported lost or stolen."],
        "requirements": ["Owner's account credentials entered by the owner.", "Internet connection on the device.", "Known screen-lock removal method supported by the manufacturer (e.g. Samsung 'Forgot pattern' on older builds, Find My Device, SmartThings Find)."],
        "steps": [
            {"title": "Try the device's own recovery option", "body": "Some devices show 'Forgot pattern/PIN' after several failed attempts and allow unlocking with the owner's account or a Samsung account. Use it only with the owner present."},
            {"title": "Use the official remote erase if supported", "body": "Google Find My Device (google.com/android/find) or Samsung SmartThings Find can erase a device signed in to the owner's account. Erasing removes the lock and most data."},
            {"title": "Factory reset via recovery", "body": "Power off, enter stock recovery (key combo varies) and choose Wipe data/factory reset. After setup the device will require the previously synced account - the owner must sign in."},
            {"title": "Verify ownership before return", "body": "Document the owner's ID/authorization and have them sign in and disable FRP on the spot. Record the job in repair history."},
        ],
        "warnings": ["FRP (Factory Reset Protection), Activation Lock and anti-theft locks are not bypassed by this app.", "Never attempt chip-off/ISP unlock bypasses or 'FRP bypass' tools; they are unauthorized and often illegal."],
        "official_url": "https://www.google.com/android/find", "official_label": "Google Find My Device",
    },
    {
        "id": "manufacturer_service", "category": "Manufacturer-authorized servicing", "title": "Refer or escalate to manufacturer-authorized service",
        "summary": "For hardware faults, secure boot failures or locked security states, the manufacturer's authorized service channel is the correct and safest path.",
        "eligibility": ["Warranty or paid repair through the manufacturer/service partner.", "Device cannot be served safely with available workshop tools."],
        "requirements": ["Proof of purchase (for warranty).", "Device model, IMEI/serial and repair history notes.", "Customer consent for data loss and diagnostics."],
        "steps": [
            {"title": "Prepare the handover record", "body": "Export the repair job, diagnostics results and photos. Note visible damage, liquid contact indicators and previous repairs."},
            {"title": "Contact the official service channel", "body": "Use the manufacturer's support site or authorized service partner locator. Examples: Samsung Support, Apple Support, Google Pixel support, Xiaomi Service."},
            {"title": "Follow owner-verification requirements", "body": "The owner may need to remove accounts or provide proof of purchase before service."},
            {"title": "Log the referral", "body": "Update the repair job status and history so the customer has a complete record."},
        ],
        "warnings": ["Do not send customers to unofficial 'unlock' shops that use unauthorized tools.", "Remove or back up customer data where possible before handover."],
        "official_url": "https://www.samsung.com/support/", "official_label": "Samsung Support",
    },
]
