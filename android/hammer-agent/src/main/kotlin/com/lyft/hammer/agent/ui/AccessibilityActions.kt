package com.lyft.hammer.agent.ui

import android.view.View
import android.view.accessibility.AccessibilityNodeInfo

/**
 * The accessibility actions of an element that have a label, which TalkBack offers by name, such as a
 * card's click labelled "Confirm" or its custom "Dismiss". They are read from and run through the
 * element's accessibility node, the path accessibility services use, so Views and Compose nodes work
 * alike. Every method runs on the main thread.
 */
internal object AccessibilityActions {

    /** The actions of [owner], or of its virtual node [nodeId], in the node's order. */
    fun actions(owner: View, nodeId: Int?): List<ElementAction> = node(owner, nodeId)?.actionList.orEmpty()
        .mapNotNull { action -> kind(action)?.let { kind -> label(action)?.let { ElementAction(kind, it) } } }
        .distinct()

    /** Runs [action], returning whether the app ran it; false if the element no longer has it. */
    fun perform(owner: View, nodeId: Int?, action: ElementAction): Boolean {
        val match = node(owner, nodeId)?.actionList
            ?.firstOrNull { kind(it) == action.kind && label(it) == action.label } ?: return false
        return if (nodeId == null) {
            owner.performAccessibilityAction(match.id, null)
        } else {
            owner.accessibilityNodeProvider?.performAction(nodeId, match.id, null) == true
        }
    }

    private fun node(owner: View, nodeId: Int?): AccessibilityNodeInfo? =
        if (nodeId == null) owner.createAccessibilityNodeInfo() else owner.accessibilityNodeProvider?.createAccessibilityNodeInfo(nodeId)

    private fun label(action: AccessibilityNodeInfo.AccessibilityAction): String? =
        action.label?.toString()?.takeIf(String::isNotEmpty)

    /**
     * [ElementAction.ACTIVATE] for the click, [ElementAction.CUSTOM] for an action the app adds, whose id is
     * one of the app's resource ids rather than the platform's, and null for the platform's other actions.
     */
    private fun kind(action: AccessibilityNodeInfo.AccessibilityAction): String? = when {
        action.id == AccessibilityNodeInfo.ACTION_CLICK -> ElementAction.ACTIVATE
        action.id ushr RESOURCE_PACKAGE_SHIFT > PLATFORM_PACKAGE -> ElementAction.CUSTOM
        else -> null
    }

    // The platform's actions are bit flags below the resource ids, or ids in its own package, 0x01
    private const val RESOURCE_PACKAGE_SHIFT = 24
    private const val PLATFORM_PACKAGE = 0x01
}
