package com.lyft.hammer.system

import android.app.UiAutomation
import android.os.Build
import android.view.accessibility.AccessibilityNodeInfo
import com.lyft.hammer.agent.AgentError
import com.lyft.hammer.agent.AgentErrorCode

/** What a click looks for. An element by [identifier] or [label], or whatever is at [point], in pixels. */
internal data class ClickTarget(val identifier: String?, val label: String?, val point: Point?) {
    init {
        require((identifier != null || label != null) != (point != null)) { "Pass an identifier or label, or a point" }
    }
}

/** The part of an accessibility node a click needs, so the search runs in unit tests without Android. */
internal interface ClickableNode {
    val resourceId: String?
    val text: String?
    val contentDescription: String?
    val bounds: Bounds
    val isVisible: Boolean
    val isClickable: Boolean
    val isEnabled: Boolean
    val children: List<ClickableNode>

    /** Asks the node to click itself, and whether it did. */
    fun click(): Boolean
}

/**
 * Clicks a node by its accessibility action, which toggles a checkbox row whose label holds a link without
 * touching the link, and doesn't depend on where the screen was when it was last read: the node is found
 * in the tree as it is now.
 */
internal object SemanticClick {

    /** Clicks the node the target names in [roots], the windows front to back, and returns what it clicked. */
    fun click(roots: List<ClickableNode>, target: ClickTarget): ClickableNode {
        val paths = if (target.point != null) {
            listOfNotNull(roots.firstNotNullOfOrNull { findPoint(it, target.point, emptyList()) })
        } else {
            roots.flatMap { findAll(it, target, emptyList()) }
        }
        if (paths.size > 1) {
            throw AgentError("${paths.size} elements match ${query(target)}", AgentErrorCode.AMBIGUOUS_TARGET)
        }
        val path = paths.firstOrNull() ?: throw AgentError(notFound(target), AgentErrorCode.NOT_FOUND)
        // A point lands on a label or an icon inside the clickable row, so it clicks the closest ancestor that
        // clicks. An identifier or label names the node, which has to click itself
        val clickable = if (target.point != null) path.lastOrNull { it.isClickable } else path.last().takeIf { it.isClickable }
        val node = clickable ?: throw AgentError(
            "The element isn't clickable: ${describe(path.last())}",
            AgentErrorCode.INVALID_ARGUMENTS,
        )
        if (!node.isEnabled) throw AgentError("The element is disabled: ${describe(node)}", AgentErrorCode.INVALID_ARGUMENTS)
        if (!node.click()) throw AgentError("The element refused the click: ${describe(node)}", AgentErrorCode.FAILED)
        return node
    }

    /** The path from [node] to the deepest node at [point]; later siblings draw over earlier ones. */
    private fun findPoint(node: ClickableNode, point: Point, ancestors: List<ClickableNode>): List<ClickableNode>? {
        if (!node.isVisible || !node.bounds.contains(point)) return null
        val path = ancestors + node
        return node.children.asReversed().firstNotNullOfOrNull { findPoint(it, point, path) } ?: path
    }

    /** The paths from [node] to every visible node that matches. */
    private fun findAll(node: ClickableNode, target: ClickTarget, ancestors: List<ClickableNode>): List<List<ClickableNode>> {
        if (!node.isVisible) return emptyList()
        val path = ancestors + node
        val inside = node.children.flatMap { findAll(it, target, path) }
        return if (matches(node, target)) listOf(path) + inside else inside
    }

    private fun matches(node: ClickableNode, target: ClickTarget): Boolean =
        (target.identifier == null || node.resourceId?.let { it == target.identifier || it.substringAfter(":id/") == target.identifier } == true) &&
            (target.label == null || node.contentDescription == target.label || node.text == target.label)

    private fun Bounds.contains(point: Point) = point.x >= left && point.x < right && point.y >= top && point.y < bottom

    private fun notFound(target: ClickTarget): String = when {
        target.point != null -> "Nothing is at (${target.point.x.toInt()}, ${target.point.y.toInt()})"
        else -> "Unable to find element: ${query(target)}"
    }

    private fun query(target: ClickTarget): String = listOfNotNull(
        target.identifier?.let { "identifier \"$it\"" },
        target.label?.let { "label \"$it\"" },
    ).joinToString(" and ")

    private fun describe(node: ClickableNode): String =
        listOfNotNull(node.resourceId, (node.contentDescription ?: node.text)?.let { "\"$it\"" }).joinToString(" ").ifEmpty { "a node without an id or label" }
}

/** The windows' live nodes, read now, since a node kept from an earlier read may have moved or gone. */
internal class LiveClicker(private val automation: UiAutomation) {

    fun click(target: ClickTarget) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) automation.clearCache()
        // Front to back, so a dialog over the app is found first
        val roots = automation.windows.sortedByDescending { it.layer }.mapNotNull { it.root }.map(::LiveNode)
        SemanticClick.click(roots, target)
    }

    private class LiveNode(private val info: AccessibilityNodeInfo) : ClickableNode {
        override val resourceId: String? get() = info.viewIdResourceName
        override val text: String? get() = info.text?.toString()
        override val contentDescription: String? get() = info.contentDescription?.toString()
        override val bounds: Bounds
            get() = android.graphics.Rect().also(info::getBoundsInScreen).let { Bounds(it.left, it.top, it.right, it.bottom) }
        override val isVisible: Boolean get() = info.isVisibleToUser
        override val isClickable: Boolean get() = info.isClickable
        override val isEnabled: Boolean get() = info.isEnabled
        override val children: List<ClickableNode>
            get() = (0 until info.childCount).mapNotNull { index -> info.getChild(index)?.let(::LiveNode) }

        override fun click(): Boolean = info.performAction(AccessibilityNodeInfo.ACTION_CLICK)
    }
}
