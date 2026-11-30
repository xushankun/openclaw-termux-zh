package com.junwan666.openclawzh

import java.io.File

object HostFilesystem {
    /**
     * [worldWritable] 是给 PRoot `--root-id` 用的历史选项：把目录设成 0777
     * 让 guest 里的 root 能写。但它有一个致命副作用 —— PRoot 会把 rootfs
     * 目录本身当作 guest 的 `/`，于是 `/` 变成 `drwxrwxrwx`。OpenClaw 2026.11
     * 起来的安全检查会遍历临时根的所有祖先，只要有一个 group/world 可写且
     * 没有 sticky 位就判定「不安全」，直接拒绝启动 sidecar：
     *
     *   sidecars failed to start: WorkerTaskError:
     *   No safe OpenClaw temp root is available.
     *   Temp workspace ancestor "/" is group/world writable without sticky protection
     *
     * 表现是网关能监听端口、`/health` 也返回 live，但 channels/sidecars 全部
     * 起不来（`sidecars.channels 25ms` 一闪而过），qqbot 永远不连。
     *
     * 因此 rootfs 根目录不能给 world-writable；`--root-id` 在 guest 里本来就
     * 是 uid 0，属主可写已经够用。
     */
    fun ensureDirectoryReady(
        path: String,
        label: String,
        worldWritable: Boolean = true,
    ): File {
        val dir = File(path)
        val parent = dir.parentFile

        if (parent != null && parent.exists() && !parent.isDirectory) {
            throw IllegalStateException(
                "$label parent is not a directory: ${parent.absolutePath}"
            )
        }

        if (dir.exists() && !dir.isDirectory) {
            if (!dir.delete()) {
                throw IllegalStateException(
                    "Expected $label to be a directory, but found a file at ${dir.absolutePath} that could not be removed"
                )
            }
        }

        if (!dir.exists() && !dir.mkdirs() && !dir.isDirectory) {
            throw IllegalStateException("Failed to create $label at ${dir.absolutePath}")
        }

        if (!dir.isDirectory) {
            throw IllegalStateException("$label is not a directory: ${dir.absolutePath}")
        }

        dir.setReadable(true, false)
        // ownerOnly=true 时只保留属主写权限（0755），避免把 guest 的 `/`
        // 变成 world-writable 而触发 OpenClaw 的临时根安全检查。
        dir.setWritable(true, !worldWritable)
        dir.setExecutable(true, false)
        return dir
    }

    fun ensureFileTargetReady(path: String, label: String): File {
        val file = File(path)
        val parent = file.parentFile
            ?: throw IllegalStateException("$label has no parent directory: ${file.absolutePath}")

        ensureDirectoryReady(parent.absolutePath, "$label parent directory")

        if (file.exists() && file.isDirectory) {
            if (!file.deleteRecursively()) {
                throw IllegalStateException(
                    "Expected $label to be a file, but found a directory at ${file.absolutePath} that could not be removed"
                )
            }
        }

        return file
    }

    fun describePathState(path: String): String {
        val file = File(path)
        val parent = file.parentFile
        val parentExists = parent?.exists() == true
        val parentIsDirectory = parent?.isDirectory == true

        return buildString {
            append("path=")
            append(file.absolutePath)
            append(", exists=")
            append(file.exists())
            append(", isDirectory=")
            append(file.isDirectory)
            append(", isFile=")
            append(file.isFile)
            append(", canRead=")
            append(file.canRead())
            append(", canWrite=")
            append(file.canWrite())
            append(", parentExists=")
            append(parentExists)
            append(", parentIsDirectory=")
            append(parentIsDirectory)
        }
    }
}
