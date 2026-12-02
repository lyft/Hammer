package com.lyft.hammer.agent.ui

import android.view.View
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityNodeInfo
import com.lyft.hammer.agent.AgentError
import com.lyft.hammer.agent.AgentErrorCode

internal class FocusResult(val focused: Boolean, val screenReaderRunning: Boolean)

/**
 * Moves the screen reader's focus to an element without activating it. The agent's injected touches
 * bypass TalkBack's touch explorer, so `tap` activates the element instead of focusing it.
 */
internal object AccessibilityFocus {

    fun element(target: Target, snapshot: Snapshot): Element = when (target) {
        Target.None -> throw Target.invalid(
            "accessibility_focus needs an element",
            hint = "Pass the element's ref from describe, any of identifier, label, value and traits, or x and y",
        )
        is Target.At -> snapshot.accessibilityElement(target.point) ?: throw AgentError(
            "No accessibility element is at ${target.point.x}, ${target.point.y}",
            AgentErrorCode.NOT_FOUND,
            "Call describe to find the element's frame",
        )
        else -> TargetResolver.element(target, snapshot)
    }

    /** Runs on the main thread. */
    fun focus(element: Element): FocusResult {
        val view = element.owner as View
        val nodeId = element.nodeId
        val focused = if (nodeId == null) {
            view.performAccessibilityAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null)
        } else {
            view.accessibilityNodeProvider?.performAction(nodeId, AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null) ?: false
        }
        val manager = view.context.getSystemService(AccessibilityManager::class.java)
        return FocusResult(focused, manager?.isTouchExplorationEnabled == true)
    }
}
