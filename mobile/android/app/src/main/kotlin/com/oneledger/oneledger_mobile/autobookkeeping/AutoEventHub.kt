package com.oneledger.oneledger_mobile.autobookkeeping

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import java.util.ArrayDeque

/**
 * 原生采集服务、浮卡交互与 Flutter EventChannel 之间的线程安全事件总线。
 *
 * Flutter 尚未订阅时最多缓存最近 50 条待处理事件；提供 `hasActiveSink()` 供双轨落库判定。
 */
object AutoEventHub {
    private const val MAX_PENDING_EVENTS = 50

    private val lock = Any()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val pendingEvents = ArrayDeque<Map<String, Any?>>()
    private var eventSink: EventChannel.EventSink? = null

    /** 绑定或解绑当前 Flutter 引擎的 EventSink。 */
    fun attachSink(sink: EventChannel.EventSink?) {
        synchronized(lock) {
            eventSink = sink
        }
    }

    /** 判断 Flutter 主界面 EventChannel 当前是否存活且可实时接收事件。 */
    fun hasActiveSink(): Boolean = synchronized(lock) { eventSink != null }

    /** 投递事件到主线程 EventSink；无活跃订阅时写入有界缓冲队列。 */
    fun emit(event: Map<String, Any?>) {
        val activeSink = synchronized(lock) {
            val sink = eventSink
            if (sink == null) {
                if (pendingEvents.size >= MAX_PENDING_EVENTS) {
                    pendingEvents.removeFirst()
                }
                pendingEvents.addLast(event)
            }
            sink
        }
        if (activeSink != null) {
            mainHandler.post {
                val currentSink = synchronized(lock) { eventSink }
                currentSink?.success(event)
            }
        }
    }

    /** 读取暂存事件快照（不清空）。 */
    fun peekPendingEvents(): List<Map<String, Any?>> = synchronized(lock) {
        pendingEvents.toList()
    }

    /** 清空暂存事件缓冲队列。 */
    fun clearPendingEvents() {
        synchronized(lock) {
            pendingEvents.clear()
        }
    }
}
