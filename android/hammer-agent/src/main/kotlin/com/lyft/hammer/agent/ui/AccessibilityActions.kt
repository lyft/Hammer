package com.lyft.hammer.agent.ui

import android.view.View
import android.view.accessibility.AccessibilityNodeInfo

/**
 * The accessibility actions of an element that have a label, which TalkBack offers by name, such as a
 * card's click labelled "Confirm" or its custom "Dismiss". They are read from and run through the
 * element's accessibility node, as TalkBack does, so Views and Compose nodes work alike. Every method
 * runs on the main thread.
 */
internal object AccessibilityActions {

    /** The labels of the actions of [owner], or of its virtual node [nodeId], in the node's order. */
    fun labels(owner: View, nodeId: Int?): List<String> =
        node(owner, nodeId)?.actionList.orEmpty().mapNotNull { it.label?.toString()?.takeIf(String::isNotEmpty) }.distinct()

    /** Runs the action labelled [label], returning whether the app ran it; false if the element no longer has it. */
    fun perform(owner: View, nodeId: Int?, label: String): Boolean {
        val action = node(owner, nodeId)?.actionList?.firstOrNull { it.label?.toString() == label } ?: return false
        return if (nodeId == null) {
            owner.performAccessibilityAction(action.id, null)
        } else {
            owner.accessibilityNodeProvider?.performAction(nodeId, action.id, null) == true
        }
    }

    private fun node(owner: View, nodeId: Int?): AccessibilityNodeInfo? =
        if (nodeId == null) owner.createAccessibilityNodeInfo() else owner.accessibilityNodeProvider?.createAccessibilityNodeInfo(nodeId)
}
