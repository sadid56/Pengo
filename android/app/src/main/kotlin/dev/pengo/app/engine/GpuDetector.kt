package dev.pengo.app.engine

import java.io.File

/**
 * Hardware GPU capability probe for PRoot sessions.
 *
 * Qualcomm Adreno devices expose `/dev/kgsl-3d0` to userspace, enabling Mesa Turnip
 * (Vulkan) + Zink (OpenGL-on-Vulkan) without root. MediaTek Mali / PowerVR devices
 * lack direct userspace nodes on stock Android and safely use CPU rendering (llvmpipe).
 */
internal object GpuDetector {
    private val kgslDevice = File("/dev/kgsl-3d0")

    fun hasAdrenoDevice(): Boolean = kgslDevice.exists()

    fun summary(gpuAccelerationEnabled: Boolean): String = when {
        !gpuAccelerationEnabled -> "CPU software (llvmpipe)"
        hasAdrenoDevice() -> "Adreno GPU (Turnip + Zink)"
        else -> "CPU software (Mali / generic)"
    }

    fun applyBinds(args: MutableList<String>, enabled: Boolean) {
        if (!enabled || !hasAdrenoDevice()) return
        args.addAll(listOf("-b", "/dev/kgsl-3d0"))
    }

    fun applyEnv(env: MutableMap<String, String>, enabled: Boolean) {
        if (!enabled || !hasAdrenoDevice()) return
        env["GALLIUM_DRIVER"] = "zink"
        env["MESA_LOADER_DRIVER_OVERRIDE"] = "zink"
        env["TU_DEBUG"] = "noconform"
        env["MESA_VK_WSI_PRESENT_MODE"] = "mailbox"
        env["MESA_NO_ERROR"] = "1"
    }
}
