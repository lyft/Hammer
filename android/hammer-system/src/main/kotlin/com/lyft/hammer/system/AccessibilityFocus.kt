package com.lyft.hammer.system

import android.app.UiAutomation
import android.graphics.Rect
import android.view.accessibility.AccessibilityNodeInfo
import com.lyft.hammer.agent.AgentError
import com.lyft.hammer.agent.AgentErrorCode

/** A node TalkBack could focus, over an interface so unit tests don't need Android. */
internal interface FocusNode {
    val bounds: Bounds
    val label: String?
    val isVisible: Boolean
    val isFocusable: Boolean
    val children: List<FocusNode>
    fun focus(): Boolean
}

internal data class FocusResult(val label: String?, val focused: Boolean)

/**
 * Moves the screen reader's focus to the node at a point without activating it. Touches the helper injects
 * bypass TalkBack's touch explorer, so `tap` activates the node instead of focusing it.
 */
internal object AccessibilityFocus {

    fun focus(windows: List<FocusNode>, point: Point, label: String?): FocusResult {
        val window = windows.firstOrNull { it.bounds.contains(point) }
            ?: throw AgentError("No window is at ${point.x}, ${point.y}", AgentErrorCode.NOT_FOUND)
        val candidates = mutableListOf<FocusNode>()
        collect(window, point, candidates)
        val target = candidates.filter { label != null && it.label == label }.minByOrNull { it.bounds.area }
            ?: candidates.minByOrNull { it.bounds.area }
            ?: throw AgentError("No node TalkBack can focus is at ${point.x}, ${point.y}", AgentErrorCode.NOT_FOUND)
        return FocusResult(target.label, target.focus())
    }

    private fun collect(node: FocusNode, point: Point, into: MutableList<FocusNode>) {
        if (!node.isVisible || !node.bounds.contains(point)) return
        if (node.isFocusable) into.add(node)
        node.children.forEach { collect(it, point, into) }
    }

    fun roots(automation: UiAutomation): List<FocusNode> =
        automation.windows.sortedByDescending { it.layer }.mapNotNull { window -> window.root?.let(::InfoNode) }

    private class InfoNode(private val info: AccessibilityNodeInfo) : FocusNode {
        override val bounds: Bounds = Rect().also(info::getBoundsInScreen).let { Bounds(it.left, it.top, it.right, it.bottom) }
        override val label: String? = (info.contentDescription ?: info.text)?.toString()?.takeIf { it.isNotBlank() }
        override val isVisible: Boolean = info.isVisibleToUser
        override val isFocusable: Boolean = label != null || info.isClickable || info.isFocusable
        override val children: List<FocusNode>
            get() = (0 until info.childCount).mapNotNull { index -> info.getChild(index)?.let(::InfoNode) }

        override fun focus(): Boolean {
            if (!info.performAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS)) return false
            info.refresh()
            return info.isAccessibilityFocused
        }
    }
}

private fun Bounds.contains(point: Point): Boolean = point.x >= left && point.x < right && point.y >= top && point.y < bottom

private val Bounds.area: Long
    get() = (right - left).toLong() * (bottom - top)
